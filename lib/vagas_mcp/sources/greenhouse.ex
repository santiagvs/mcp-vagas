defmodule VagasMcp.Sources.Greenhouse do
  @moduledoc false
  alias VagasMcp.{Boards, Founding, Posting, Roles}
  alias VagasMcp.Sources.{Batch, Fields}

  @details_per_refresh 5

  def load(boards, now, get, clean, intent \\ []) do
    role = intent[:role]
    checkpoint = intent[:checkpoint] || fn _ -> :ok end
    reserved_get = intent[:reserved_listing_get] || get

    initial = Map.merge(Batch.empty(), %{details_by_board: %{}, detail_budget: MapSet.new()})

    {listings, {state, _}} =
      Enum.map_reduce(boards, {initial, false}, fn board, {state, nonempty?} ->
        {listing, state} = fetch_listing(board, state, if(nonempty?, do: reserved_get, else: get))
        nonempty? = nonempty? or match?({_, _, {:ok, [_ | _]}}, listing)
        {listing, {record_listing(listing, state, now, checkpoint), nonempty?}}
      end)

    listings = for {board, company, {:ok, jobs}} <- listings, do: {{board, company}, jobs}
    scan_clean = if factory = intent[:metadata_guard], do: factory.(), else: clean
    state = scan_listings(listings, state, now, scan_clean, intent)
    checkpoint.(partial(state, role, []))

    {relevant, unrelated} = Enum.split_with(state.postings, &(detail_priority(&1, role) < 2))

    ordered = detail_order(relevant, role, intent[:founding_only] == true)
    {pending, overflow} = Enum.split(ordered, @details_per_refresh)
    without_detail = overflow ++ unrelated
    initial = %{state | postings: without_detail, details_limited: without_detail != []}

    state =
      Enum.reduce(pending, initial, fn item, state ->
        next = detail(item, state, now, get, clean)
        checkpoint.(partial(next, role, unrelated))
        next
      end)

    snapshot(state, role, unrelated)
  end

  defp snapshot(state, role, unrelated) do
    %{
      state
      | postings: Enum.map(state.postings, &elem(&1, 0)),
        sources:
          state.sources
          |> Enum.reverse()
          |> Enum.map(&add_detail_counts(&1, state, role, unrelated))
    }
  end

  defp partial(state, role, unrelated) do
    # Until the adapter finishes, expose only postings whose full detail
    # passed the guard; never resurrect metadata for an interrupted guard.
    snapshot(state, role, unrelated)
    |> Map.update!(:postings, &Enum.reject(&1, fn posting -> is_nil(posting.description) end))
  end

  defp record_listing({board, company, response}, state, now, checkpoint) do
    next =
      case response do
        {:ok, rows} ->
          Batch.report(state, :greenhouse, board, company, "listed", %{
            "rows_received" => length(rows),
            "scan_limited" => rows != []
          })

        {:error, reason} ->
          Batch.report_error(state, :greenhouse, board, company, reason, now)

        :paused ->
          Batch.report(state, :greenhouse, board, company, "paused")
      end

    checkpoint.(partial(next, nil, []))
    next
  end

  defp detail_order(items, role, false), do: fair_order(items, role)

  defp detail_order(items, role, true) do
    {explicit, adjacent} = Enum.split_with(items, &founding_title?/1)
    {first, remaining} = explicit |> fair_order(role) |> Enum.split(@details_per_refresh - 1)
    {probe, rest} = adjacent |> fair_order(role) |> Enum.split(1)
    {lead, after_probe} = Enum.split(first, 2)

    # Reserve a slot for a generic title when there is one. With no generic
    # candidate, the last explicit title can still use the fifth slot. Probe
    # early enough that it isn't always the first slot lost to the deadline.
    lead ++ probe ++ after_probe ++ remaining ++ rest
  end

  defp fair_order(items, role) do
    items
    |> Enum.group_by(fn {_, {board, _}} = item -> {detail_priority(item, role), board} end)
    |> Enum.flat_map(fn {_, items} -> items |> Enum.sort_by(&rank/1) |> Enum.with_index() end)
    |> Enum.sort_by(fn {item, position} ->
      {detail_priority(item, role), position, rank(item)}
    end)
    |> Enum.map(&elem(&1, 0))
  end

  defp founding_title?({posting, _}), do: Founding.title?(posting.title)
  defp detail_priority({posting, _}, role), do: Roles.title_priority(posting, role)

  defp rank({posting, _}) do
    edited = if posting.updated_at, do: -DateTime.to_unix(posting.updated_at), else: 0
    {Fields.priority(posting), edited, posting.id}
  end

  defp fetch_listing({board, company}, %{stopped: true} = state, _) do
    {{board, company, :paused}, state}
  end

  defp fetch_listing({board, company}, state, get) do
    case get.(Boards.url(:greenhouse, board)) do
      {:ok, %{"jobs" => jobs}} when is_list(jobs) -> {{board, company, {:ok, jobs}}, state}
      {:error, reason} -> {{board, company, {:error, reason}}, state}
      _ -> {{board, company, {:error, :invalid_response}}, state}
    end
  end

  defp scan_listings(listings, state, now, clean, intent) do
    allowances = listings |> Enum.map(fn {_, jobs} -> length(jobs) end) |> Batch.scan_allowances()

    scans =
      Enum.zip_with(listings, allowances, fn {{board, company}, jobs}, allowance ->
        {board, Enum.sort_by(jobs, &edited_order/1), allowance,
         &normalize(&1, board, company, now, clean)}
      end)

    rank = fn item ->
      priority = detail_priority(item, intent[:role])
      founding_priority = if intent[:founding_only] && !founding_title?(item), do: 1, else: 0
      {priority == 2, founding_priority, priority, rank(item)}
    end

    scans
    |> Batch.scan_fair(rank, &reserve_adjacent(&1, intent))
    |> Enum.reduce(state, fn {board, candidates, counts}, acc ->
      updated =
        Map.merge(counts, %{
          "normalized" => length(candidates),
          "out_of_scope" => Batch.out_of_scope(counts["excluded_in_adapter"])
        })

      %{acc | postings: candidates ++ acc.postings}
      |> Batch.apply_scan(counts)
      |> Map.update!(:sources, fn sources ->
        Enum.map(sources, fn
          %{"board" => ^board} = source -> Map.merge(source, updated)
          source -> source
        end)
      end)
    end)
  end

  defp reserve_adjacent(items, intent) do
    if intent[:founding_only] do
      limit = Batch.candidate_limit()
      {selected, remainder} = Enum.split(items, limit)
      adjacent? = &(detail_priority(&1, intent[:role]) < 2 and not founding_title?(&1))

      with false <- Enum.any?(selected, adjacent?),
           {_, _} = candidate <- Enum.find(remainder, adjacent?) do
        Enum.take(selected, limit - 1) ++ [candidate]
      else
        _ -> items
      end
    else
      items
    end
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
