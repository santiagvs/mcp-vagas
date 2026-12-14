defmodule VagasMcp.Live do
  @moduledoc false
  use GenServer

  alias VagasMcp.{
    Boards,
    GuardWorkers,
    HTTPS,
    NativePostingGuard,
    Posting,
    PostingGuard,
    RefreshRun,
    SourcePause,
    Triage
  }

  alias VagasMcp.Sources.{Ashby, Batch, Greenhouse, Gupy, GupyHTTP}

  @providers [greenhouse: Greenhouse, ashby: Ashby, gupy: Gupy]
  @ttl 3_600
  @refresh_budget 23_000
  @refresh_grace 1_000
  @call_timeout 27_000

  def enabled?, do: System.get_env("VAGAS_SOURCE") in ["greenhouse", "boards", "gupy"]

  def start_link do
    {source_config, guard} =
      case config() do
        {:ok, boards, guard, argument} -> {{:ok, boards, argument}, guard}
        {:error, _} = error -> {error, PostingGuard}
      end

    with :ok <- start_guard(guard) do
      GenServer.start_link(
        __MODULE__,
        {source_config, &HTTPS.get/1, guard, &DateTime.utc_now/0,
         pause_dir: SourcePause.directory(), log_requests: true},
        name: __MODULE__
      )
    end
  end

  defp start_guard(NativePostingGuard) do
    case GuardWorkers.start_link() do
      {:ok, _} -> :ok
      error -> error
    end
  end

  defp start_guard(_), do: :ok

  def search(arguments, server \\ __MODULE__) do
    options = Triage.tool_options(arguments)
    intent = Keyword.take(options, [:role, :founding_only])

    with {:ok, snapshots, now} <-
           GenServer.call(server, {:snapshot, intent, deadline()}, @call_timeout) do
      result =
        snapshots
        |> Enum.flat_map(& &1.postings)
        |> Triage.search(now, fn _ -> :ok end, options)

      sources = Enum.flat_map(snapshots, & &1.sources) |> annotate_sources(result)

      response =
        result
        |> Triage.public(Map.get(arguments, "limit", 10))
        |> Map.merge(%{
          "mode" => "live",
          "reference_time" => DateTime.to_iso8601(now),
          "sources" => sources,
          "coverage_partial" => Enum.any?(sources, &partial?/1),
          "history_checked" => false,
          "scan_limited" => Enum.any?(snapshots, & &1.scan_limited),
          "details_limited" => Enum.any?(snapshots, & &1.details_limited),
          "source_paused" => Enum.any?(snapshots, & &1.stopped),
          "blocked_by_guard" => sum(snapshots, :blocked),
          "diagnostics" => %{
            "details_requested" => sum(snapshots, :details_requested),
            "requests_attempted_this_call" => attempts(sources),
            "invalid_fields" => sum(snapshots, :invalid),
            "excluded_in_adapters" => sum(snapshots, :out_of_scope),
            "excluded_in_triage" => result.excluded,
            "duplicates_removed" => result.duplicates_removed
          }
        })

      {:ok, response}
    end
  end

  defp annotate_sources(sources, result) do
    Enum.map(sources, fn %{"id" => provider, "board" => board} = source ->
      source
      |> Map.put(
        "excluded_in_triage",
        Map.get(result.excluded_by_board, {provider, board}, %{})
      )
      |> Map.put("details_partial", details_partial?(source))
    end)
  end

  defp partial?(source) do
    source["status"] != "listed" or source["scan_limited"] == true or
      source["refresh_incomplete"] != nil or
      details_partial?(source)
  end

  defp details_partial?(source) do
    Map.get(source, "details_not_requested", 0) > 0 or
      Map.get(source, "candidates_not_enriched", 0) > 0 or
      Enum.any?(
        Map.keys(Map.get(source, "detail_outcomes", %{})),
        &(&1 not in ["checked", "gone", "blocked_by_guard"])
      )
  end

  def job(id, server \\ __MODULE__) do
    with %Posting{} = posting <- GenServer.call(server, {:job, id}, @call_timeout) do
      detail =
        posting
        |> Posting.detail(include_description: false)
        |> Map.put("mode", "live")
        |> Map.put("description_note", "Consulte o anúncio completo no link da fonte.")

      {:ok, detail}
    else
      _ -> {:error, :not_in_cache}
    end
  end

  def sources do
    case config() do
      {:ok, boards, guard, argument} ->
        available = guard.available?(argument)
        gupy? = Map.has_key?(boards, :gupy)

        %{
          "mode" => "live",
          "network_sources_enabled" => available,
          "guard" => guard_status(guard, available),
          "sources" =>
            for {provider, _adapter} <- @providers,
                {board, company} <- Map.get(boards, provider, []) do
              %{
                "id" => Atom.to_string(provider),
                "company" => company,
                "board" => board,
                "host" => if(provider == :gupy, do: GupyHTTP.host(), else: Boards.host(provider))
              }
            end,
          "coverage" =>
            if(gupy?,
              do: "Gupy piloto isolado: até três resultados por busca; cache de uma hora.",
              else: "Boards selecionados; cache de uma hora por fonte."
            ),
          "rows_examined_per_board_base" => if(gupy?, do: Gupy.limit(), else: Batch.scan_limit()),
          "rows_examined_per_board_limit" =>
            if(gupy?,
              do: %{"gupy" => Gupy.limit()},
              else: %{"greenhouse" => Batch.scan_limit() * 2, "ashby" => Batch.scan_limit()}
            ),
          "candidates_per_board_limit" =>
            if(gupy?, do: Gupy.limit(), else: Batch.candidate_limit()),
          "history_checked" => false
        }

      {:error, _} ->
        %{
          "mode" => "live",
          "network_sources_enabled" => false,
          "sources" => [],
          "error" => "invalid_config"
        }
    end
  end

  defp guard_status(_, false), do: "unavailable"
  defp guard_status(PostingGuard, true), do: "canonical"
  defp guard_status(NativePostingGuard, true), do: "native"

  @impl true
  def init({config, get, guard, clock}), do: init({config, get, guard, clock, []})

  def init({config, get, guard, clock, opts}) do
    {:ok,
     %{
       config: config,
       get: get,
       gupy_post: Keyword.get(opts, :gupy_post, &GupyHTTP.post/2),
       guard: guard,
       clock: clock,
       providers: %{},
       pause_dir: opts[:pause_dir],
       log_requests: Keyword.get(opts, :log_requests, false),
       budget: Keyword.get(opts, :budget, @refresh_budget),
       grace: Keyword.get(opts, :grace, @refresh_grace),
       get_reserve: Keyword.get(opts, :get_reserve, 4_750),
       guard_reserve: Keyword.get(opts, :guard_reserve, 500)
     }}
  end

  @impl true
  def handle_call(:snapshot, from, state),
    do: handle_call({:snapshot, [], deadline()}, from, state)

  def handle_call({:snapshot, intent, deadline}, {caller, _}, state) do
    now = state.clock.()

    case state.config do
      {:ok, boards, path} ->
        if state.guard.available?(path) do
          {snapshots, providers} = refresh(state, now, boards, path, intent, deadline, caller)
          {:reply, {:ok, snapshots, now}, %{state | providers: providers}}
        else
          providers =
            Map.new(state.providers, fn {key, value} -> {key, %{value | snapshot: nil}} end)

          {:reply, {:error, :guard_unavailable}, %{state | providers: providers}}
        end

      {:error, reason} ->
        {:reply, {:error, reason}, state}
    end
  end

  def handle_call({:job, id}, _from, state) do
    now = state.clock.()

    job =
      with {:ok, _, path} <- state.config,
           true <- state.guard.available?(path),
           %Posting{} = posting <- find_job(state.providers, id, now),
           result <-
             Triage.search([posting], now, fn _ -> :ok end, window_days: Triage.max_window()),
           [{visible, _keys}] <- Triage.visible(result) do
        visible
      else
        _ -> nil
      end

    {:reply, job, state}
  end

  @impl true
  def handle_info({:expire, provider, expires}, state) do
    providers =
      case state.providers do
        %{^provider => %{expires: ^expires} = entry} ->
          Map.put(state.providers, provider, %{entry | snapshot: nil})

        _ ->
          state.providers
      end

    {:noreply, %{state | providers: providers}}
  end

  defp refresh(state, now, boards, path, intent, deadline, caller) do
    configured =
      for {provider, adapter} <- @providers,
          Map.has_key?(boards, provider),
          do: {provider, adapter}

    due = Enum.filter(configured, fn {provider, _} -> due?(state.providers[provider], now) end)
    run = RefreshRun.start()

    try do
      deadline = min(deadline, System.monotonic_time(:millisecond) + state.budget)
      providers = refresh_due(due, state, now, boards, path, intent, deadline, caller, run)
      {snapshots(configured, providers, boards, now, run), providers}
    after
      RefreshRun.stop(run)
    end
  end

  defp snapshots(configured, providers, boards, now, run) do
    Enum.map(configured, fn {provider, _} ->
      entry = Map.fetch!(providers, provider)

      snapshot =
        cond do
          fresh?(entry, now) -> entry.snapshot
          entry.next == :disabled -> unavailable(provider, boards[provider], entry.pause_reason)
          true -> unavailable(provider, boards[provider], "paused")
        end

      next = next_refresh_at(entry.next)

      sources =
        Enum.map(snapshot.sources, fn source ->
          Map.merge(source, %{
            "next_refresh_at" => next,
            "cache_intent" => entry.intent,
            "refresh_incomplete" => Map.get(snapshot, :incomplete),
            "pause_status" => Map.get(snapshot, :pause_status),
            "requests_this_call" => RefreshRun.counts(run, provider, source["board"])
          })
        end)

      %{snapshot | sources: sources}
    end)
  end

  defp next_refresh_at(:disabled), do: nil

  defp next_refresh_at(next) do
    case DateTime.from_unix(next, :microsecond) do
      {:ok, date} -> DateTime.to_iso8601(date)
      {:error, _} -> nil
    end
  end

  defp refresh_due([], state, _, _, _, _, _, _, _), do: state.providers

  defp refresh_due(due, state, now, boards, path, intent, deadline, caller, run) do
    {:ok, supervisor} = Task.Supervisor.start_link()

    try do
      supervisor
      |> Task.Supervisor.async_stream_nolink(
        due,
        fn {provider, adapter} ->
          batch = Map.fetch!(boards, provider)

          result =
            try do
              SourcePause.with_provider(state.pause_dir, provider, now, fn lease ->
                request = source_request(provider, state, run, lease, deadline, caller)

                clean = fn mode, text ->
                  if allowed_work?(deadline, state.guard_reserve, caller),
                    do: state.guard.clean(path, mode, text),
                    else: {:error, :refresh_budget}
                end

                checkpoint = &RefreshRun.checkpoint(run, provider, &1)

                intent =
                  intent
                  |> Keyword.put(:checkpoint, checkpoint)
                  |> reserve_greenhouse_time(
                    provider,
                    state,
                    deadline,
                    caller,
                    batch,
                    request,
                    clean
                  )

                adapter.load(batch, now, request, clean, intent)
              end)
            catch
              _, _ -> :failed
            end

          {provider, result}
        end,
        max_concurrency: 2,
        timeout: max(1, time_left(deadline) + state.grace),
        on_timeout: :kill_task,
        zip_input_on_exit: true
      )
      |> Enum.reduce(state.providers, fn
        {:ok, {provider, {:ok, snapshot}}}, acc ->
          save(acc, provider, snapshot, state.clock.(), intent)

        {:ok, {provider, {:paused, status, resume}}}, acc ->
          snapshot = unavailable(provider, boards[provider], status)
          next = pause_next(status, resume, state.clock.())
          save(acc, provider, Map.put(snapshot, :next, next), state.clock.(), intent)

        {:ok, {provider, :failed}}, acc ->
          snapshot = partial(run, provider, boards[provider], "refresh_failed")
          save(acc, provider, snapshot, state.clock.(), intent)

        {:exit, {{provider, _adapter}, reason}}, acc ->
          status = if reason == :timeout, do: "refresh_timeout", else: "refresh_failed"
          snapshot = partial(run, provider, boards[provider], status)
          save(acc, provider, snapshot, state.clock.(), intent)
      end)
    after
      Supervisor.stop(supervisor)
    end
  end

  defp reserve_greenhouse_time(intent, :greenhouse, state, deadline, caller, boards, get, clean) do
    detail_slot = state.get_reserve + state.guard_reserve
    first_round = state.guard_reserve * length(boards)

    # After at least one nonempty listing, avoid beginning another listing
    # unless there is still time for one guarded pass and one full detail.
    listing = fn url ->
      with :ok <- admission(deadline, caller, state.get_reserve, detail_slot + first_round),
           do: get.(url)
    end

    metadata_guard = fn ->
      slots = if time_left(deadline) >= first_round + 2 * detail_slot, do: 2, else: 1

      fn mode, text ->
        with :ok <- admission(deadline, caller, state.guard_reserve, slots * detail_slot),
             do: clean.(mode, text)
      end
    end

    Keyword.merge(intent, reserved_listing_get: listing, metadata_guard: metadata_guard)
  end

  defp reserve_greenhouse_time(intent, _, _, _, _, _, _, _), do: intent

  defp admission(deadline, caller, work, held) do
    cond do
      not allowed_work?(deadline, work, caller) -> {:error, :refresh_budget}
      time_left(deadline) < work + held -> {:error, :detail_time_reserved}
      true -> :ok
    end
  end

  defp source_request(:gupy, state, run, lease, deadline, caller) do
    fn step, message ->
      bounded_request(state, run, :gupy, lease, step, deadline, caller, fn ->
        state.gupy_post.(step, message)
      end)
    end
  end

  defp source_request(provider, state, run, lease, deadline, caller) do
    fn url ->
      bounded_request(state, run, provider, lease, url, deadline, caller, fn ->
        state.get.(url)
      end)
    end
  end

  defp bounded_request(state, run, provider, lease, label, deadline, caller, request) do
    if allowed_work?(deadline, state.get_reserve, caller) do
      tracked_request(state, run, provider, lease, label, deadline, caller, request)
    else
      {:error, :refresh_budget}
    end
  end

  defp tracked_request(state, run, provider, lease, label, deadline, caller, request) do
    with :ok <- SourcePause.before_get(lease) do
      if lease, do: RefreshRun.lease(run, provider, "interrupted_request")

      if allowed_work?(deadline, max(0, state.get_reserve - 250), caller) do
        key = RefreshRun.attempt(run, provider, label, state.log_requests)
        result = request.()
        persisted = SourcePause.after_get(lease, result, state.clock.())
        if persisted == :ok, do: RefreshRun.lease(run, provider, nil)
        RefreshRun.outcome(run, key, result, state.log_requests)
        settle(persisted, result)
      else
        result = {:error, :refresh_budget}
        persisted = SourcePause.after_get(lease, result, state.clock.())
        if persisted == :ok, do: RefreshRun.lease(run, provider, nil)
        settle(persisted, result)
      end
    else
      _ -> {:error, :pause_state_unavailable}
    end
  end

  defp settle(:ok, result), do: result
  defp settle(_, _), do: {:error, :pause_state_unavailable}

  defp partial(run, provider, boards, status) do
    snapshot = RefreshRun.partial(run, provider)
    reported = Map.new(snapshot.sources, &{&1["board"], &1})

    sources =
      Enum.map(boards, fn {board, company} ->
        Map.get(reported, board, %{
          "id" => Atom.to_string(provider),
          "board" => board,
          "company" => company,
          "status" => status
        })
      end)

    snap = %{snapshot | sources: sources, scan_limited: true} |> Map.put(:incomplete, status)

    if pause = RefreshRun.lease(run, provider) do
      %{snap | stopped: true} |> Map.merge(%{next: :disabled, pause_status: pause})
    else
      snap
    end
  end

  defp pause_next(_, %DateTime{} = resume, _), do: DateTime.to_unix(resume, :microsecond)

  defp pause_next("refresh_in_progress", nil, now),
    do: DateTime.to_unix(DateTime.add(now, 5), :microsecond)

  defp pause_next(_, nil, _), do: :disabled

  defp save(providers, provider, snapshot, now, intent) do
    next =
      if snapshot.cooldown == :disabled,
        do: :disabled,
        else: DateTime.to_unix(now, :microsecond) + snapshot.cooldown * 1_000_000

    next = Map.get(snapshot, :next, next)

    expire_in =
      if Enum.any?(snapshot.sources, &(&1["status"] == "refresh_in_progress")), do: 5, else: @ttl

    expires = DateTime.add(now, expire_in)
    Process.send_after(self(), {:expire, provider, expires}, :timer.seconds(expire_in))
    cache_intent = %{"role" => intent[:role], "founding_only" => intent[:founding_only] == true}

    Map.put(providers, provider, %{
      snapshot: snapshot,
      expires: expires,
      next: next,
      intent: cache_intent,
      pause_reason: Map.get(snapshot, :pause_status) || pause_reason(snapshot)
    })
  end

  defp due?(nil, _), do: true
  defp due?(%{next: :disabled}, _), do: false
  defp due?(%{next: next}, now), do: DateTime.to_unix(now, :microsecond) >= next

  defp fresh?(%{snapshot: snapshot, expires: expires}, now) when not is_nil(snapshot),
    do: DateTime.compare(now, expires) == :lt

  defp fresh?(_, _), do: false

  defp find_job(providers, id, now) do
    Enum.find_value(providers, fn {_key, entry} ->
      if fresh?(entry, now), do: Enum.find(entry.snapshot.postings, &(&1.id == id))
    end)
  end

  defp unavailable(provider, boards, status) do
    empty = %{
      Batch.empty()
      | stopped:
          status in [
            "access_denied",
            "paused",
            "pause_state_unavailable",
            "interrupted_request",
            "refresh_in_progress"
          ]
    }

    Enum.reduce(Enum.reverse(boards), empty, fn {board, company}, batch ->
      Batch.report(batch, provider, board, company, status)
    end)
  end

  defp pause_reason(snapshot) do
    if Enum.any?(snapshot.sources, &(&1["status"] == "interrupted_request")),
      do: "interrupted_request",
      else:
        if(Enum.any?(snapshot.sources, &(&1["status"] == "pause_state_unavailable")),
          do: "pause_state_unavailable",
          else: "access_denied"
        )
  end

  defp attempts(sources) do
    Enum.sum_by(sources, fn source ->
      Enum.sum_by(source["requests_this_call"], fn {_kind, metrics} -> metrics["attempted"] end)
    end)
  end

  defp allowed_work?(deadline, reserve, caller),
    do: Process.alive?(caller) and time_left(deadline) >= reserve

  defp deadline, do: System.monotonic_time(:millisecond) + @refresh_budget
  defp time_left(deadline), do: deadline - System.monotonic_time(:millisecond)
  defp sum(snapshots, key), do: Enum.sum_by(snapshots, &Map.fetch!(&1, key))

  defp config do
    mode = System.get_env("VAGAS_SOURCE")

    with {:ok, guard, argument} <- configured_guard(),
         {:ok, boards} <- configured_boards(mode, argument) do
      {:ok, boards, guard, argument}
    end
  end

  defp configured_guard do
    path = System.get_env("VAGAS_POSTING_GUARD")

    case System.get_env("VAGAS_GUARD_BACKEND") do
      backend when backend in [nil, "python"] -> {:ok, PostingGuard, path}
      "native" when path == nil -> {:ok, NativePostingGuard, :native}
      _ -> {:error, :invalid_config}
    end
  end

  defp configured_boards("gupy", _), do: {:ok, %{gupy: [Gupy.board()]}}

  defp configured_boards(mode, argument) when is_binary(argument) or argument == :native do
    ashby_selection = if mode == "boards", do: System.get_env("VAGAS_ASHBY_BOARDS")
    Boards.configured(System.get_env("VAGAS_GREENHOUSE_BOARDS"), ashby_selection)
  end

  defp configured_boards(_, _), do: {:error, :invalid_config}
end
