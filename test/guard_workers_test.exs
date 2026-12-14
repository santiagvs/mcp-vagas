defmodule VagasMcp.GuardWorkersTest do
  use ExUnit.Case, async: true
  alias VagasMcp.GuardWorkers

  defp pool(opts) do
    start_supervised!({GuardWorkers, [name: nil] ++ opts})
  end

  test "a lost caller cannot leave a worker running or permanently consume its slot" do
    server = pool(limit: 1)
    observer = self()

    owner =
      spawn(fn ->
        GuardWorkers.run(
          fn ->
            send(observer, {:running, self()})
            Process.sleep(:infinity)
          end,
          server,
          5_000
        )
      end)

    assert_receive {:running, worker}, 1_000
    monitor = Process.monitor(worker)
    assert GuardWorkers.run(fn -> {:ok, "should not run"} end, server) == {:error, :busy}
    Process.exit(owner, :kill)
    assert_receive {:DOWN, ^monitor, :process, ^worker, :killed}, 1_000
    assert_slot_released(server)
  end

  test "the deadline blocks a late answer and stops the worker" do
    server = pool(limit: 1)
    observer = self()

    caller =
      Task.async(fn ->
        GuardWorkers.run(
          fn ->
            send(observer, {:running, self()})
            Process.sleep(2_000)
            {:ok, "late"}
          end,
          server,
          150
        )
      end)

    assert_receive {:running, worker}, 1_000
    monitor = Process.monitor(worker)
    assert Task.await(caller) == {:error, :timeout}
    assert_receive {:DOWN, ^monitor, :process, ^worker, :killed}, 1_000
    assert_slot_released(server)
  end

  test "a worker over its heap limit cannot release text or kill the pool" do
    server = pool(heap_words: 8_192)

    assert GuardWorkers.run(
             fn ->
               kept = Enum.to_list(1..200_000)
               :erlang.garbage_collect()
               {:ok, Integer.to_string(length(kept))}
             end,
             server
           ) == {:error, :worker_stopped}

    assert GuardWorkers.run(fn -> {:ok, "clean worker"} end, server) == {:ok, "clean worker"}
  end

  defp assert_slot_released(server) do
    result =
      Enum.reduce_while(1..100, nil, fn _, _ ->
        case GuardWorkers.run(fn -> {:ok, "clean worker"} end, server) do
          {:error, :busy} ->
            Process.sleep(5)
            {:cont, nil}

          other ->
            {:halt, other}
        end
      end)

    assert result == {:ok, "clean worker"}
  end
end
