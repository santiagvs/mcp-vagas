defmodule VagasMcp.Sources.Greenhouse do
  @moduledoc false
  alias VagasMcp.{Boards, Posting}
  alias VagasMcp.Sources.{Batch, Fields}

  @scan_per_board 30
  @details_per_refresh 5

  def load(boards, now, get, clean) do
    state = Enum.reduce(boards, Batch.empty(), &list(&1, &2, now, get, clean))

    # Check one candidate from each board before a second from any board.
    ordered =
      state.postings
      |> Enum.group_by(fn {_, {board, _}} -> board end)
      |> Enum.flat_map(fn {_board, items} ->
        items |> Enum.sort_by(&rank/1) |> Enum.with_index()
      end)
      |> Enum.sort_by(fn {item, position} -> {position, rank(item)} end)
      |> Enum.map(&elem(&1, 0))

    {pending, without_detail} = Enum.split(ordered, @details_per_refresh)
    initial = %{state | postings: without_detail, details_limited: without_detail != []}
    state = Enum.reduce(pending, initial, &detail(&1, &2, now, get, clean))

    %{
      state
      | postings: Enum.map(state.postings, &elem(&1, 0)),
        sources: Enum.reverse(state.sources)
    }
  end

  defp rank({posting, _}) do
    location =
      case {posting.modality, posting.region} do
        {:remote, :eligible} -> 0
        {:remote, :unknown} -> 1
        {:unknown, :unknown} -> 3
        _ -> 2
      end

    edited = if posting.updated_at, do: -DateTime.to_unix(posting.updated_at), else: 0
    {location, edited, posting.id}
  end

  defp list({board, company}, %{stopped: true} = state, _, _, _) do
    Batch.report(state, :greenhouse, board, company, "paused")
  end

  defp list({board, company}, state, now, get, clean) do
    case get.(Boards.url(:greenhouse, board)) do
      {:ok, %{"jobs" => jobs}} when is_list(jobs) ->
        selected = jobs |> Enum.sort_by(&edited_order/1) |> Enum.take(@scan_per_board)
        result = Enum.reduce(selected, state, &add(&1, &2, board, company, now, clean))
        capped = length(jobs) > length(selected)
        result = %{result | scan_limited: result.scan_limited or capped}

        Batch.report(result, :greenhouse, board, company, "listed", %{
          "rows_received" => length(jobs),
          "rows_selected" => length(selected),
          "normalized" => length(result.postings) - length(state.postings),
          "out_of_scope" => result.out_of_scope - state.out_of_scope,
          "scan_limited" => capped
        })

      {:error, reason} ->
        state
        |> Batch.stop(reason, now)
        |> Batch.report(:greenhouse, board, company, Batch.error_label(reason))

      _ ->
        Batch.report(state, :greenhouse, board, company, "invalid_response")
    end
  end

  defp add(job, state, board, company, now, clean) do
    case normalize(job, board, company, now, clean) do
      {:ok, item} -> keep(state, item)
      {:error, :refresh_budget} -> %{state | scan_limited: true}
      {:error, :invalid_fields} -> %{state | invalid: state.invalid + 1}
      {:error, _} -> %{state | blocked: state.blocked + 1}
      :skip -> %{state | out_of_scope: state.out_of_scope + 1}
    end
  end

  defp detail(item, %{stopped: true} = state, _, _, _),
    do: keep(%{state | details_limited: true}, item)

  defp detail({posting, {board, id}} = item, state, now, get, clean) do
    response = get.(Boards.url(:greenhouse, board) <> "/#{id}")
    counted = %{state | details_requested: state.details_requested + 1}

    case response do
      {:ok, %{"id" => ^id} = data} ->
        case enrich(posting, data, now, clean) do
          {:ok, updated} -> keep(counted, {updated, {board, id}})
          {:error, :refresh_budget} -> keep(%{counted | details_limited: true}, item)
          {:error, _} -> %{counted | blocked: counted.blocked + 1}
        end

      {:error, :refresh_budget} ->
        keep(%{state | details_limited: true}, item)

      {:error, 410} ->
        keep(
          counted,
          {%{posting | status: :closed, status_evidence: "HTTP 410 na API"}, {board, id}}
        )

      {:error, reason} ->
        counted
        |> Batch.stop(reason, now)
        |> keep(unverified(item, Batch.error_label(reason)))

      _ ->
        keep(counted, unverified(item, "invalid_response"))
    end
  end

  defp normalize(
         %{"id" => id, "title" => title, "location" => %{"name" => location}} = job,
         board,
         company,
         now,
         clean
       )
       when is_integer(id) and id > 0 and id < 1_000_000_000_000_000 do
    if Map.get(job, "internal_job_id", :absent) == nil do
      :skip
    else
      with {:ok, [title, location]} <- Fields.safe_fields([title, location], clean),
           role when not is_nil(role) <- Fields.role(title),
           {modality, region} when region != :excluded <- Fields.place(title, location) do
        posting = %Posting{
          id: "gh-#{board}-#{id}",
          source: "greenhouse",
          source_id: "#{board}/#{id}",
          title: title,
          company: company,
          location: location,
          modality: modality,
          region: region,
          role: role,
          url: "https://job-boards.greenhouse.io/#{board}/jobs/#{id}",
          updated_at: Fields.date(job["updated_at"]),
          checked_at: now,
          status: :listed_original,
          status_evidence: "Listada no board oficial na hora da consulta; detalhe não verificado."
        }

        {:ok, {posting, {board, id}}}
      else
        {:error, _} = error -> error
        _ -> :skip
      end
    end
  end

  defp normalize(_, _, _, _, _), do: {:error, :invalid_fields}

  defp enrich(posting, data, now, clean) do
    with {:ok, description} <- Fields.description(data["content"], :html, clean) do
      published_at = Fields.date(data["first_published"])
      deadline = Fields.date(data["application_deadline"])
      closed = deadline && DateTime.compare(deadline, now) == :lt
      posting = Fields.refine_place(posting, description)
      requirements = Fields.requirements(description, posting)

      {:ok,
       %{
         posting
         | published_at: published_at,
           publication_basis: if(published_at, do: :original_first),
           description: description,
           status: if(closed, do: :closed, else: :listed_original),
           status_evidence:
             if(closed,
               do: "Prazo informado pela API já encerrou.",
               else: "Detalhe consultado na API oficial após aparecer no board."
             ),
           required: requirements.required,
           preferred: requirements.preferred,
           ambiguous: requirements.ambiguous
       }}
    end
  end

  defp edited_order(%{"updated_at" => value}) do
    case Fields.date(value) do
      %DateTime{} = dt -> -DateTime.to_unix(dt)
      _ -> 0
    end
  end

  defp edited_order(_), do: 0

  defp unverified({posting, id}, reason) do
    {%{posting | status: :unconfirmed, status_evidence: "Detalhe não confirmado: #{reason}."}, id}
  end

  defp keep(state, item), do: %{state | postings: [item | state.postings]}
end
