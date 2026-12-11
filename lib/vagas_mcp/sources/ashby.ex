defmodule VagasMcp.Sources.Ashby do
  @moduledoc false
  alias VagasMcp.{Boards, Posting}
  alias VagasMcp.Sources.{Batch, Fields}

  @scan_per_board 30
  @uuid ~r/\A[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\z/

  def load(boards, now, get, clean) do
    state = Enum.reduce(boards, Batch.empty(), &list(&1, &2, now, get, clean))
    %{state | sources: Enum.reverse(state.sources)}
  end

  defp list({board, company}, %{stopped: true} = state, _, _, _) do
    Batch.report(state, :ashby, board, company, "paused")
  end

  defp list({board, company}, state, now, get, clean) do
    case get.(Boards.url(:ashby, board)) do
      {:ok, %{"apiVersion" => "1", "jobs" => jobs}} when is_list(jobs) ->
        listed = Enum.filter(jobs, &match?(%{"isListed" => true}, &1))

        selected = listed |> Enum.sort_by(&publication_order/1) |> Enum.take(@scan_per_board)
        result = Enum.reduce(selected, state, &add(&1, &2, board, company, now, clean))
        capped = length(listed) > length(selected)
        result = %{result | scan_limited: result.scan_limited or capped}

        Batch.report(result, :ashby, board, company, "listed", %{
          "rows_received" => length(jobs),
          "listed_rows" => length(listed),
          "rows_selected" => length(selected),
          "normalized" => length(result.postings) - length(state.postings),
          "out_of_scope" => result.out_of_scope - state.out_of_scope,
          "scan_limited" => capped
        })

      {:error, reason} ->
        state
        |> Batch.stop(reason, now)
        |> Batch.report(:ashby, board, company, Batch.error_label(reason))

      _ ->
        Batch.report(state, :ashby, board, company, "invalid_response")
    end
  end

  defp add(job, state, board, company, now, clean) do
    case normalize(job, board, company, now, clean) do
      {:ok, posting} -> %{state | postings: [posting | state.postings]}
      {:error, :refresh_budget} -> %{state | scan_limited: true}
      {:error, :invalid_fields} -> %{state | invalid: state.invalid + 1}
      {:error, _} -> %{state | blocked: state.blocked + 1}
      :skip -> %{state | out_of_scope: state.out_of_scope + 1}
    end
  end

  defp normalize(
         %{"isListed" => true, "title" => title, "location" => location, "jobUrl" => url} = job,
         board,
         company,
         now,
         clean
       ) do
    with {:ok, id} <- job_id(url, board),
         {:ok, [title | locations]} <-
           Fields.safe_fields([title, location | extra_locations(job)], clean),
         role when not is_nil(role) <- Fields.role(title),
         location = locations |> Enum.uniq() |> Enum.join("; "),
         {modality, region} when region != :excluded <-
           Fields.place(title, location, workplace(job["workplaceType"])),
         {:ok, description} <- description(job, clean) do
      published_at = Fields.date(job["publishedAt"])

      posting = %Posting{
        id: "ashby-#{board}-#{id}",
        source: "ashby",
        source_id: "#{board}/#{id}",
        title: title,
        company: company,
        location: location,
        modality: modality,
        region: region,
        role: role,
        url: "https://jobs.ashbyhq.com/#{board}/#{id}",
        description: description,
        published_at: published_at,
        publication_basis: if(published_at, do: :original_last),
        checked_at: now,
        status: :listed_original,
        status_evidence: "Marcada como listada pelo board oficial na hora da consulta."
      }

      posting = Fields.refine_place(posting, description)
      requirements = Fields.requirements(description, posting)

      {:ok,
       %{
         posting
         | required: requirements.required,
           preferred: requirements.preferred,
           ambiguous: requirements.ambiguous
       }}
    else
      {:error, _} = error -> error
      _ -> :skip
    end
  end

  defp normalize(_, _, _, _, _), do: {:error, :invalid_fields}

  defp job_id(url, board) when is_binary(url) and byte_size(url) <= 160 do
    with ["https:", "", "jobs.ashbyhq.com", slug, id] <- String.split(url, "/"),
         true <- String.downcase(slug, :ascii) == board,
         true <- Regex.match?(@uuid, id) do
      {:ok, id}
    else
      _ -> {:error, :invalid_fields}
    end
  end

  defp job_id(_, _), do: {:error, :invalid_fields}

  defp extra_locations(job) do
    primary =
      case job["address"] do
        %{"postalAddress" => %{"addressCountry" => country}} -> [country]
        _ -> []
      end

    secondary =
      case job["secondaryLocations"] do
        entries when is_list(entries) ->
          entries
          |> Enum.take(12)
          |> Enum.flat_map(fn
            %{"location" => text, "address" => %{"addressCountry" => country}} -> [text, country]
            %{"location" => text} -> [text]
            _ -> []
          end)

        _ ->
          []
      end

    (primary ++ secondary) |> Enum.reject(&(&1 in [nil, ""])) |> Enum.uniq()
  end

  defp workplace("Remote"), do: :remote
  defp workplace("Hybrid"), do: :hybrid
  defp workplace("OnSite"), do: :onsite
  defp workplace(_), do: :unknown

  # Prefer HTML so the guard can evaluate hidden content before stripping it.
  defp description(%{"descriptionHtml" => html}, clean) when html not in [nil, ""],
    do: Fields.description(html, :html, clean)

  defp description(job, clean), do: Fields.description(job["descriptionPlain"], :text, clean)

  defp publication_order(job) do
    case Fields.date(job["publishedAt"]) do
      %DateTime{} = published_at -> -DateTime.to_unix(published_at)
      _ -> 0
    end
  end
end
