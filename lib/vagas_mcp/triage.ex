defmodule VagasMcp.Triage do
  @moduledoc false
  alias VagasMcp.{Posting, PostingGuard}

  @roles [:software_engineer, :backend, :product_engineer, :full_stack]

  def roles, do: Enum.map(@roles, &Atom.to_string/1)

  def search(postings, now, guard, options \\ []) do
    role = Keyword.get(options, :role)
    {checked, rejected} = Enum.split_with(postings, &PostingGuard.allow?(&1, guard))

    {entries, excluded} =
      Enum.reduce(checked, {[], %{}}, fn posting, {entries, excluded} ->
        reason =
          cond do
            posting.role not in @roles -> :role
            role != nil and Atom.to_string(posting.role) != role -> :role
            posting.status == :closed -> :closed
            location_rank(posting) == :excluded -> :location
            true -> publication_bucket(posting, now)
          end

        if reason in [:recent, :undated] do
          {[{posting, reason} | entries], excluded}
        else
          {entries, Map.update(excluded, Atom.to_string(reason), 1, &(&1 + 1))}
        end
      end)

    # Keep the identities of aliases even when a different copy is shown. The private
    # search needs those identities to recognize applications made to another copy.
    groups = entries |> Enum.reverse() |> Enum.reduce([], &group/2)

    %{
      recent: select(groups, :recent),
      undated: select(groups, :undated),
      blocked_by_guard: length(rejected),
      excluded: excluded,
      duplicates_removed: length(entries) - length(groups)
    }
  end

  def public(result, limit) do
    recent = Enum.take(result.recent, limit)
    undated = Enum.take(result.undated, limit - length(recent))

    %{
      "recent" => Enum.map(recent, fn {posting, _keys} -> Posting.public(posting) end),
      "undated" => Enum.map(undated, fn {posting, _keys} -> Posting.public(posting) end),
      "blocked_by_guard" => result.blocked_by_guard,
      "truncated" => length(result.recent) + length(result.undated) > limit
    }
  end

  def private(result, profile, history) do
    %{
      "history_checked" => match?(%MapSet{}, history),
      "profile_checked" => is_map(profile),
      "recent" => private_bucket(result.recent, profile, history),
      "undated" => private_bucket(result.undated, profile, history),
      "blocked_by_guard" => result.blocked_by_guard
    }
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

  defp select(groups, bucket) do
    groups
    |> Enum.filter(fn {{_, group_bucket}, _keys} -> group_bucket == bucket end)
    |> Enum.sort_by(fn {entry, _keys} -> rank(entry) end)
    |> Enum.map(fn {{posting, _bucket}, keys} -> {posting, keys} end)
  end

  defp rank({posting, bucket}) do
    time =
      if bucket == :recent, do: -DateTime.to_unix(posting.published_at, :microsecond), else: 0

    {if(bucket == :recent, do: 0, else: 1), location_rank(posting), time, posting.id}
  end

  defp publication_bucket(%{published_at: %DateTime{} = date, publication_basis: basis}, now)
       when basis in [:original_first, :original_last] do
    age = DateTime.diff(now, date, :microsecond)

    cond do
      age < 0 -> :future_publication
      age <= 7 * 86_400 * 1_000_000 -> :recent
      true -> :older_than_window
    end
  end

  defp publication_bucket(_posting, _now), do: :undated

  defp location_rank(%{modality: :remote, region: :eligible}), do: 0
  defp location_rank(%{modality: :remote, region: :unknown}), do: 1
  defp location_rank(%{region: :excluded}), do: :excluded

  defp location_rank(%{modality: modality, location: location})
       when modality in [:hybrid, :onsite] do
    if Regex.match?(~r/\bcuritiba\b/iu, location), do: 2, else: :excluded
  end

  defp location_rank(%{modality: :unknown, region: :unknown, source: source})
       when source in ["greenhouse", "ashby"],
       do: 3

  defp location_rank(_posting), do: :excluded
end
