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

  test "uses a rolling 14-day UTC window and never substitutes updated_at for publication" do
    now = ~U[2026-12-14 00:46:33.533665Z]
    boundary = ~U[2026-11-30 00:46:33.533665Z]

    postings = [
      sample("boundary", published_at: boundary),
      sample("outside", published_at: DateTime.add(boundary, -1, :microsecond), updated_at: now),
      sample("future", published_at: DateTime.add(now, 1, :microsecond)),
      sample("at-now", published_at: now, publication_basis: :original_last),
      sample("updated-only",
        published_at: nil,
        publication_basis: nil,
        updated_at: now,
        status: :unconfirmed
      )
    ]

    result = Triage.search(postings, now, &Fixtures.guard_simulado/1, window_days: 14)
    assert result.excluded == %{"older_than_window" => 1, "future_publication" => 1}
    public = Triage.public(result, 20)
    assert public["window_days"] == 14
    assert ids(public["recent"]) == ["at-now", "boundary"]

    assert [
             %{
               "id" => "updated-only",
               "publication" => %{"date" => nil, "basis" => nil},
               "availability" => %{"status" => "unconfirmed"}
             }
           ] = public["undated"]
  end

  test "backend evidence can come from explicit responsibilities, not adjacent work or tech mentions" do
    postings = [
      sample("hybrid-role", title: "Full Stack / Backend Engineer", role: :full_stack),
      sample("backend-duty",
        title: "Senior Software Engineer",
        role: :software_engineer,
        description: "Build and maintain our REST APIs."
      ),
      sample("frontend-only",
        title: "Software Engineer",
        role: :software_engineer,
        description: "Build user interfaces consuming REST APIs. Experience working with .NET."
      ),
      sample("ambiguous", title: "Full Stack Engineer", role: :full_stack, description: nil),
      sample("blocked",
        title: "Software Engineer",
        role: :software_engineer,
        description: "Build APIs."
      )
    ]

    result =
      Triage.search(postings, Fixtures.now(), fn p -> if(p.id != "blocked", do: :ok) end,
        role: "backend"
      )

    assert result.excluded == %{"role" => 1, "role_unverified" => 1}
    assert result.blocked_by_guard == 1

    public = Triage.public(result, 20)

    assert [
             %{
               "id" => "backend-duty",
               "role" => "software_engineer",
               "backend_evidence" => "description"
             }
           ] = public["ambitious"]

    assert [
             %{"id" => "hybrid-role", "role" => "full_stack", "backend_evidence" => "title"}
           ] = public["recent"]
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
