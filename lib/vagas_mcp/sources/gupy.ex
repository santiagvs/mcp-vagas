defmodule VagasMcp.Sources.Gupy do
  @moduledoc false
  alias VagasMcp.{Posting, PostingGuard, Roles}
  alias VagasMcp.Sources.{Batch, Fields, GupyHTTP}

  @board "candidates"
  @company "Gupy"
  @limit 3
  @job_host ~r/\A[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.gupy\.io\z/
  @job_path ~r/\A\/jobs\/[1-9][0-9]{0,14}\z/
  @location_fields [
    {"city", :invalid_city},
    {"state", :invalid_state},
    {"country", :invalid_country},
    {"workplaceType", :invalid_workplace_type}
  ]
  @terms %{
    "backend" => "desenvolvedor backend C#",
    "full_stack" => "desenvolvedor full stack",
    "product_engineer" => "engenheiro de software produto",
    "software_engineer" => "engenheiro de software"
  }

  def board, do: {@board, @company}
  def limit, do: @limit

  def load([{board, company}], now, post, clean, intent) do
    case execute(post, intent[:role]) do
      {:ok, rows, total} ->
        if checkpoint = intent[:checkpoint] do
          checkpoint.(report(Batch.empty(), board, company, rows, total, [], initial_scan(rows)))
        end

        {postings, counts} =
          Batch.scan(rows, &normalize(&1, now, clean), &Fields.priority/1, @limit)

        report(Batch.empty(), board, company, rows, total, postings, counts)

      {:error, reason} ->
        Batch.report_error(Batch.empty(), :gupy, board, company, reason, now)
    end
  end

  defp initial_scan(rows) do
    %{
      "scan_limited" => rows != [],
      "rows_examined" => 0,
      "unexamined_rows" => length(rows),
      "excluded_in_adapter" => %{}
    }
  end

  defp report(state, board, company, rows, total, postings, counts) do
    invalid = counts["excluded_in_adapter"]["invalid_fields"] || 0

    counts =
      counts
      |> Map.put_new("invalid_fields_by_reason", %{})
      |> Map.merge(%{
        "all_rows_invalid" => rows != [] and invalid == length(rows),
        "rows_received" => length(rows),
        "normalized" => length(postings),
        "more_results_reported" => total > length(rows),
        "scan_limited" => counts["scan_limited"] or total > length(rows)
      })

    %{state | postings: postings}
    |> Batch.apply_scan(counts)
    |> Batch.report(:gupy, board, company, "listed", counts)
  end

  defp execute(post, role) do
    protocol = GupyHTTP.protocol()

    init =
      message("initialize", 1, %{
        "protocolVersion" => protocol,
        "capabilities" => %{},
        "clientInfo" => %{"name" => "mcp-vagas-local", "version" => "0.2"}
      })

    args = %{"term" => Map.get(@terms, role, @terms["backend"]), "limit" => @limit}

    with {:ok, %{"protocolVersion" => ^protocol, "capabilities" => %{"tools" => tools}}}
         when is_map(tools) <- post.(:initialize, init),
         {:ok, :accepted} <- post.(:initialized, message("notifications/initialized", nil, %{})),
         {:ok, result} <-
           post.(
             :listing,
             message("tools/call", 2, %{"name" => "search_jobs", "arguments" => args})
           ) do
      page(result)
    else
      {:error, _} = failure -> failure
      _ -> {:error, :invalid_response}
    end
  end

  defp message(method, id, params) do
    msg = %{"jsonrpc" => "2.0", "method" => method, "params" => params}
    if id, do: Map.put(msg, "id", id), else: msg
  end

  defp page(%{"isError" => true}), do: {:error, :tool_error}

  defp page(%{"content" => [%{"type" => "text", "text" => text}]} = result)
       when is_binary(text) do
    with true <- Map.get(result, "isError", false) == false,
         true <- byte_size(text) <= GupyHTTP.body_limit(),
         {:ok, %{"data" => %{"data" => rows, "pagination" => pagination}}} <- JSON.decode(text),
         true <- is_list(rows) and length(rows) <= @limit,
         %{"offset" => 0, "limit" => @limit, "total" => total}
         when is_integer(total) and total >= length(rows) <- pagination do
      {:ok, rows, total}
    else
      _ -> {:error, :invalid_response}
    end
  end

  defp page(_), do: {:error, :invalid_response}

  defp normalize(row, now, clean) do
    with {:ok, {id, url, labels, location_fields, raw_body}} <- check_row(row),
         {:ok, [name, company | rest]} <- Fields.safe_fields(labels, clean),
         {:ok, body} when is_binary(body) and byte_size(body) > 0 <-
           Fields.description(raw_body, :html, clean),
         true <- String.valid?(body) and String.trim(body) != "",
         role when not is_nil(role) <- Fields.role(name) do
      place = Map.new(Enum.zip(location_fields, rest))
      location = location(place)
      declared_mode = workplace(place["workplaceType"])
      {modality, region} = Fields.place(name, location, declared_mode)

      # Missing or unrecognized geography is not permission to promote a job.
      region = if is_nil(place["country"]) and modality == :unknown, do: :unknown, else: region

      posting = %Posting{
        id: "gupy-#{id}",
        source: "gupy",
        source_id: "#{@board}/#{id}",
        title: name,
        company: company,
        location: location,
        url: url,
        role: role,
        modality: modality,
        region: region,
        description: body,
        checked_at: now,
        status: :unconfirmed,
        status_evidence:
          "Encontrada na busca da Gupy; disponibilidade no empregador não verificada."
      }

      posting =
        posting
        |> Fields.refine_place(body)
        |> check_country(place["country"])

      evidence = %{
        backend: Roles.evidence(posting, "backend"),
        founding: Posting.founding_signal(posting)
      }

      {:ok, %{posting | description: nil, triage_evidence: evidence}}
    else
      nil -> {:skip, "role"}
      {:ok, nil} -> {:error, :guard_rejected}
      false -> {:error, :guard_rejected}
      {:error, _} = failure -> failure
      _ -> {:error, :guard_rejected}
    end
  end

  # Structural checks never publish raw values or classify role/geography.
  # Evaluate independent checks together so one rejected link cannot hide
  # missing fields in the same row. The guard still checks every admitted row.
  defp check_row(row) when is_map(row) do
    id = row["id"]
    name = row["name"]
    company = row["careerPageName"]
    body = row["description"]
    id_check = check_id(id)
    url_check = official_url(row["jobUrl"], if(id_check == :ok, do: id))

    location_fields = Enum.filter(@location_fields, fn {key, _} -> row[key] not in [nil, ""] end)

    checks =
      [
        id_check,
        url_check,
        check_text(name, :missing_title, :invalid_title),
        check_text(company, :missing_company, :invalid_company),
        check_body(body)
      ] ++
        Enum.map(location_fields, fn {key, label} -> check_text(row[key], label, label) end)

    case for({:error, reason} <- checks, do: reason) do
      [] ->
        {:ok, url} = url_check
        keys = Enum.map(location_fields, &elem(&1, 0))
        {:ok, {id, url, [name, company | Enum.map(keys, &row[&1])], keys, body}}

      reasons ->
        {:error, {:invalid_fields, reasons}}
    end
  end

  defp check_row(_), do: {:error, {:invalid_fields, [:invalid_row_type]}}

  defp check_id(id) when is_integer(id) and id in 1..999_999_999_999_999, do: :ok
  defp check_id(id) when id in [nil, ""], do: {:error, :missing_id}
  defp check_id(_), do: {:error, :invalid_id}

  defp check_text(value, missing, _) when value in [nil, ""], do: {:error, missing}

  defp check_text(value, _, invalid),
    do: if(Fields.plain_field?(value), do: :ok, else: {:error, invalid})

  defp check_body(body) when body in [nil, ""], do: {:error, :missing_description}
  defp check_body(body) when not is_binary(body), do: {:error, :invalid_description}

  defp check_body(body) do
    cond do
      byte_size(body) > PostingGuard.max_input_bytes() -> {:error, :description_size_limit}
      not String.valid?(body) -> {:error, :invalid_description}
      String.trim(body) == "" -> {:error, :missing_description}
      true -> :ok
    end
  end

  defp location(place) do
    country = if lower(place["country"]) == "br", do: "Brasil", else: place["country"]
    Enum.reject([place["city"], place["state"], country], &is_nil/1) |> Enum.join(", ")
  end

  defp check_country(posting, country) do
    case lower(country) do
      value when value in [nil, "br", "brasil", "brazil"] ->
        posting

      _ when posting.region == :eligible or posting.modality in [:onsite, :hybrid] ->
        %{posting | region: :unknown, location_issue: :location_scope_unverified}

      _ ->
        posting
    end
  end

  defp lower(nil), do: nil
  defp lower(value), do: value |> String.trim() |> String.downcase()

  defp workplace(label) do
    case lower(label) do
      value when value in ["remote", "remoto", "remota"] -> :remote
      value when value in ["hybrid", "híbrido", "híbrida"] -> :hybrid
      value when value in ["onsite", "on-site", "presencial"] -> :onsite
      _ -> :unknown
    end
  end

  defp official_url(url, _) when url in [nil, ""], do: {:error, :missing_job_url}

  defp official_url(url, id) when is_binary(url) and byte_size(url) <= 512 do
    case URI.new(url) do
      {:ok, %URI{scheme: "https", host: host, userinfo: nil, port: 443, path: path}}
      when is_binary(host) ->
        cond do
          not Regex.match?(@job_host, host) ->
            {:error, :job_url_origin_not_allowed}

          not is_binary(path) or not Regex.match?(@job_path, path) ->
            {:error, :job_url_path_not_allowed}

          id != nil and path != "/jobs/#{id}" ->
            {:error, :job_url_id_mismatch}

          true ->
            {:ok, "https://#{host}#{path}"}
        end

      {:ok, _} ->
        {:error, :job_url_origin_not_allowed}

      {:error, _} ->
        {:error, :invalid_job_url}
    end
  end

  defp official_url(_, _), do: {:error, :invalid_job_url}
end
