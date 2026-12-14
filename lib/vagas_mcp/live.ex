defmodule VagasMcp.Live do
  @moduledoc false
  use GenServer
  alias VagasMcp.{Boards, HTTPS, Posting, PostingGuard, Triage}
  alias VagasMcp.Sources.{Ashby, Batch, Greenhouse}

  @providers [greenhouse: Greenhouse, ashby: Ashby]
  @ttl 3_600
  @refresh_budget 47_000

  def enabled?, do: System.get_env("VAGAS_SOURCE") in ["greenhouse", "boards"]

  def start_link,
    do:
      GenServer.start_link(
        __MODULE__,
        {config(), &HTTPS.get/1, PostingGuard, &DateTime.utc_now/0},
        name: __MODULE__
      )

  def search(arguments, server \\ __MODULE__) do
    with {:ok, snapshots, now} <- GenServer.call(server, {:snapshot, arguments["role"]}, 55_000) do
      result =
        snapshots
        |> Enum.flat_map(& &1.postings)
        |> Triage.search(now, fn _ -> :ok end, Triage.tool_options(arguments))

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
      Map.put(
        source,
        "excluded_in_triage",
        Map.get(result.excluded_by_board, {provider, board}, %{})
      )
    end)
  end

  defp partial?(source) do
    source["status"] != "listed" or source["scan_limited"] == true or
      Map.get(source, "details_not_requested", 0) > 0 or
      Enum.any?(
        Map.keys(Map.get(source, "detail_outcomes", %{})),
        &(&1 not in ["checked", "gone", "blocked_by_guard"])
      )
  end

  def job(id) do
    with %Posting{} = posting <- GenServer.call(__MODULE__, {:job, id}, 55_000) do
      detail =
        posting
        |> Posting.detail()
        |> Map.put("mode", "live")
        |> Map.put("description", nil)
        |> Map.put("description_note", "Consulte o anúncio completo no link da fonte.")

      {:ok, detail}
    else
      _ -> {:error, :not_in_cache}
    end
  end

  def sources do
    case config() do
      {:ok, boards, path} ->
        available = PostingGuard.available?(path)

        %{
          "mode" => "live",
          "network_sources_enabled" => available,
          "guard" => if(available, do: "canonical", else: "unavailable"),
          "sources" =>
            for {provider, _adapter} <- @providers,
                {board, company} <- Map.get(boards, provider, []) do
              %{
                "id" => Atom.to_string(provider),
                "company" => company,
                "board" => board,
                "host" => Boards.host(provider)
              }
            end,
          "coverage" => "Boards selecionados; cache de uma hora por fonte.",
          "rows_examined_per_board_base" => Batch.scan_limit(),
          "rows_examined_per_board_limit" => %{
            "greenhouse" => Batch.scan_limit() * 2,
            "ashby" => Batch.scan_limit()
          },
          "candidates_per_board_limit" => Batch.candidate_limit(),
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

  @impl true
  def init({config, get, guard, clock}) do
    {:ok, %{config: config, get: get, guard: guard, clock: clock, providers: %{}}}
  end

  @impl true
  def handle_call(:snapshot, from, state), do: handle_call({:snapshot, nil}, from, state)

  def handle_call({:snapshot, role}, _from, state) do
    now = state.clock.()

    case state.config do
      {:ok, boards, path} ->
        if state.guard.available?(path) do
          {snapshots, providers} = refresh(state, now, boards, path, role)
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
           [{visible, _keys}] <- result.recent ++ result.undated do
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

  defp refresh(state, now, boards, path, role) do
    configured =
      for {provider, adapter} <- @providers,
          Map.has_key?(boards, provider),
          do: {provider, adapter}

    due = Enum.filter(configured, fn {provider, _} -> due?(state.providers[provider], now) end)
    providers = refresh_due(due, state, now, boards, path, role)

    snapshots =
      Enum.map(configured, fn {provider, _} ->
        entry = Map.fetch!(providers, provider)

        snapshot =
          cond do
            fresh?(entry, now) -> entry.snapshot
            entry.next == :disabled -> unavailable(provider, boards[provider], "access_denied")
            true -> unavailable(provider, boards[provider], "paused")
          end

        next = next_refresh_at(entry.next)
        %{snapshot | sources: Enum.map(snapshot.sources, &Map.put(&1, "next_refresh_at", next))}
      end)

    {snapshots, providers}
  end

  defp next_refresh_at(:disabled), do: nil

  defp next_refresh_at(next) do
    case DateTime.from_unix(next, :microsecond) do
      {:ok, date} -> DateTime.to_iso8601(date)
      {:error, _} -> nil
    end
  end

  defp refresh_due([], state, _, _, _, _), do: state.providers

  defp refresh_due(due, state, now, boards, path, role) do
    deadline = System.monotonic_time(:millisecond) + @refresh_budget
    {:ok, supervisor} = Task.Supervisor.start_link()

    try do
      supervisor
      |> Task.Supervisor.async_stream_nolink(
        due,
        fn {provider, adapter} ->
          get = fn url ->
            if time_left(deadline) >= 4_500, do: state.get.(url), else: {:error, :refresh_budget}
          end

          clean = fn mode, text ->
            if time_left(deadline) >= 500,
              do: state.guard.clean(path, mode, text),
              else: {:error, :refresh_budget}
          end

          {provider, adapter.load(Map.fetch!(boards, provider), now, get, clean, role)}
        end,
        max_concurrency: 2,
        timeout: @refresh_budget + 1_000,
        on_timeout: :kill_task,
        zip_input_on_exit: true
      )
      |> Enum.reduce(state.providers, fn
        {:ok, {provider, snapshot}}, acc ->
          save(acc, provider, snapshot, state.clock.())

        {:exit, {{provider, _adapter}, _reason}}, acc ->
          snapshot = unavailable(provider, boards[provider], "refresh_failed")
          save(acc, provider, snapshot, state.clock.())
      end)
    after
      Supervisor.stop(supervisor)
    end
  end

  defp save(providers, provider, snapshot, now) do
    next =
      if snapshot.cooldown == :disabled,
        do: :disabled,
        else: DateTime.to_unix(now, :microsecond) + snapshot.cooldown * 1_000_000

    expires = DateTime.add(now, @ttl)
    Process.send_after(self(), {:expire, provider, expires}, :timer.seconds(@ttl))
    Map.put(providers, provider, %{snapshot: snapshot, expires: expires, next: next})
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
    empty = %{Batch.empty() | stopped: status in ["access_denied", "paused"]}

    Enum.reduce(Enum.reverse(boards), empty, fn {board, company}, batch ->
      Batch.report(batch, provider, board, company, status)
    end)
  end

  defp time_left(deadline), do: deadline - System.monotonic_time(:millisecond)
  defp sum(snapshots, key), do: Enum.sum_by(snapshots, &Map.fetch!(&1, key))

  defp config do
    mode = System.get_env("VAGAS_SOURCE")
    path = System.get_env("VAGAS_POSTING_GUARD")
    ashby_selection = if mode == "boards", do: System.get_env("VAGAS_ASHBY_BOARDS")

    with true <- is_binary(path),
         {:ok, boards} <-
           Boards.configured(System.get_env("VAGAS_GREENHOUSE_BOARDS"), ashby_selection) do
      {:ok, boards, path}
    else
      _ -> {:error, :invalid_config}
    end
  end
end
