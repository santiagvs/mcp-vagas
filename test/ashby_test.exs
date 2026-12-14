defmodule VagasMcp.AshbyTest do
  use ExUnit.Case, async: true

  alias VagasMcp.{Boards, Live, Triage}
  alias VagasMcp.Sources.Ashby

  @now ~U[2026-12-11 00:00:00Z]
  @base "https://api.ashbyhq.com/posting-api/job-board/canals"
  @greenhouse "https://boards-api.greenhouse.io/v1/boards/vtex/jobs"
  @boards [{"canals", "Canals"}]

  defp job(number, attributes \\ %{}) do
    suffix = number |> Integer.to_string() |> String.pad_leading(12, "0")

    Map.merge(
      %{
        "isListed" => true,
        "title" => "Backend Engineer",
        "location" => "Remote",
        "workplaceType" => "Remote",
        "secondaryLocations" => [
          %{
            "location" => "Brazil",
            "address" => %{"postalAddress" => %{"addressCountry" => "Brazil"}}
          }
        ],
        "jobUrl" => "https://jobs.ashbyhq.com/canals/00000000-0000-0000-0000-#{suffix}",
        "publishedAt" => "2026-12-10T00:00:00Z",
        "descriptionHtml" => "Minimum qualifications\n.NET\n\nNice to have\nAzure"
      },
      attributes
    )
  end

  defp response(jobs), do: {:ok, %{"apiVersion" => "1", "jobs" => jobs}}

  defmodule StubGuard do
    def available?(_), do: true
    def clean(_, :html, "flagged"), do: {:error, :guard_rejected}
    def clean(_, _, text), do: {:ok, text}
  end

  test "only processes public rows, interprets last publication, and ignores untrusted links" do
    jobs = [
      job(1),
      job(2, %{"publishedAt" => nil}),
      job(3, %{"publishedAt" => "2026-11-01T00:00:00Z"}),
      job(4, %{"isListed" => false}),
      job(5, %{"jobUrl" => "https://elsewhere.invalid/job"}),
      job(6, %{"descriptionHtml" => "flagged", "descriptionPlain" => "clean"}),
      job(7, %{"workplaceType" => "Hybrid"}),
      job(8, %{"location" => "LATAM", "secondaryLocations" => [], "publishedAt" => nil})
    ]

    snapshot =
      Ashby.load(@boards, @now, fn @base -> response(jobs) end, &StubGuard.clean(nil, &1, &2))

    assert snapshot.blocked == 1
    assert snapshot.invalid == 1
    assert [%{"rows_received" => 8, "listed_rows" => 7, "normalized" => 4}] = snapshot.sources

    triage = Triage.search(snapshot.postings, @now, fn _ -> :ok end)
    assert triage.excluded == %{"older_than_window" => 1}
    assert [{posting, _}] = triage.recent
    assert posting.publication_basis == :original_last
    assert posting.region == :eligible
    assert posting.status == :listed_original
    assert posting.required == [{0, ".NET"}]
    assert posting.preferred == [{0, "Azure"}]

    assert [{%{published_at: nil, region: :eligible}, _}] =
             triage.undated

    assert [{%{published_at: nil, region: :unknown}, _}] = triage.location_review
  end

  test "allows only configured API paths without queries or extra segments" do
    assert Boards.allowed_url?(@base)
    assert Boards.allowed_url?("https://boards-api.greenhouse.io/v1/boards/wikimedia/jobs/123")
    refute Boards.allowed_url?(@base <> "?includeCompensation=true")
    refute Boards.allowed_url?(@base <> "/123")
    refute Boards.allowed_url?("https://api.ashbyhq.com/posting-api/job-board/unknown")
    assert {:error, :invalid_config} = Boards.select(:ashby, "canals,canals")
  end

  test "unavailable or malformed boards do not imply closed postings" do
    for {response, status} <- [
          {{:error, :network_or_limit}, "unavailable"},
          {{:ok, %{"jobs" => [job(1)]}}, "invalid_response"}
        ] do
      assert %{postings: [], sources: [%{"status" => ^status}]} =
               Ashby.load(@boards, @now, fn @base -> response end, &StubGuard.clean(nil, &1, &2))
    end
  end

  test "scans guarded metadata beyond row 30 but never sends unrelated descriptions to the guard" do
    unrelated =
      for number <- 1..36,
          do: job(number, %{"title" => "Accountant", "descriptionHtml" => "never inspect"})

    target = job(37, %{"publishedAt" => "2026-12-09T00:00:00Z"})

    truncated_rows =
      for number <- 38..95, do: job(number, %{"title" => "Accountant", "publishedAt" => nil})

    guard = fn
      :html, "never inspect" -> flunk("unrelated description processed")
      _, text -> {:ok, text}
    end

    assert %{postings: [%{title: "Backend Engineer"}], sources: [source]} =
             Ashby.load(
               @boards,
               @now,
               fn @base -> response(unrelated ++ [target] ++ truncated_rows) end,
               guard
             )

    assert %{
             "rows_received" => 95,
             "rows_examined" => 90,
             "unexamined_rows" => 5,
             "excluded_in_adapter" => %{"role" => 89},
             "scan_limited" => true,
             "refresh_budget_exhausted" => false
           } = source
  end

  test "accepts case variation only on the known board segment of public listing URLs" do
    path = Boards.url(:ashby, "reacher")
    uuid = "00000000-0000-0000-0000-000000000001"
    official = "https://jobs.ashbyhq.com/Reacher/#{uuid}"

    jobs = [
      job(1, %{"jobUrl" => official, "title" => "Product Engineer"}),
      job(2, %{"jobUrl" => official <> "?next=elsewhere"}),
      job(3, %{"jobUrl" => "https://jobs.ashbyhq.com/other/#{uuid}"})
    ]

    assert %{postings: [posting], invalid: 2} =
             Ashby.load(
               [{"reacher", "Reacher"}],
               @now,
               fn ^path -> response(jobs) end,
               &StubGuard.clean(nil, &1, &2)
             )

    assert posting.id == "ashby-reacher-#{uuid}"
    assert posting.url == "https://jobs.ashbyhq.com/reacher/#{uuid}"
    assert posting.role == :product_engineer
  end

  test "enforces a combined refresh limit and keeps unrelated candidates out of the lot" do
    ashby = "ascertain,canals,infisical,reacher,savvy,supabase"

    assert {:ok, %{greenhouse: greenhouse, ashby: batch}} =
             Boards.configured("sezzle,canonical", ashby)

    assert length(greenhouse) + length(batch) == 8
    assert {:error, :invalid_config} = Boards.configured("sezzle,canonical,vtex", ashby)
    assert {:error, :invalid_config} = Boards.configured(nil, "")
    assert {:error, :invalid_config} = Boards.configured("charterup", "")
    assert {:error, :invalid_config} = Boards.configured(nil, "clipbook")
  end

  test "Greenhouse throttling does not pause Ashby; details use the cached posting only" do
    me = self()
    {:ok, clock} = Agent.start_link(fn -> @now end)

    get = fn url ->
      send(me, {:request, url})

      case url do
        @greenhouse -> {:error, {:rate_limited, "7200"}}
        @base -> response([job(1)])
      end
    end

    config = {:ok, %{greenhouse: [{"vtex", "VTEX"}], ashby: @boards}, "test"}

    {:ok, pid} =
      GenServer.start_link(Live, {config, get, StubGuard, fn -> Agent.get(clock, & &1) end})

    assert {:ok, [%{stopped: true}, %{postings: [%{id: id}]}], @now} =
             GenServer.call(pid, :snapshot)

    assert_receive {:request, @greenhouse}
    assert_receive {:request, @base}
    assert %{id: ^id, source: "ashby"} = GenServer.call(pid, {:job, id})
    assert {:ok, [_, _], @now} = GenServer.call(pid, :snapshot)
    refute_received {:request, _}

    Agent.update(clock, &DateTime.add(&1, 3_601))

    assert {:ok, [%{sources: [%{"status" => "paused"}]}, %{postings: [_]}], _} =
             GenServer.call(pid, :snapshot)

    assert_receive {:request, @base}
    refute_received {:request, @greenhouse}
  end
end
