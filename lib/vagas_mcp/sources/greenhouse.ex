defmodule VagasMcp.Sources.Greenhouse do
  @moduledoc false
  alias VagasMcp.{Boards, Posting, Roles}
  alias VagasMcp.Sources.{Batch, Fields}

  @details_per_refresh 5

  def load(boards, now, get, clean, role \\ nil) do
    initial = Map.merge(Batch.empty(), %{details_by_board: %{}, detail_budget: MapSet.new()})
    {listings, state} = Enum.map_reduce(boards, initial, &fetch_listing(&1, &2, now, get))
    sizes = for {_, _, {:ok, jobs}} <- listings, do: length(jobs)
    allowances = Batch.scan_allowances(sizes)

    {state, []} =
      Enum.reduce(listings, {state, allowances}, fn
        {board, company, {:ok, jobs}}, {acc, [allowance | rest]} ->
          {scan_listing(acc, board, company, jobs, allowance, now, clean, role), rest}

        {board, company, {:error, reason}}, {acc, rest} ->
          {Batch.report_error(acc, :greenhouse, board, company, reason, now), rest}

        {board, company, :paused}, {acc, rest} ->
          {Batch.report(acc, :greenhouse, board, company, "paused"), rest}
      end)

    {relevant, unrelated} = Enum.split_with(state.postings, &(detail_priority(&1, role) < 2))

    # Within an evidence tier, check one candidate per board before a second.
    ordered =
      relevant
      |> Enum.group_by(fn {_, {board, _}} = item -> {detail_priority(item, role), board} end)
      |> Enum.flat_map(fn {_, items} -> items |> Enum.sort_by(&rank/1) |> Enum.with_index() end)
      |> Enum.sort_by(fn {item, position} ->
        {detail_priority(item, role), position, rank(item)}
      end)
      |> Enum.map(&elem(&1, 0))

    {pending, overflow} = Enum.split(ordered, @details_per_refresh)
    without_detail = overflow ++ unrelated
    initial = %{state | postings: without_detail, details_limited: without_detail != []}
    state = Enum.reduce(pending, initial, &detail(&1, &2, now, get, clean))

    %{
      state
      | postings: Enum.map(state.postings, &elem(&1, 0)),
        sources:
          state.sources
          |> Enum.reverse()
          |> Enum.map(&add_detail_counts(&1, state, role, unrelated))
    }
  end

  defp detail_priority({posting, _}, role), do: Roles.title_priority(posting, role)

  defp rank({posting, _}) do
    edited = if posting.updated_at, do: -DateTime.to_unix(posting.updated_at), else: 0
    {Fields.priority(posting), edited, posting.id}
  end

  defp fetch_listing({board, company}, %{stopped: true} = state, _, _) do
    {{board, company, :paused}, state}
  end

  defp fetch_listing({board, company}, state, now, get) do
    case get.(Boards.url(:greenhouse, board)) do
      {:ok, %{"jobs" => jobs}} when is_list(jobs) -> {{board, company, {:ok, jobs}}, state}
      {:error, reason} -> {{board, company, {:error, reason}}, Batch.stop(state, reason, now)}
      _ -> {{board, company, {:error, :invalid_response}}, state}
    end
  end

  defp scan_listing(state, board, company, jobs, allowance, now, clean, role) do
    {candidates, counts} =
      jobs
      |> Enum.sort_by(&edited_order/1)
      |> Batch.scan(
        &normalize(&1, board, company, now, clean),
        fn item -> {detail_priority(item, role), rank(item)} end,
        allowance
      )

    %{state | postings: candidates ++ state.postings}
    |> Batch.apply_scan(counts)
    |> Batch.report(
      :greenhouse,
      board,
      company,
      "listed",
      Map.merge(counts, %{
        "rows_received" => length(jobs),
        "normalized" => length(candidates),
        "out_of_scope" => Batch.out_of_scope(counts["excluded_in_adapter"])
      })
    )
  end

  defp detail(item, %{stopped: true} = state, _, _, _),
    do: keep(%{state | details_limited: true}, item)

  defp detail({posting, {board, id}} = item, state, now, get, clean) do
    response = get.(Boards.url(:greenhouse, board) <> "/#{id}")

    case response do
      {:ok, %{"id" => ^id} = data} ->
        case enrich(posting, data, now, clean) do
          {:ok, updated} ->
            state |> count_detail(board, "checked") |> keep({updated, {board, id}})

          {:error, :refresh_budget} ->
            %{state | details_limited: true}
            |> count_detail(board, "refresh_budget")
            |> keep(item)

          {:error, _} ->
            %{state | blocked: state.blocked + 1} |> count_detail(board, "blocked_by_guard")
        end

      {:error, :refresh_budget} ->
        keep(
          %{state | details_limited: true, detail_budget: MapSet.put(state.detail_budget, board)},
          item
        )

      {:error, 410} ->
        keep(
          count_detail(state, board, "gone"),
          {%{posting | status: :closed, status_evidence: "HTTP 410 na API"}, {board, id}}
        )

      {:error, reason} ->
        state
        |> count_detail(board, Batch.error_label(reason))
        |> Batch.stop(reason, now)
        |> keep(unverified(item, Batch.error_label(reason)))

      _ ->
        state
        |> count_detail(board, "invalid_response")
        |> keep(unverified(item, "invalid_response"))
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
      {:skip, "not_a_posting"}
    else
      with {:ok, [title, location]} <- Fields.safe_fields([title, location], clean),
           {:ok, role, {modality, region}} <- Fields.classify(title, location) do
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

  defp count_detail(state, board, outcome) do
    counts = Map.update(state.details_by_board, board, %{outcome => 1}, &Batch.count(&1, outcome))
    %{state | details_requested: state.details_requested + 1, details_by_board: counts}
  end

  defp add_detail_counts(
         %{"status" => "listed", "board" => board, "normalized" => count} = source,
         state,
         role,
         unrelated
       ) do
    outcomes = Map.get(state.details_by_board, board, %{})
    requested = Enum.sum(Map.values(outcomes))

    Map.merge(source, %{
      "details_requested" => requested,
      "details_not_requested" => count - requested,
      "details_skipped_for_role" => Enum.count(unrelated, fn {_, {id, _}} -> id == board end),
      "detail_priority_role" => role,
      "detail_outcomes" => outcomes,
      "refresh_budget_exhausted" =>
        source["refresh_budget_exhausted"] or MapSet.member?(state.detail_budget, board) or
          Map.has_key?(outcomes, "refresh_budget")
    })
  end

  defp add_detail_counts(source, _, _, _), do: source
end
