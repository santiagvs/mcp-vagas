defmodule VagasMcp.Triage do
  @moduledoc false
  alias VagasMcp.{Posting, PostingGuard, Roles}

  @roles [:software_engineer, :backend, :product_engineer, :full_stack]
  @windows [7, 14, 30]
  @default_window 7
  @buckets [:recent, :undated, :ambitious, :location_review]

  def roles, do: Enum.map(@roles, &Atom.to_string/1)
  def max_window, do: List.last(@windows)

  def tool_options(arguments) do
    [
      role: arguments["role"],
      founding_only: Map.get(arguments, "founding_only", false),
      window_days: Map.get(arguments, "window_days", @default_window)
    ]
  end

  def search(postings, now, guard, options \\ []) do
    role = Keyword.get(options, :role)
    founding_only = Keyword.get(options, :founding_only, false)
    window = Keyword.get(options, :window_days, @default_window)
    {checked, rejected} = Enum.split_with(postings, &PostingGuard.allow?(&1, guard))

    {entries, excluded, excluded_by_board} =
      Enum.reduce(checked, {[], %{}, %{}}, fn posting, {entries, excluded, by_board} ->
        reason =
          cond do
            posting.role not in @roles ->
              :role

            posting.status == :closed ->
              :closed

            location_rank(posting) == :excluded ->
              :location

            role != nil and is_nil(Roles.evidence(posting, role)) ->
              if Roles.title_priority(posting, role) == 1 and
                   not Posting.description_checked?(posting),
                 do: :role_unverified,
                 else: :role

            founding_only and is_nil(Posting.founding_signal(posting)) ->
              :no_founding_signal

            true ->
              publication_bucket(posting, now, window)
          end

        if reason in [:recent, :undated] do
          {[{posting, reason} | entries], excluded, by_board}
        else
          label = Atom.to_string(reason)
          count = fn counts -> Map.update(counts, label, 1, &(&1 + 1)) end

          {entries, count.(excluded),
           Map.update(by_board, board_key(posting), %{label => 1}, count)}
        end
      end)

    # Keep the identities of aliases even when a different copy is shown. The private
    # search needs those identities to recognize applications made to another copy.
    groups = entries |> Enum.reverse() |> Enum.reduce([], &group/2)

    Map.merge(classify_groups(groups), %{
      blocked_by_guard: length(rejected),
      excluded: excluded,
      excluded_by_board: excluded_by_board,
      window_days: window,
      duplicates_removed: length(entries) - length(groups)
    })
  end

  def public(result, limit) do
    {buckets, left} =
      Enum.map_reduce(@buckets, limit, fn bucket, left ->
        postings = Enum.take(Map.fetch!(result, bucket), left)
        visible = Enum.map(postings, fn {posting, _keys} -> Posting.public(posting) end)
        {{Atom.to_string(bucket), visible}, left - length(visible)}
      end)

    Map.merge(Map.new(buckets), %{
      "blocked_by_guard" => result.blocked_by_guard,
      "window_days" => result.window_days,
      "truncated" => Enum.sum_by(@buckets, &length(Map.fetch!(result, &1))) > limit - left
    })
  end

  def board_key(posting) do
    [board | _] = String.split(posting.source_id, "/", parts: 2)
    {posting.source, board}
  end

  def private(result, profile, history) do
    buckets =
      Map.new(@buckets, fn bucket ->
        {Atom.to_string(bucket), private_bucket(Map.fetch!(result, bucket), profile, history)}
      end)

    Map.merge(buckets, %{
      "history_checked" => match?(%MapSet{}, history),
      "profile_checked" => is_map(profile),
      "blocked_by_guard" => result.blocked_by_guard
    })
  end

  defp private_bucket(entries, profile, history) do
    for {posting, keys} <- entries,
        not applied?(keys, history),
        do:
          Map.put(Posting.public(posting), "fit", %{
            "required" => fit(posting.required, profile),
            "preferred" => fit(posting.preferred, profile),
            "ambiguous" => posting.ambiguous
          })
  end

  defp applied?(keys, %MapSet{} = history), do: not MapSet.disjoint?(keys, history)
  defp applied?(_keys, _history), do: false

  defp fit(requirements, profile) do
    Enum.map(requirements, fn {key, excerpt} ->
      evidence = if is_map(profile), do: Map.get(profile, key)

      %{
        "requirement" => excerpt,
        "profile_evidence" => evidence,
        "assessment" =>
          cond do
            is_nil(profile) -> "profile_unavailable"
            is_nil(evidence) -> "no_evidence"
            true -> "evidence_found"
          end
      }
    end)
  end

  defp group({posting, _bucket} = entry, groups) do
    keys = MapSet.new([Posting.identity(posting), posting.url])

    {matches, independent} =
      Enum.split_with(groups, fn {_, k} -> not MapSet.disjoint?(keys, k) end)

    keys = Enum.reduce(matches, keys, fn {_, k}, acc -> MapSet.union(acc, k) end)
    best = [entry | Enum.map(matches, &elem(&1, 0))] |> Enum.min_by(&rank/1)
    [{best, keys} | independent]
  end

  defp classify_groups(groups) do
    groups
    |> Enum.sort_by(fn {entry, _keys} -> rank(entry) end)
    |> Enum.group_by(
      fn {{posting, date}, _keys} ->
        cond do
          Posting.location_issue(posting) -> :location_review
          Posting.ambitious?(posting) -> :ambitious
          true -> date
        end
      end,
      fn {{posting, _date}, keys} -> {posting, keys} end
    )
    |> then(fn classified -> Map.new(@buckets, &{&1, Map.get(classified, &1, [])}) end)
  end

  def visible(result), do: Enum.flat_map(@buckets, &Map.fetch!(result, &1))

  defp rank({posting, bucket}) do
    time =
      if bucket == :recent, do: -DateTime.to_unix(posting.published_at, :microsecond), else: 0

    {location_rank(posting), if(bucket == :recent, do: 0, else: 1), time, posting.id}
  end

  defp publication_bucket(
         %{published_at: %DateTime{} = date, publication_basis: basis},
         now,
         window
       )
       when basis in [:original_first, :original_last] do
    age = DateTime.diff(now, date, :microsecond)

    cond do
      age < 0 -> :future_publication
      age <= window * 86_400 * 1_000_000 -> :recent
      true -> :older_than_window
    end
  end

  defp publication_bucket(_posting, _now, _window), do: :undated

  defp location_rank(%{region: :excluded}), do: :excluded

  defp location_rank(%Posting{} = posting) do
    if Posting.location_issue(posting), do: 2, else: confirmed_location_rank(posting)
  end

  defp confirmed_location_rank(%{modality: :remote, region: :eligible}), do: 0

  defp confirmed_location_rank(%{modality: modality, location: location, location_claims: claims})
       when modality in [:hybrid, :onsite] do
    if Regex.match?(~r/\bcuritiba\b/iu, location) or match?(%{"body_city" => "Curitiba"}, claims),
      do: 1,
      else: :excluded
  end

  defp confirmed_location_rank(_posting), do: :excluded
end
