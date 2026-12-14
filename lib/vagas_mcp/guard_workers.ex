defmodule VagasMcp.GuardWorkers do
  @moduledoc false
  use GenServer

  @timeout_ms 350
  @max_workers 2
  @heap_words div(32 * 1024 * 1024, :erlang.system_info(:wordsize))

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))
  end

  def run(fun, server \\ __MODULE__, timeout_ms \\ @timeout_ms) when is_function(fun, 0) do
    deadline = now() + timeout_ms

    case GenServer.call(server, {:run, fun, deadline}, timeout_ms) do
      {:ok, _} = result -> if(now() < deadline, do: result, else: {:error, :timeout})
      {:error, _} = error -> error
    end
  catch
    :exit, {:timeout, _} -> {:error, :timeout}
    :exit, _ -> {:error, :unavailable}
  end

  @impl true
  def init(opts) do
    # Linked workers cannot survive the pool. Monitor them as well so a
    # worker is not replaced before its actual exit, even after a timeout.
    Process.flag(:trap_exit, true)

    {:ok,
     %{workers: %{}, limit: opts[:limit] || @max_workers, heap: opts[:heap_words] || @heap_words}}
  end

  @impl true
  def handle_call({:run, fun, deadline}, {owner, _} = from, state) do
    cond do
      now() >= deadline or not Process.alive?(owner) ->
        {:reply, {:error, :timeout}, state}

      map_size(state.workers) >= state.limit ->
        {:reply, {:error, :busy}, state}

      true ->
        pool = self()
        token = make_ref()
        owner_ref = Process.monitor(owner)

        {pid, monitor} =
          :erlang.spawn_opt(
            fn -> send(pool, {:done, token, execute(fun)}) end,
            [
              :monitor,
              :link,
              {:max_heap_size,
               %{
                 size: state.heap,
                 include_shared_binaries: true,
                 kill: true,
                 error_logger: false
               }}
            ]
          )

        timer = Process.send_after(self(), {:deadline, token}, max(0, deadline - now()))

        worker = %{
          pid: pid,
          monitor: monitor,
          owner: owner_ref,
          from: from,
          deadline: deadline,
          timer: timer,
          result: {:error, :worker_stopped}
        }

        {:noreply, put_in(state.workers[token], worker)}
    end
  end

  @impl true
  def handle_info({:done, token, result}, state) do
    {:noreply, update_worker(state, token, &%{&1 | result: result})}
  end

  def handle_info({:deadline, token}, state) do
    {:noreply,
     update_worker(state, token, fn worker ->
       Process.exit(worker.pid, :kill)
       reply(worker, {:error, :timeout})
     end)}
  end

  def handle_info({:DOWN, ref, :process, _, _}, state) do
    case Enum.find(state.workers, fn {_, worker} ->
           worker.monitor == ref or worker.owner == ref
         end) do
      {token, %{monitor: ^ref} = worker} ->
        reply(worker, if(now() < worker.deadline, do: worker.result, else: {:error, :timeout}))
        {:noreply, %{state | workers: Map.delete(state.workers, token)}}

      {token, %{owner: ^ref} = worker} ->
        Process.exit(worker.pid, :kill)
        {:noreply, put_in(state.workers[token], reply(worker, :abandoned))}

      nil ->
        {:noreply, state}
    end
  end

  def handle_info({:EXIT, _, _}, state), do: {:noreply, state}

  @impl true
  def terminate(_reason, state) do
    for {_, worker} <- state.workers, do: Process.exit(worker.pid, :kill)
    :ok
  end

  defp update_worker(state, token, fun) do
    case state.workers do
      %{^token => worker} -> put_in(state.workers[token], fun.(worker))
      _ -> state
    end
  end

  defp reply(%{from: nil} = worker, _), do: worker

  defp reply(worker, result) do
    Process.cancel_timer(worker.timer)
    Process.demonitor(worker.owner, [:flush])
    if result != :abandoned, do: GenServer.reply(worker.from, result)
    %{worker | from: nil}
  end

  defp execute(fun) do
    case fun.() do
      {:ok, data} when is_binary(data) -> {:ok, data}
      {:error, :guard_rejected} = error -> error
      _ -> {:error, :guard_rejected}
    end
  rescue
    _ -> {:error, :guard_rejected}
  catch
    _, _ -> {:error, :guard_rejected}
  end

  defp now, do: System.monotonic_time(:millisecond)
end
