defmodule VagasMcp.TriageTest do
  use ExUnit.Case, async: true
  alias VagasMcp.{Fixtures, PostingGuard, Triage}

  test "ranks a remote position, groups dates, deduplicates and keeps the public search neutral" do
    result = search() |> Triage.public(20)

    assert ids(result["recent"]) == ["elixir-remoto", "fullstack-ja-enviada", "dotnet-curitiba"]
    assert ids(result["undated"]) == ["produto-sem-data"]
    assert result["blocked_by_guard"] == 2
    assert hd(result["recent"])["availability"]["status"] == "listed_original"
    assert hd(result["undated"])["publication"] == %{"date" => nil, "basis" => nil}
  end

  test "filters independently of stack and caps results across both groups" do
    result = search(role: "backend") |> Triage.public(20)
    assert ids(result["recent"]) == ["elixir-remoto", "dotnet-curitiba"]

    limited = search() |> Triage.public(2)
    assert ids(limited["recent"]) == ["elixir-remoto", "fullstack-ja-enviada"]
    assert limited["undated"] == []
    assert limited["truncated"]
  end

  test "includes the exact seven-day boundary, excludes future and old originals" do
    now = Fixtures.now()
    boundary = DateTime.add(now, -7, :day)

    postings = [
      sample("boundary", published_at: boundary),
      sample("too-old", published_at: DateTime.add(boundary, -1, :microsecond), updated_at: now),
      sample("future", published_at: DateTime.add(now, 1, :microsecond)),
      sample("aggregated", published_at: now, publication_basis: :aggregator),
      sample("last-published", published_at: now, publication_basis: :original_last),
      sample("date-only", published_at: DateTime.to_date(now)),
      sample("closed", published_at: now, status: :closed),
      sample("unknown-status", published_at: now, status: :unconfirmed)
    ]

    result = postings |> Triage.search(now, &Fixtures.guard_simulado/1) |> Triage.public(20)
    assert ids(result["recent"]) == ["last-published", "unknown-status", "boundary"]
    assert hd(result["recent"])["publication"]["basis"] == "original_last"
    assert Enum.at(result["recent"], 1)["availability"]["status"] == "unconfirmed"
    assert ids(result["undated"]) == ["aggregated", "date-only"]
  end

  test "only the private view suppresses applied jobs and compares evidence by requirement type" do
    result = search() |> Triage.private(Fixtures.profile(), Fixtures.history())
    assert result["history_checked"]
    assert result["profile_checked"]
    assert ids(result["recent"]) == ["elixir-remoto", "dotnet-curitiba"]

    fit = hd(result["recent"])["fit"]
    assert Enum.all?(fit["required"], &(&1["assessment"] == "evidence_found"))
    assert [%{"assessment" => "no_evidence", "profile_evidence" => nil}] = fit["preferred"]
    assert fit["ambiguous"] == ["Escopo de plantão a confirmar"]
  end

  test "recognizes an application submitted to a duplicate copy" do
    result =
      search()
      |> Triage.private(nil, MapSet.new([{"fixtures", "replica"}]))

    refute "elixir-remoto" in ids(result["recent"])
    refute result["profile_checked"]
  end

  test "states when profile or history could not be checked" do
    result = search() |> Triage.private(nil, nil)
    refute result["history_checked"]
    refute result["profile_checked"]
    assert "fullstack-ja-enviada" in ids(result["recent"])
    assert hd(hd(result["recent"])["fit"]["required"])["assessment"] == "profile_unavailable"
  end

  test "the guard fails closed without a callable, on a refusal, or on invalid output or crash" do
    [posting | _] = Fixtures.postings()
    refute PostingGuard.allow?(posting, nil)
    refute PostingGuard.allow?(posting, fn _ -> {:error, :timeout} end)
    refute PostingGuard.allow?(posting, fn _ -> {:ok, :unexpected_reply} end)
    refute PostingGuard.allow?(posting, fn _ -> raise "fake guard crash" end)
    refute PostingGuard.allow?(%{posting | source: "external"}, &Fixtures.guard_simulado/1)
  end

  defp search(options \\ []) do
    Triage.search(Fixtures.postings(), Fixtures.now(), &Fixtures.guard_simulado/1, options)
  end

  defp ids(items), do: Enum.map(items, & &1["id"])

  defp sample(id, attributes) do
    [posting | _] = Fixtures.postings()

    struct!(
      %{posting | id: id, source_id: id, url: "https://example.invalid/vagas/#{id}"},
      attributes
    )
  end
end
