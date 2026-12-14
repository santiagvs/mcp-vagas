defmodule VagasMcp.FoundingTest do
  use ExUnit.Case, async: true

  alias VagasMcp.{Fixtures, Founding, Triage}
  alias VagasMcp.Sources.Fields

  test "a founding title is searchable without claiming team size" do
    assert Fields.role("Founding Engineer") == :software_engineer
    assert Fields.role("Founding Full-Stack Engineer") == :full_stack
    assert Fields.role("Founding Backend Engineer") == :backend

    assert Founding.signal("Founding Engineer", "You'll join a two-person engineering team.") ==
             :title_only
  end

  test "matches hiring claims, not past experience or scoped ordinals" do
    assert Founding.signal("Backend Engineer", "You’ll be our first engineering hire.") ==
             :ad_says_first

    assert Founding.signal("Software Engineer", "We're hiring our second engineer.") ==
             :ad_says_second

    refute Founding.signal("Software Engineer", "Prior experience as a founding engineer.")
    refute Founding.signal("Backend Engineer", "You'll be our first engineer in this region.")

    refute Founding.signal(
             "Backend Engineer",
             "You'd be our first engineering hire outside the founding team."
           )
  end

  test "opt-in filter combines with role and excludes postings rejected by the guard" do
    [base | _] = Fixtures.postings()

    postings = [
      %{base | title: "Founding Backend Engineer", role: :backend},
      %{
        base
        | title: "Software Engineer",
          role: :software_engineer,
          description: "You'll be our first engineering hire."
      },
      %{
        base
        | title: "Backend Engineer",
          role: :backend,
          description: "You'll be our second engineer."
      },
      %{base | title: "Backend Engineer", role: :backend, description: nil}
    ]

    check = fn posting -> if posting.description != "You'll be our second engineer.", do: :ok end

    result =
      Triage.search(postings, Fixtures.now(), check, founding_only: true, role: "backend")
      |> Triage.public(10)

    assert [%{"title" => "Founding Backend Engineer", "founding_signal" => "title_only"}] =
             result["ambitious"]

    assert result["blocked_by_guard"] == 1
  end
end
