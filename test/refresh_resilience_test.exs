defmodule VagasMcp.RefreshResilienceTest do
  use ExUnit.Case, async: true
  alias VagasMcp.{Boards, Live, SourcePause}

  @now ~U[2026-12-13 12:00:00Z]
  @ashby Boards.url(:ashby, "sardine")
  @empty Boards.url(:ashby, "careers.mural")
  @gh Boards.url(:greenhouse, "stone")
  @id "a0000000-0000-4000-8000-000000000001"

  setup context do
    if context[:pause_test] do
      dir =
        Path.join(
          System.tmp_dir!(),
          "vagas-pause-" <> Base.url_encode64(:crypto.strong_rand_bytes(12), padding: false)
        )

      File.mkdir!(dir)
      on_exit(fn -> File.rm_rf!(dir) end)
      %{tmp_dir: dir}
    else
      :ok
    end
  end

  defmodule Guard do
    def available?("fixture"), do: true
    def clean("fixture", _, text), do: {:ok, text}
  end

  defmodule SlowMetadataGuard do
    def available?("fixture"), do: true

    def clean("fixture", :text, text) do
      Process.sleep(18)
      {:ok, text}
    end

    def clean("fixture", :html, text), do: {:ok, text}
  end

  def ashby_response do
    {:ok,
     %{
       "apiVersion" => "1",
       "jobs" => [
         %{
           "isListed" => true,
           "title" => "Software Engineer",
           "location" => "Brasil",
           "workplaceType" => "Remote",
           "publishedAt" => "2026-12-12T12:00:00Z",
           "jobUrl" => "https://jobs.ashbyhq.com/sardine/#{@id}",
           "descriptionPlain" => "Build APIs for our product."
         }
       ]
     }}
  end

  defp start_live(boards, get, opts \\ [], now \\ @now) do
    {:ok, pid} =
      GenServer.start_link(
        Live,
        {{:ok, boards, "fixture"}, get, Keyword.get(opts, :guard, Guard), fn -> now end, opts}
      )

    pid
  end

  test "Brazil pilot shape shares slow guarded scans with Stone and preserves two useful details" do
    greenhouse = [
      {"ebanx", "EBANX"},
      {"inter", "Inter"},
      {"arcoeducacao", "Arco"},
      {"xpinc", "XP"},
      {"stone", "Stone"}
    ]

    ashby = [{"nubank", "Nubank"}, {"alternativepayments", "Alternative Payments"}]

    listings =
      greenhouse
      |> Enum.zip([45, 77, 4, 108, 189])
      |> Map.new(fn {{board, _}, count} ->
        rows =
          for id <- 1..count do
            title =
              if board == "stone" and id <= 2, do: "Backend Engineer C# Pleno", else: "Accountant"

            greenhouse_row(id, title)
          end

        {Boards.url(:greenhouse, board), {:ok, %{"jobs" => rows}}}
      end)
      |> Map.put(Boards.url(:ashby, "nubank"), {:error, :timeout})
      |> Map.put(
        Boards.url(:ashby, "alternativepayments"),
        {:ok, %{"apiVersion" => "1", "jobs" => []}}
      )

    get = fn url ->
      case url do
        @gh <> "/1" ->
          Process.sleep(60)
          greenhouse_detail(1)

        @gh <> "/2" ->
          Process.sleep(60)
          greenhouse_detail(2)

        _ ->
          Map.fetch!(listings, url)
      end
    end

    pid =
      start_live(%{greenhouse: greenhouse, ashby: ashby}, get,
        guard: SlowMetadataGuard,
        budget: 550,
        get_reserve: 100,
        guard_reserve: 25
      )

    assert {:ok, result} = Live.search(%{"role" => "backend"}, pid)
    assert [%{"id" => "gh-stone-1"}, %{"id" => "gh-stone-2"}] = result["recent"]
    assert result["coverage_partial"] and not result["truncated"]
    assert result["diagnostics"]["requests_attempted_this_call"] == 9
    sources = Map.new(result["sources"], &{&1["board"], &1})

    assert %{
             "rows_received" => 189,
             "rows_examined" => read,
             "scan_stop_reason" => "detail_time_reserved",
             "requests_this_call" => %{"detail" => %{"attempted" => 2, "finished" => 2}}
           } = sources["stone"]

    assert read in 2..20
    assert Enum.all?(greenhouse, fn {board, _} -> sources[board]["rows_examined"] > 0 end)
    assert %{"status" => "timeout"} = sources["nubank"]

    assert {:ok, warm} = Live.search(%{"founding_only" => true}, pid)
    assert warm["diagnostics"]["requests_attempted_this_call"] == 0
  end

  test "a slow listing leaves a detail slot rather than starting another listing" do
    me = self()

    get = fn url ->
      send(me, {:get, url})

      case url do
        @gh ->
          Process.sleep(100)
          {:ok, %{"jobs" => [greenhouse_row(1, "Backend Engineer")]}}

        @gh <> "/1" ->
          greenhouse_detail(1)
      end
    end

    pid =
      start_live(%{greenhouse: [{"stone", "Stone"}, {"inter", "Inter"}]}, get,
        budget: 500,
        get_reserve: 200,
        guard_reserve: 30
      )

    assert {:ok,
            %{
              "recent" => [%{"id" => "gh-stone-1"}],
              "sources" => [_, skipped],
              "coverage_partial" => true
            }} = Live.search(%{}, pid)

    assert %{
             "board" => "inter",
             "status" => "detail_time_reserved",
             "requests_this_call" => %{"listing" => %{"attempted" => 0}}
           } = skipped

    assert_receive {:get, @gh}
    assert_receive {:get, detail} when detail == @gh <> "/1"
    refute_received {:get, _}
  end

  defp greenhouse_row(id, title) do
    %{"id" => id, "title" => title, "location" => %{"name" => "Remote Brasil"}}
  end

  defp greenhouse_detail(id) do
    {:ok, %{"id" => id, "first_published" => "2026-12-12T12:00:00Z", "content" => "Build APIs."}}
  end

  test "deadline returns a guarded posting, a real empty board and the interrupted board separately" do
    boards = %{
      ashby: [{"sardine", "Sardine"}, {"careers.mural", "Mural"}, {"ascertain", "Ascertain"}]
    }

    missing = Boards.url(:ashby, "ascertain")
    me = self()

    get = fn url ->
      send(me, {:get, url})

      case url do
        @ashby -> ashby_response()
        @empty -> {:ok, %{"apiVersion" => "1", "jobs" => []}}
        ^missing -> Process.sleep(:infinity)
      end
    end

    pid = start_live(boards, get, budget: 200, grace: 20, get_reserve: 1, guard_reserve: 1)

    assert {:ok, result} = Live.search(%{"limit" => 1}, pid)
    assert result["coverage_partial"]
    refute result["truncated"]
    assert [%{"id" => "ashby-sardine-" <> @id}] = result["recent"]

    assert [
             %{"status" => "listed", "rows_received" => 1},
             %{"status" => "listed", "rows_received" => 0},
             %{
               "status" => "refresh_timeout",
               "requests_this_call" => %{
                 "listing" => %{"attempted" => 1, "finished" => 0}
               }
             }
           ] = result["sources"]

    assert result["diagnostics"]["requests_attempted_this_call"] == 3
    assert_receive {:get, @ashby}
    assert_receive {:get, @empty}
    assert_receive {:get, ^missing}

    assert {:ok, warm} = Live.search(%{}, pid)
    assert warm["coverage_partial"]
    assert warm["diagnostics"]["requests_attempted_this_call"] == 0
    refute_received {:get, _}
  end

  test "a cooperative deadline cuts off later requests and limit truncation is independent" do
    boards = %{ashby: [{"sardine", "Sardine"}, {"careers.mural", "Mural"}]}
    me = self()

    slow = fn url ->
      send(me, {:get, url})
      Process.sleep(100)
      {:ok, %{"apiVersion" => "1", "jobs" => []}}
    end

    pid = start_live(boards, slow, budget: 250, grace: 100, get_reserve: 200)

    assert {:ok,
            %{"coverage_partial" => true, "truncated" => false, "sources" => [first, second]}} =
             Live.search(%{}, pid)

    assert %{"status" => "listed", "rows_received" => 0} = first

    assert %{
             "status" => "refresh_budget",
             "requests_this_call" => %{"listing" => %{"attempted" => 0}}
           } = second

    assert_receive {:get, @ashby}
    refute_received {:get, _}

    {:ok, %{"jobs" => [one]}} = ashby_response()
    two = %{one | "jobUrl" => String.replace_suffix(one["jobUrl"], "1", "2")}

    full =
      start_live(%{ashby: [{"sardine", "Sardine"}]}, fn @ashby ->
        {:ok, %{"apiVersion" => "1", "jobs" => [one, two]}}
      end)

    assert {:ok, %{"coverage_partial" => false, "truncated" => true}} =
             Live.search(%{"limit" => 1}, full)
  end

  @tag :pause_test
  test "hard interruption keeps validated Greenhouse details but holds any request left open", %{
    tmp_dir: dir
  } do
    listing =
      for id <- 1..3 do
        %{"id" => id, "title" => "Backend Engineer", "location" => %{"name" => "Remote Brazil"}}
      end

    get = fn
      @gh ->
        {:ok, %{"jobs" => listing}}

      @gh <> "/1" ->
        {:ok,
         %{
           "id" => 1,
           "first_published" => "2026-12-12T12:00:00Z",
           "content" => "Build product APIs."
         }}

      @gh <> "/2" ->
        Process.sleep(:infinity)

      @gh <> "/3" ->
        flunk("detail after failing request")
    end

    pid =
      start_live(%{greenhouse: [{"stone", "Stone"}]}, get,
        pause_dir: dir,
        budget: 400,
        grace: 20,
        get_reserve: 1,
        guard_reserve: 1
      )

    assert {:ok,
            %{
              "recent" => [%{"id" => "gh-stone-1"}],
              "location_review" => [],
              "coverage_partial" => true,
              "source_paused" => true,
              "sources" => [source]
            }} = Live.search(%{}, pid)

    assert %{
             "status" => "listed",
             "details_partial" => true,
             "refresh_incomplete" => "refresh_timeout",
             "pause_status" => "interrupted_request",
             "next_refresh_at" => nil,
             "requests_this_call" => %{
               "detail" => %{"attempted" => 2, "finished" => 1}
             }
           } = source

    assert :ok = await_lock(dir, 50)
  end

  @tag :pause_test
  test "429 from a detail survives restart, and its pause is isolated by provider", %{
    tmp_dir: dir
  } do
    boards = %{greenhouse: [{"stone", "Stone"}], ashby: [{"sardine", "Sardine"}]}
    me = self()

    get = fn url ->
      send(me, {:get, url})

      case url do
        @gh ->
          {:ok,
           %{
             "jobs" => [
               %{
                 "id" => 1,
                 "title" => "Backend Engineer",
                 "location" => %{"name" => "Remote Brazil"}
               }
             ]
           }}

        @gh <> "/1" ->
          {:error, {:rate_limited, "7200"}}

        @ashby ->
          ashby_response()
      end
    end

    assert {:ok, result} = Live.search(%{}, start_live(boards, get, pause_dir: dir))
    assert result["source_paused"] and result["coverage_partial"]
    assert result["diagnostics"]["requests_attempted_this_call"] == 3
    assert [source, _] = result["sources"]
    assert source["status"] == "listed"
    assert source["detail_outcomes"] == %{"rate_limited" => 1}
    assert source["requests_this_call"]["detail"]["outcomes"] == %{"rate_limited" => 1}
    assert_receive {:get, @gh}
    assert_receive {:get, @ashby}
    assert_receive {:get, details} when details == @gh <> "/1"

    earlier = start_live(boards, get, [pause_dir: dir], DateTime.add(@now, 3_601))

    assert {:ok,
            %{
              "sources" => [%{"status" => "paused", "next_refresh_at" => next}, _],
              "diagnostics" => %{"requests_attempted_this_call" => 1}
            }} = Live.search(%{}, earlier)

    assert DateTime.compare(elem(DateTime.from_iso8601(next), 1), DateTime.add(@now, 7200)) == :eq
    assert_receive {:get, @ashby}
    refute_received {:get, _}

    after_pause =
      start_live(
        %{greenhouse: boards.greenhouse},
        fn @gh ->
          send(me, {:get, @gh})
          {:ok, %{"jobs" => []}}
        end,
        [pause_dir: dir],
        DateTime.add(@now, 7201)
      )

    assert {:ok, %{"sources" => [%{"status" => "listed", "rows_received" => 0}]}} =
             Live.search(%{}, after_pause)

    assert_receive {:get, @gh}
  end

  @tag :pause_test
  test "an in-flight reservation blocks another process and stays closed after cancellation", %{
    tmp_dir: dir
  } do
    me = self()

    {runner, monitor} =
      spawn_monitor(fn ->
        SourcePause.with_provider(dir, :greenhouse, @now, fn lease ->
          :ok = SourcePause.before_get(lease)
          send(me, :open)
          Process.sleep(:infinity)
        end)
      end)

    assert_receive :open

    assert {:paused, "refresh_in_progress", nil} =
             SourcePause.with_provider(dir, :greenhouse, @now, fn _ -> flunk("second owner") end)

    Process.exit(runner, :kill)
    assert_receive {:DOWN, ^monitor, :process, ^runner, :killed}

    assert File.read!(Path.join(dir, "greenhouse.json")) == ~s({"state":"in_flight"})
    :ok = await_lock(dir, 50)

    pid =
      start_live(%{greenhouse: [{"stone", "Stone"}]}, fn _ -> flunk("unsafe retry") end,
        pause_dir: dir
      )

    assert {:ok,
            %{
              "sources" => [%{"status" => "interrupted_request", "next_refresh_at" => nil}],
              "diagnostics" => %{"requests_attempted_this_call" => 0}
            }} = Live.search(%{}, pid)
  end

  @tag :pause_test
  test "access denied persists and corrupt state fails closed", %{tmp_dir: dir} do
    boards = %{greenhouse: [{"stone", "Stone"}], ashby: [{"sardine", "Sardine"}]}
    File.write!(Path.join(dir, "ashby.json"), "{truncated")

    first = start_live(boards, fn @gh -> {:error, 403} end, pause_dir: dir)

    assert {:ok,
            %{
              "sources" => [
                %{"status" => "access_denied", "http_status" => 403},
                %{"status" => "pause_state_unavailable"}
              ]
            }} = Live.search(%{}, first)

    second = start_live(boards, fn _ -> flunk("unsafe retry") end, pause_dir: dir)

    assert {:ok,
            %{
              "sources" => [%{"status" => "access_denied"}, _],
              "diagnostics" => %{"requests_attempted_this_call" => 0}
            }} = Live.search(%{}, second)
  end

  defp await_lock(dir, attempts) when attempts > 0 do
    case SourcePause.with_provider(dir, :greenhouse, @now, fn _ ->
           flunk("uncertain request was allowed")
         end) do
      {:paused, "interrupted_request", nil} ->
        :ok

      {:paused, "refresh_in_progress", nil} ->
        Process.sleep(10)
        await_lock(dir, attempts - 1)
    end
  end
end
