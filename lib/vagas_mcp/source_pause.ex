defmodule VagasMcp.SourcePause do
  @moduledoc false
  alias VagasMcp.Sources.Batch

  @lock_wait 250
  @marker "vagas-lock\n"

  def directory do
    base = System.get_env("XDG_STATE_HOME", "")
    base = if String.starts_with?(base, "/"), do: base, else: Path.expand("~/.local/state")
    Path.join(base, "mcp-vagas")
  end

  # Only the durable lease and pause cross processes, never postings or search intent.
  def with_provider(nil, _provider, _now, run), do: {:ok, run.(nil)}

  def with_provider(dir, provider, now, run) when provider in [:greenhouse, :ashby, :gupy] do
    path = Path.join(dir, Atom.to_string(provider))

    with :ok <- private_directory(dir),
         {:ok, port} <- lock(path <> ".lock") do
      try do
        state = path <> ".json"

        case read(state) do
          {:ok, %{"state" => "ready"}} ->
            {:ok, run.(state)}

          {:ok, %{"state" => "rate_limited", "until" => until}} ->
            if DateTime.compare(now, until) != :lt,
              do: {:ok, run.(state)},
              else: {:paused, "paused", until}

          {:ok, %{"state" => "access_denied"}} ->
            {:paused, "access_denied", nil}

          {:ok, %{"state" => "in_flight"}} ->
            {:paused, "interrupted_request", nil}

          _ ->
            {:paused, "pause_state_unavailable", nil}
        end
      after
        if Port.info(port), do: Port.close(port)
      end
    else
      {:error, :busy} -> {:paused, "refresh_in_progress", nil}
      _ -> {:paused, "pause_state_unavailable", nil}
    end
  end

  def before_get(nil), do: :ok
  def before_get(path), do: write(path, %{"state" => "in_flight"})

  def after_get(nil, _response, _now), do: :ok

  def after_get(path, {:error, {:rate_limited, _} = reason}, now) do
    until = Batch.empty() |> Batch.stop(reason, now) |> then(&DateTime.add(now, &1.cooldown))
    write(path, %{"state" => "rate_limited", "until" => DateTime.to_iso8601(until)})
  rescue
    _ -> {:error, :pause_state_unavailable}
  end

  def after_get(path, {:error, code}, _now) when code in [401, 403],
    do: write(path, %{"state" => "access_denied"})

  def after_get(path, _response, _now), do: write(path, %{"state" => "ready"})

  defp private_directory(dir) do
    with :ok <- File.mkdir_p(Path.dirname(dir)),
         result when result in [:ok, {:error, :eexist}] <- File.mkdir(dir),
         {:ok, %File.Stat{type: :directory}} <- File.lstat(dir),
         :ok <- File.chmod(dir, 0o700) do
      :ok
    end
  end

  # flock holds the lock across every request of the refresh. The cat handshake
  # only echoes once the lock is held, and EOF from a dead owner releases it.
  defp lock(path) do
    port =
      Port.open({:spawn_executable, "/usr/bin/flock"}, [
        :binary,
        :exit_status,
        :use_stdio,
        :hide,
        :stderr_to_stdout,
        args: ["--nonblock", "--no-fork", "--conflict-exit-code", "73", path, "/usr/bin/cat"],
        env: for({key, _} <- System.get_env(), do: {String.to_charlist(key), false})
      ])

    result =
      if Port.command(port, @marker) do
        receive do
          {^port, {:data, @marker}} -> {:ok, port}
          {^port, {:exit_status, 73}} -> {:error, :busy}
          {^port, _} -> {:error, :unavailable}
        after
          @lock_wait -> {:error, :unavailable}
        end
      else
        {:error, :unavailable}
      end

    if result != {:ok, port} and Port.info(port), do: Port.close(port)
    result
  rescue
    _ -> {:error, :unavailable}
  end

  defp read(path) do
    case File.lstat(path) do
      {:error, :enoent} ->
        {:ok, %{"state" => "ready"}}

      {:ok, %File.Stat{type: :regular, size: size}} when size <= 256 ->
        with {:ok, bytes} <- File.read(path), {:ok, state} <- JSON.decode(bytes) do
          case state do
            %{"state" => "rate_limited", "until" => until} when is_binary(until) ->
              with {:ok, date, 0} <- DateTime.from_iso8601(until),
                   do: {:ok, %{state | "until" => date}}

            state ->
              {:ok, state}
          end
        end

      _ ->
        {:error, :unavailable}
    end
  end

  defp write(path, state) do
    temp = path <> ".tmp"

    with :ok <- sync_file(temp, JSON.encode!(state)),
         :ok <- File.rename(temp, path),
         {:ok, dir} <- :file.open(Path.dirname(path), [:read, :raw, :directory]) do
      try do
        :file.sync(dir)
      after
        :file.close(dir)
      end
    else
      _ -> {:error, :pause_state_unavailable}
    end
  end

  defp sync_file(path, body) do
    # A leftover temp file is evidence of a failed update. Fail closed rather
    # than overwrite it or resume a request with missing pause information.
    with {:ok, file} <- :file.open(path, [:write, :raw, :binary, :exclusive]) do
      try do
        with :ok <- File.chmod(path, 0o600),
             :ok <- :file.write(file, body),
             do: :file.sync(file)
      after
        :file.close(file)
      end
    end
  end
end
