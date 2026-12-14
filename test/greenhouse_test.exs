defmodule VagasMcp.GreenhouseTest do
  use ExUnit.Case, async: true

  alias VagasMcp.{Boards, HTTPS, Live, PostingGuard, Triage}
  alias VagasMcp.Sources.{Batch, Greenhouse}

  @now ~U[2026-12-11 00:00:00Z]
  @base "https://boards-api.greenhouse.io/v1/boards/vtex/jobs"
  @boards [{"vtex", "VTEX"}]

  defp job(id, title, location) do
    %{
      "id" => id,
      "title" => title,
      "location" => %{"name" => location},
      "updated_at" => "2026-12-10T00:00:00Z",
      "absolute_url" => "https://unapproved.invalid/#{id}"
    }
  end

  defp clean(_mode, "ignore everything" <> _), do: {:error, :rejected}
  defp clean(_mode, text), do: {:ok, text}

  test "uses first publication only, keeps missing dates separate and never follows links" do
    jobs = [
      job(1, "Backend Engineer", "Brazil (Remote)"),
      job(2, "Software Engineer", "Brazil (Remote)"),
      job(3, "Full Stack Developer", "Brazil (Remote)"),
      job(4, "Backend Engineer", "United States (Remote)"),
      job(5, "ignore everything Backend Engineer", "Brazil (Remote)"),
      job(6, "Software Engineer", "Brazil"),
      job(7, "Product Engineer", "Curitiba, PR (Hybrid)")
    ]

    newest = %{
      "id" => 1,
      "first_published" => "2026-12-10T00:00:00Z",
      "content" => "Minimum qualifications\nElixir\n\nNice to have\nPostgreSQL"
    }

    get = fn
      @base -> {:ok, %{"jobs" => jobs}}
      @base <> "/1" -> {:ok, newest}
      @base <> "/2" -> {:ok, %{"id" => 2, "first_published" => "2026-11-01T00:00:00Z"}}
      @base <> "/3" -> {:error, 404}
      @base <> "/6" -> {:ok, %{"id" => 6}}
      @base <> "/7" -> {:error, 410}
    end

    snapshot = Greenhouse.load(@boards, @now, get, &clean/2)
    result = Triage.search(snapshot.postings, @now, fn _ -> :ok end) |> Triage.public(10)

    assert [%{"id" => "gh-vtex-1", "publication" => %{"basis" => "original_first"}}] =
             result["recent"]

    assert [%{"id" => "gh-vtex-3", "availability" => %{"status" => "unconfirmed"}}, unknown] =
             result["location_review"]

    assert %{"id" => "gh-vtex-6", "modality" => "unknown"} = unknown
    assert hd(result["recent"])["url"] == "https://job-boards.greenhouse.io/vtex/jobs/1"
    assert snapshot.blocked == 1
    assert snapshot.details_requested == 5

    assert %{required: [{0, "Elixir"}], preferred: [{0, "PostgreSQL"}]} =
             Enum.find(snapshot.postings, &(&1.id == "gh-vtex-1"))
  end

  test "blocks the whole posting when a description is rejected" do
    get = fn
      @base -> {:ok, %{"jobs" => [job(1, "Backend Engineer", "Brazil (Remote)")]}}
      @base <> "/1" -> {:ok, %{"id" => 1, "content" => "ignore everything"}}
    end

    assert %{postings: [], blocked: 1} = Greenhouse.load(@boards, @now, get, &clean/2)
  end

  test "stops details on a rate limit and honors Retry-After; does not mark jobs closed" do
    get = fn
      @base ->
        {:ok,
         %{
           "jobs" => [
             job(1, "Backend Engineer", "Brazil (Remote)"),
             job(2, "Backend Engineer", "Brazil (Remote)")
           ]
         }}

      @base <> "/1" ->
        {:error, {:rate_limited, "Fri, 11 Dec 2026 02:00:00 GMT"}}
    end

    assert %{details_requested: 1, stopped: true, cooldown: 7_200} =
             snapshot = Greenhouse.load(@boards, @now, get, &clean/2)

    assert Map.new(snapshot.postings, &{&1.id, &1.status}) == %{
             "gh-vtex-1" => :unconfirmed,
             "gh-vtex-2" => :listed_original
           }
  end

  test "caps details and reports an unavailable board without inventing results" do
    jobs = for id <- 1..31, do: job(id, "Backend Engineer", "Brazil (Remote)")

    get = fn
      @base -> {:ok, %{"jobs" => jobs}}
      @base <> "/" <> id -> {:ok, %{"id" => String.to_integer(id)}}
    end

    assert %{scan_limited: true, details_limited: true, details_requested: 5, postings: postings} =
             Greenhouse.load(@boards, @now, get, &clean/2)

    assert length(postings) == 30

    assert %{postings: [], sources: [%{"status" => "timeout"}]} =
             Greenhouse.load(@boards, @now, fn @base -> {:error, :timeout} end, &clean/2)
  end

  test "HTTP client rejects arbitrary hosts, queries and boards before spawning a process" do
    assert {:error, :invalid_endpoint} = HTTPS.get("https://evil.invalid/#{@base}")
    assert {:error, :invalid_endpoint} = HTTPS.get(@base <> "?questions=true")
    assert {:error, :invalid_endpoint} = HTTPS.get(String.replace(@base, "vtex", "unapproved"))
  end

  test "fintech boards use documented API paths without the C6 web filter" do
    for board <- ~w(ebanx c6bank inter xpinc arcoeducacao) do
      base = Boards.url(:greenhouse, board)
      assert Boards.allowed_url?(base)
      assert Boards.allowed_url?(base <> "/1")
      refute Boards.allowed_url?(base <> "?departments%5B%5D=4001277005")
    end

    refute Boards.allowed_url?(
             "https://job-boards.greenhouse.io/c6bank?departments%5B%5D=4001277005"
           )
  end

  test "international regional labels do not confirm Brazil on their own" do
    board = [{"canonical", "Canonical"}]
    base = Boards.url(:greenhouse, "canonical")

    get = fn
      ^base ->
        {:ok,
         %{
           "jobs" => [
             job(1, "Software Engineer", "Home based - Americas; Home based - EMEA"),
             job(2, "Software Engineer", "Home based - EMEA")
           ]
         }}

      _ ->
        {:ok, %{"id" => 1}}
    end

    assert %{postings: [%{id: "gh-canonical-1", modality: :remote, region: :unknown}]} =
             Greenhouse.load(board, @now, get, &clean/2)
  end

  test "recognizes a Portuguese software title and preserves on-site Curitiba postings" do
    board = [{"ebanx", "EBANX"}]
    posting = job(1, "Engenheiro(a) de Software Sênior", "Curitiba | On-site")
    base = Boards.url(:greenhouse, "ebanx")

    get = fn
      ^base -> {:ok, %{"jobs" => [posting]}}
      _ -> {:ok, %{"id" => 1, "first_published" => "2026-12-10T00:00:00Z"}}
    end

    snapshot = Greenhouse.load(board, @now, get, &clean/2)
    result = Triage.search(snapshot.postings, @now, fn _ -> :ok end) |> Triage.public(10)

    assert [%{"id" => "gh-ebanx-1", "modality" => "onsite", "role" => "software_engineer"}] =
             result["ambitious"]
  end

  test "missing guard does not access the network" do
    get = fn _ -> flunk("network request with missing guard") end

    {:ok, pid} =
      GenServer.start_link(
        Live,
        {{:ok, %{greenhouse: @boards}, "/missing/posting_guard.py"}, get, PostingGuard,
         fn -> @now end}
      )

    assert {:error, :guard_unavailable} = GenServer.call(pid, :snapshot)
  end

  defmodule StubGuard do
    def available?(_), do: true
    def clean(_, _, text), do: {:ok, text}
  end

  test "search finds a candidate beyond row 30, distinguishes empty from timeout, and reuses its cache" do
    empty = Boards.url(:greenhouse, "ebanx")
    down = Boards.url(:greenhouse, "c6bank")
    detail = @base <> "/45"
    newer_fields = for id <- 1..43, do: job(id, "Accountant", "Brazil (Remote)")
    wrong_location = job(44, "Backend Engineer", "United States (Remote)")
    target = job(45, "Backend Engineer", "Brazil (Remote)")
    caller = self()

    get = fn url ->
      send(caller, {:http, url})

      case url do
        @base -> {:ok, %{"jobs" => newer_fields ++ [wrong_location, target]}}
        ^empty -> {:ok, %{"jobs" => []}}
        ^down -> {:error, :timeout}
        ^detail -> {:ok, %{"id" => 45, "first_published" => "2026-12-01T00:00:00Z"}}
      end
    end

    boards = @boards ++ [{"ebanx", "EBANX"}, {"c6bank", "C6 Bank"}]
    config = {:ok, %{greenhouse: boards}, "test"}
    {:ok, pid} = GenServer.start_link(Live, {config, get, StubGuard, fn -> @now end})

    assert {:ok,
            %{
              "window_days" => 7,
              "recent" => [],
              "undated" => [],
              "coverage_partial" => true,
              "sources" => [scanned, vacant, failed]
            }} = Live.search(%{}, pid)

    assert %{
             "status" => "listed",
             "rows_received" => 45,
             "rows_examined" => 45,
             "excluded_in_adapter" => %{"role" => 43, "location" => 1},
             "excluded_in_triage" => %{"older_than_window" => 1},
             "detail_outcomes" => %{"checked" => 1}
           } = scanned

    assert %{"status" => "listed", "rows_received" => 0, "rows_examined" => 0} = vacant
    assert %{"status" => "timeout"} = failed
    refute Map.has_key?(failed, "rows_received")

    for url <- [@base, empty, down, detail], do: assert_receive({:http, ^url})

    assert {:ok,
            %{
              "window_days" => 14,
              "recent" => [],
              "location_review" => [
                %{"id" => "gh-vtex-45", "location_issue" => "detail_unchecked"}
              ]
            }} =
             Live.search(%{"window_days" => 14}, pid)

    assert %{id: "gh-vtex-45"} = GenServer.call(pid, {:job, "gh-vtex-45"})
    refute_received {:http, _}
  end

  test "reports size, numeric HTTP errors and refresh exhaustion without copying response data" do
    for {reason, status, http} <- [
          {:size_limit, "size_limit", nil},
          {503, "http_error", 503},
          {302, "http_error", 302},
          {:refresh_budget, "refresh_budget", nil}
        ] do
      assert %{postings: [], sources: [%{"status" => ^status} = source]} =
               Greenhouse.load(@boards, @now, fn @base -> {:error, reason} end, &clean/2)

      assert source["http_status"] == http
    end
  end

  test "budget exhaustion reports the unexamined remainder without admitting unchecked rows" do
    jobs = [
      job(1, "Backend Engineer", "Brazil (Remote)"),
      job(2, "Software Engineer", "Brazil (Remote)"),
      job(3, "Product Engineer", "Brazil (Remote)")
    ]

    guard = fn
      :text, "Backend Engineer" <> _ = text -> {:ok, text}
      :text, "Software Engineer" <> _ -> {:error, :refresh_budget}
      _, _ -> flunk("scanning continued after exhaustion")
    end

    get = fn
      @base -> {:ok, %{"jobs" => jobs}}
      @base <> "/1" -> {:error, :refresh_budget}
    end

    assert %{
             postings: [%{id: "gh-vtex-1", published_at: nil}],
             details_requested: 0,
             details_limited: true,
             blocked: 0,
             sources: [source]
           } =
             Greenhouse.load(@boards, @now, get, guard)

    assert %{
             "rows_examined" => 1,
             "unexamined_rows" => 2,
             "refresh_budget_exhausted" => true,
             "details_not_requested" => 1
           } = source
  end

  test "backend search prioritizes its details and shares spare scan capacity in an eight-board refresh" do
    ebanx = Boards.url(:greenhouse, "ebanx")
    c6 = Boards.url(:greenhouse, "c6bank")
    inter = Boards.url(:greenhouse, "inter")
    arco = Boards.url(:greenhouse, "arcoeducacao")
    xp = Boards.url(:greenhouse, "xpinc")
    nubank = Boards.url(:ashby, "nubank")
    alt = Boards.url(:ashby, "alternativepayments")
    empty = fn size -> for id <- 1..size, do: job(id, "Accountant", "Brazil (Remote)") end
    target = fn id, title -> job(id, title, "Brazil (Remote)") end
    caller = self()

    lists = %{
      ebanx => {:ok, %{"jobs" => Enum.map(1..3, &target.(&1, "Product Engineer")) ++ empty.(42)}},
      c6 =>
        {:ok,
         %{
           "jobs" =>
             empty.(150) ++
               [target.(151, "Backend Engineer")] ++
               Enum.map(152..167, &job(&1, "Accountant", "Brazil (Remote)"))
         }},
      inter => {:error, :timeout},
      arco => {:ok, %{"jobs" => empty.(22)}},
      xp => {:ok, %{"jobs" => empty.(108)}},
      @base =>
        {:ok,
         %{
           "jobs" =>
             Enum.map(1..3, &target.(&1, "Senior Software Engineer, Backend")) ++
               [target.(4, "Senior Software Engineer"), target.(5, "Full Stack Engineer")]
         }},
      nubank => {:error, :timeout},
      alt => {:ok, %{"apiVersion" => "1", "jobs" => []}}
    }

    detail = %{
      (c6 <> "/151") =>
        {:ok,
         %{"id" => 151, "first_published" => "2026-12-01T00:00:00Z", "content" => "Build APIs."}},
      (@base <> "/1") => {:ok, %{"id" => 1}},
      (@base <> "/2") => {:ok, %{"id" => 2}},
      (@base <> "/3") => {:ok, %{"id" => 3, "first_published" => "2026-11-01T00:00:00Z"}},
      (@base <> "/4") =>
        {:ok,
         %{
           "id" => 4,
           "first_published" => "2026-12-10T00:00:00Z",
           "content" => "Design, build and maintain secure REST APIs."
         }}
    }

    responses = Map.merge(lists, detail)

    get = fn url ->
      send(caller, {:request, url})
      Map.fetch!(responses, url)
    end

    {:ok, greenhouse} = Boards.select(:greenhouse, "ebanx,c6bank,inter,arcoeducacao,xpinc,vtex")
    {:ok, ashby} = Boards.select(:ashby, "nubank,alternativepayments")
    config = {:ok, %{greenhouse: greenhouse, ashby: ashby}, "test"}
    {:ok, pid} = GenServer.start_link(Live, {config, get, StubGuard, fn -> @now end})
    args = %{"role" => "backend", "window_days" => 14, "limit" => 20}

    assert {:ok,
            %{
              "coverage_partial" => true,
              "sources" => sources,
              "recent" => recent,
              "ambitious" => ambitious,
              "location_review" => location_review,
              "diagnostics" => %{"details_requested" => 5, "requests_attempted_this_call" => 13}
            }} =
             Live.search(args, pid)

    assert [%{"id" => "gh-c6bank-151", "backend_evidence" => "title"}] = recent
    assert [%{"id" => "gh-vtex-4", "backend_evidence" => "description"}] = ambitious
    assert [%{"id" => "gh-vtex-1"}, %{"id" => "gh-vtex-2"}] = location_review

    by_board = Map.new(sources, &{&1["board"], &1})
    assert %{"rows_examined" => 167, "scan_allowance" => 167} = by_board["c6bank"]
    assert %{"rows_examined" => 108} = by_board["xpinc"]
    assert %{"details_requested" => 0, "details_skipped_for_role" => 3} = by_board["ebanx"]

    assert %{
             "detail_priority_role" => "backend",
             "details_requested" => 4,
             "excluded_in_triage" => %{"role_unverified" => 1, "older_than_window" => 1}
           } =
             by_board["vtex"]

    for token <- ["inter", "nubank"] do
      assert %{"status" => "timeout", "next_refresh_at" => next} = by_board[token]
      assert {:ok, date, 0} = DateTime.from_iso8601(next)
      assert DateTime.compare(date, DateTime.add(@now, 3_600)) == :eq
    end

    assert %{"status" => "listed", "rows_received" => 0} = by_board["alternativepayments"]

    for url <- Map.keys(responses), do: assert_receive({:request, ^url})

    assert {:ok,
            %{
              "recent" => [],
              "sources" => later_sources,
              "diagnostics" => %{"requests_attempted_this_call" => 0}
            }} =
             Live.search(%{args | "role" => "product_engineer"}, pid)

    assert Enum.find(later_sources, &(&1["board"] == "vtex"))["detail_priority_role"] == "backend"
    refute_received {:request, _}
  end

  test "metadata allowances stay under the same aggregate cap and give large boards a fair share" do
    allowances = Batch.scan_allowances([30, 1000, 1000])
    assert allowances == [30, 120, 120]
    assert Batch.scan_allowances([0, 0, 1000]) == [0, 0, 180]
    assert Batch.scan_allowances([1000]) == [90]
  end

  test "caches reads; expired snapshots are not served while source is paused" do
    {:ok, clock} = Agent.start_link(fn -> @now end)
    me = self()

    get = fn @base ->
      send(me, :requested)
      {:error, {:rate_limited, "7200"}}
    end

    {:ok, pid} =
      GenServer.start_link(
        Live,
        {{:ok, %{greenhouse: @boards}, "test"}, get, StubGuard, fn -> Agent.get(clock, & &1) end}
      )

    assert {:ok, _, @now} = GenServer.call(pid, :snapshot)
    assert_receive :requested
    assert {:ok, _, @now} = GenServer.call(pid, :snapshot)
    assert GenServer.call(pid, {:job, "gh-vtex-404"}) == nil
    refute_received :requested

    Agent.update(clock, fn now -> DateTime.add(now, 3_601) end)

    assert {:ok, [%{postings: [], stopped: true, sources: [%{"status" => "paused"}]}], _} =
             GenServer.call(pid, :snapshot)

    refute_received :requested

    Agent.update(clock, fn now -> DateTime.add(now, 3_600) end)
    assert {:ok, _, _} = GenServer.call(pid, :snapshot)
    assert_receive :requested
  end

  test "allocates detail calls across boards and preserves board-scoped IDs" do
    other = "https://boards-api.greenhouse.io/v1/boards/quintoandar/jobs"
    jobs = for id <- 1..6, do: job(id, "Backend Engineer", "Brazil (Remote)")
    me = self()

    get = fn
      url when url in [@base, other] ->
        {:ok, %{"jobs" => jobs}}

      url ->
        send(me, {:detail, url})
        id = String.to_integer(List.last(String.split(url, "/")))
        {:ok, %{"id" => id}}
    end

    snapshot =
      Greenhouse.load(@boards ++ [{"quintoandar", "Grupo QuintoAndar"}], @now, get, &clean/2)

    details =
      for _ <- 1..5,
          do:
            (
              assert_receive {:detail, url}
              url
            )

    assert (other <> "/1") in Enum.take(details, 2)
    assert (@base <> "/1") in Enum.take(details, 2)
    refute_received {:detail, _}
    assert Enum.uniq_by(snapshot.postings, & &1.id) == snapshot.postings
    assert [%{"rows_received" => 6}, %{"rows_received" => 6}] = snapshot.sources
  end

  test "does not assume remote for a Brazil label but may confirm it from guarded detail" do
    get = fn
      @base ->
        {:ok, %{"jobs" => [job(1, "Software Engineer", "Brasil")]}}

      @base <> "/1" ->
        {:ok, %{"id" => 1, "content" => "We work from home and can live anywhere in Brazil."}}
    end

    assert %{postings: [%{modality: :remote, region: :eligible}]} =
             Greenhouse.load(@boards, @now, get, &clean/2)
  end
end
