defmodule VagasMcp.GupyTest do
  use ExUnit.Case, async: true
  alias VagasMcp.Live
  alias VagasMcp.Sources.{Gupy, GupyHTTP}

  @now ~U[2026-12-14 12:00:00Z]
  @protocol "2025-11-25"

  defmodule Guard do
    def available?("fixture"), do: true
    def available?(_), do: false
    def clean(_, _, "example nested description flagged"), do: {:error, :guard_rejected}
    def clean(_, _, "Backend Engineer\nblocked metadata" <> _), do: {:error, :guard_rejected}
    def clean(_, _, text), do: {:ok, text}
  end

  defp row(id, overrides \\ %{}) do
    Map.merge(
      %{
        "id" => id,
        "name" => "Software Engineer",
        "careerPageName" => "Empresa fictícia",
        "jobUrl" => "https://empresa-ficticia.gupy.io/jobs/#{id}?tracking=fixture",
        "country" => "BR",
        "workplaceType" => "Remote",
        "description" => "Build APIs for our product.",
        "applicationDeadline" => "2026-12-21",
        "updatedAt" => DateTime.to_iso8601(@now)
      },
      overrides
    )
  end

  defp tool_result(rows, total) do
    %{
      "content" => [
        %{
          "type" => "text",
          "text" =>
            JSON.encode!(%{
              "data" => %{
                "data" => rows,
                "pagination" => %{"offset" => 0, "limit" => 3, "total" => total}
              }
            })
        }
      ]
    }
  end

  defp client(reply) do
    me = self()

    fn step, message ->
      send(me, {:posted, step, message})

      case step do
        :initialize ->
          {:ok, %{"protocolVersion" => @protocol, "capabilities" => %{"tools" => %{}}}}

        :initialized ->
          {:ok, :accepted}

        :listing ->
          reply
      end
    end
  end

  defp start_live(post, opts \\ []) do
    guard_path = Keyword.get(opts, :guard_path, "fixture")
    config = {:ok, %{gupy: [Gupy.board()]}, guard_path}
    get = fn _ -> raise "a Gupy search cannot use board GETs" end

    {:ok, pid} =
      GenServer.start_link(Live, {config, get, Guard, fn -> @now end, [gupy_post: post] ++ opts})

    pid
  end

  test "a bounded Gupy search emits only guarded metadata and never treats deadlines or edits as publication" do
    rows = [
      row(11),
      row(12, %{"country" => "LATAM", "description" => "Build APIs. Fully remote."}),
      row(13, %{"description" => "example nested description flagged"})
    ]

    pid = start_live(client({:ok, tool_result(rows, 7)}))
    assert {:error, :not_in_cache} = Live.job("gupy-11", pid)
    refute_received {:posted, _, _}
    assert {:ok, response} = Live.search(%{"role" => "backend"}, pid)

    assert %{
             "recent" => [],
             "undated" => [eligible],
             "location_review" => [review],
             "history_checked" => false,
             "coverage_partial" => true,
             "truncated" => false,
             "blocked_by_guard" => 1,
             "diagnostics" => %{"requests_attempted_this_call" => 3},
             "sources" => [
               %{"board" => "candidates", "rows_received" => 3, "more_results_reported" => true}
             ]
           } = response

    assert %{
             "id" => "gupy-11",
             "backend_evidence" => "description",
             "brazil_eligibility" => "eligible",
             "publication" => %{"date" => nil, "basis" => nil},
             "availability" => %{"status" => "unconfirmed"},
             "url" => "https://empresa-ficticia.gupy.io/jobs/11"
           } = eligible

    assert %{"id" => "gupy-12", "location_issue" => "remote_region_unverified"} = review
    assert_receive {:posted, :initialize, %{"method" => "initialize", "id" => 1}}
    assert_receive {:posted, :initialized, %{"method" => "notifications/initialized"}}

    assert_receive {:posted, :listing,
                    %{
                      "method" => "tools/call",
                      "params" => %{
                        "name" => "search_jobs",
                        "arguments" => %{"limit" => 3, "term" => "desenvolvedor backend C#"}
                      }
                    }}

    assert {:ok,
            %{"description" => nil, "requirements" => %{"required" => [], "preferred" => []}}} =
             Live.job("gupy-11", pid)

    assert {:error, :not_in_cache} = Live.job("gupy-13", pid)

    assert {:ok, %{"diagnostics" => %{"requests_attempted_this_call" => 0}}} =
             Live.search(%{"role" => "full_stack", "founding_only" => true}, pid)

    assert {:ok, [%{postings: snapshots}], @now} = GenServer.call(pid, :snapshot)
    assert Enum.all?(snapshots, &is_nil(&1.description))
    refute_received {:posted, _, _}
    refute JSON.encode!(response) =~ "Build APIs"
  end

  test "rejects misleading URLs and metadata, preserves uncertainty and detects modality conflict" do
    rows = [
      row(21, %{
        "url" => "https://unused.invalid",
        "jobUrl" => "https://empresa-ficticia.gupy.io.invalid/jobs/21"
      }),
      row(22, %{"name" => "Backend Engineer", "careerPageName" => "blocked metadata"}),
      row(23, %{
        "workplaceType" => "Presencial",
        "city" => "Curitiba",
        "description" => "This role is fully remote."
      })
    ]

    pid = start_live(client({:ok, tool_result(rows, 3)}))

    assert {:ok,
            %{
              "blocked_by_guard" => 1,
              "diagnostics" => %{"invalid_fields" => 1},
              "sources" => [%{"invalid_fields_by_reason" => %{"job_url_origin_not_allowed" => 1}}],
              "undated" => [],
              "location_review" => [%{"location_issue" => "header_body_conflict"}]
            }} =
             Live.search(%{}, pid)
  end

  test "separates independent structural failures without counting a row twice or emitting values" do
    rows = [
      row(41, %{
        "name" => nil,
        "jobUrl" => "https://empresa-ficticia.gupy.io/caminho-ficticio/41?segredo=exemplo",
        "city" => %{"invalid" => "nao-registre"}
      }),
      row(42, %{
        "id" => "42",
        "careerPageName" => nil,
        "jobUrl" => "https://site-ficticio.invalid/jobs/42",
        "description" => nil
      }),
      row(43, %{
        "jobUrl" => "https://empresa-ficticia.gupy.io/jobs/44",
        "workplaceType" => true
      })
    ]

    reject_guard_calls = fn _, _ -> flunk("invalid structures must not reach the guard") end

    snapshot =
      Gupy.load([Gupy.board()], @now, client({:ok, tool_result(rows, 3)}), reject_guard_calls, [])

    assert %{
             invalid: 3,
             blocked: 0,
             postings: [],
             sources: [
               %{
                 "status" => "listed",
                 "all_rows_invalid" => true,
                 "rows_examined" => 3,
                 "excluded_in_adapter" => %{"invalid_fields" => 3},
                 "invalid_fields_by_reason" => %{
                   "missing_title" => 1,
                   "invalid_city" => 1,
                   "job_url_path_not_allowed" => 1,
                   "invalid_id" => 1,
                   "missing_company" => 1,
                   "job_url_origin_not_allowed" => 1,
                   "missing_description" => 1,
                   "job_url_id_mismatch" => 1,
                   "invalid_workplace_type" => 1
                 }
               }
             ]
           } = snapshot

    text = JSON.encode!(snapshot.sources)
    refute text =~ "caminho-ficticio"
    refute text =~ "site-ficticio.invalid"
    refute text =~ "nao-registre"
  end

  test "reports missing URLs, oversize descriptions and invalid row types without exposing payload" do
    rows = [
      row(51, %{"jobUrl" => nil, "description" => []}),
      row(52, %{
        "jobUrl" => ["valor-inválido"],
        "description" => String.duplicate("a", VagasMcp.PostingGuard.max_input_bytes() + 1)
      }),
      "not a row"
    ]

    pid = start_live(client({:ok, tool_result(rows, 3)}))

    assert {:ok,
            %{
              "diagnostics" => %{"invalid_fields" => 3, "requests_attempted_this_call" => 3},
              "sources" => [
                %{
                  "all_rows_invalid" => true,
                  "invalid_fields_by_reason" => %{
                    "missing_job_url" => 1,
                    "invalid_description" => 1,
                    "invalid_job_url" => 1,
                    "description_size_limit" => 1,
                    "invalid_row_type" => 1
                  }
                }
              ]
            }} = Live.search(%{}, pid)
  end

  test "empty, malformed, tool failure, oversize and HTTP timeout are not interchangeable" do
    for {reply, label, partial} <- [
          {{:ok, tool_result([], 0)}, "listed", false},
          {{:ok, tool_result(Enum.map(1..4, &row/1), 4)}, "invalid_response", true},
          {{:ok, %{"structuredContent" => %{"data" => []}}}, "invalid_response", true},
          {{:ok, %{"isError" => true, "content" => []}}, "tool_error", true},
          {{:error, :timeout}, "timeout", true}
        ] do
      pid = start_live(client(reply))

      assert {:ok,
              %{"coverage_partial" => ^partial, "sources" => [%{"status" => ^label} = source]}} =
               Live.search(%{}, pid)

      if label == "listed" do
        assert source["rows_received"] == 0
        assert source["all_rows_invalid"] == false
        assert source["invalid_fields_by_reason"] == %{}
      end
    end
  end

  test "no guard means no negotiation, and an unexpected protocol stops before searching" do
    pid = start_live(client({:ok, tool_result([], 0)}), guard_path: nil)
    assert {:error, :guard_unavailable} = Live.search(%{}, pid)
    refute_received {:posted, _, _}

    pid = start_live(fn :initialize, _ -> {:ok, %{"protocolVersion" => "unknown"}} end)

    assert {:ok,
            %{
              "sources" => [%{"status" => "invalid_response"}],
              "diagnostics" => %{"requests_attempted_this_call" => 1}
            }} = Live.search(%{}, pid)
  end

  test "a guarded early-hire claim stays searchable on warm cache without retaining the body" do
    message = "Build APIs. You will be our second engineer."
    pid = start_live(client({:ok, tool_result([row(31, %{"description" => message})], 1)}))

    assert {:ok, %{"ambitious" => [%{"founding_signal" => "ad_says_second"}]}} =
             Live.search(%{}, pid)

    assert {:ok,
            %{
              "ambitious" => [%{"id" => "gupy-31"}],
              "diagnostics" => %{"requests_attempted_this_call" => 0}
            }} =
             Live.search(%{"founding_only" => true, "role" => "backend"}, pid)

    assert {:ok, %{"description" => nil}} = Live.job("gupy-31", pid)
  end

  test "429 stops the negotiation and persists across processes" do
    dir =
      Path.join(System.tmp_dir!(), "gupy-pause-" <> Base.encode16(:crypto.strong_rand_bytes(12)))

    on_exit(fn -> File.rm_rf!(dir) end)

    pid = start_live(fn :initialize, _ -> {:error, {:rate_limited, "7200"}} end, pause_dir: dir)

    assert {:ok,
            %{
              "source_paused" => true,
              "sources" => [%{"status" => "rate_limited", "http_status" => 429}],
              "diagnostics" => %{"requests_attempted_this_call" => 1}
            }} = Live.search(%{}, pid)

    GenServer.stop(pid)

    next = start_live(client({:ok, tool_result([], 0)}), pause_dir: dir)

    assert {:ok,
            %{
              "sources" => [%{"status" => "paused", "next_refresh_at" => resume}],
              "diagnostics" => %{"requests_attempted_this_call" => 0}
            }} = Live.search(%{}, next)

    assert {:ok, date, 0} = DateTime.from_iso8601(resume)
    assert DateTime.compare(date, DateTime.add(@now, 7_200)) == :eq
    refute_received {:posted, _, _}
  end

  test "pinned HTTP decoder supports JSON and complete SSE, without reporting error contents" do
    rpc = JSON.encode!(%{"jsonrpc" => "2.0", "id" => 2, "result" => tool_result([], 0)})
    assert {:ok, %{"content" => [_]}} = GupyHTTP.classify(output(rpc, 200), :listing)

    events = ": ping\r\n\r\nevent: message\r\ndata: " <> rpc <> "\r\n\r\n"

    assert {:ok, %{"content" => [_]}} =
             GupyHTTP.classify(output(events, 200, "text/event-stream"), :listing)

    assert {:error, :invalid_response} =
             GupyHTTP.classify(output(String.trim(events), 200, "text/event-stream"), :listing)

    assert {:ok, :accepted} = GupyHTTP.classify(output("", 202, ""), :initialized)

    assert {:error, :unsupported_session} =
             GupyHTTP.classify(output(rpc, 200, "application/json", "private-session"), :listing)

    assert {:error, 302} = GupyHTTP.classify(output("", 302, ""), :listing)

    assert {:error, {:rate_limited, "7200"}} =
             GupyHTTP.classify(output("", 429, "", "", "7200", 22), :listing)

    assert {:error, :size_limit} =
             GupyHTTP.classify(
               output(String.duplicate("a", GupyHTTP.body_limit() + 1), 200),
               :listing
             )

    err = JSON.encode!(%{"jsonrpc" => "2.0", "id" => 2, "error" => %{"message" => "not public"}})
    assert {:error, :rpc_error} = GupyHTTP.classify(output(err, 200), :listing)
  end

  defp output(body, http, type \\ "application/json", session \\ "", retry_after \\ "", curl \\ 0) do
    {:ok, curl, body <> "\n--vagas-gupy-response--\n#{http}\n#{retry_after}\n#{type}\n#{session}"}
  end
end
