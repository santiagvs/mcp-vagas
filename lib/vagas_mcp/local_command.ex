defmodule VagasMcp.LocalCommand do
  @moduledoc false

  # The parent owns the port. Closing it on timeout or excess output keeps a
  # broken helper from holding up the MCP. Captured output, including stderr,
  # stays internal and is never returned verbatim to a model or logged.
  def run(executable, args, input, max_output, timeout) do
    task =
      Task.async(fn -> execute(executable, args, input, max_output, timeout) end)

    case Task.yield(task, timeout) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> result
      _ -> {:error, :timeout}
    end
  rescue
    _ -> {:error, :unavailable}
  end

  defp execute(executable, args, input, max_output, timeout) do
    deadline = System.monotonic_time(:millisecond) + timeout
    env = for {key, _} <- System.get_env(), do: {String.to_charlist(key), false}

    port =
      Port.open({:spawn_executable, executable}, [
        :binary,
        :exit_status,
        :use_stdio,
        :hide,
        :stderr_to_stdout,
        args: args,
        env: env
      ])

    try do
      if input != "", do: Port.command(port, input)
      collect(port, deadline, max_output, [])
    after
      if Port.info(port), do: Port.close(port)
    end
  rescue
    _ -> {:error, :unavailable}
  end

  defp collect(port, deadline, remaining, chunks) do
    receive do
      {^port, {:data, chunk}} when byte_size(chunk) <= remaining ->
        collect(port, deadline, remaining - byte_size(chunk), [chunk | chunks])

      {^port, {:data, _}} ->
        {:error, :size_limit}

      {^port, {:exit_status, status}} ->
        {:ok, status, IO.iodata_to_binary(Enum.reverse(chunks))}
    after
      max(0, deadline - System.monotonic_time(:millisecond)) -> {:error, :timeout}
    end
  end
end
