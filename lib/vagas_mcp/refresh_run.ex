defmodule VagasMcp.RefreshRun do
  @moduledoc false
  alias VagasMcp.Sources.Batch

  def start, do: :ets.new(__MODULE__, [:set, :public])
  def stop(run), do: :ets.delete(run)

  def checkpoint(run, provider, snapshot),
    do: :ets.insert(run, {{:snapshot, provider}, snapshot})

  def partial(run, provider), do: lookup(run, {:snapshot, provider}, Batch.empty())

  def lease(run, provider, status), do: :ets.insert(run, {{:lease, provider}, status})
  def lease(run, provider), do: lookup(run, {:lease, provider}, nil)

  def attempt(run, :gupy, step, log?) when step in [:initialize, :initialized, :listing] do
    {board, _} = VagasMcp.Sources.Gupy.board()
    record_attempt(run, {:request, :gupy, board, Atom.to_string(step)}, log?)
  end

  def attempt(run, provider, url, log?) do
    {board, kind} =
      case String.split(URI.parse(url).path, "/", trim: true) do
        ["v1", "boards", board, "jobs"] -> {board, "listing"}
        ["v1", "boards", board, "jobs", _id] -> {board, "detail"}
        ["posting-api", "job-board", board] -> {board, "listing"}
      end

    record_attempt(run, {:request, provider, board, kind}, log?)
  end

  defp record_attempt(run, key, log?) do
    increment(run, key, "attempted")
    log(log?, key, "attempted")
    key
  end

  def outcome(run, key, result, log?) do
    label =
      case result do
        {:ok, _} -> "ok"
        {:error, reason} -> Batch.error_label(reason)
      end

    increment(run, key, "finished")
    increment(run, key, label)
    log(log?, key, "finished", label)
  end

  def counts(run, provider, board) do
    kinds =
      if provider == :gupy,
        do: ["initialize", "initialized", "listing", "detail"],
        else: ["listing", "detail"]

    Map.new(kinds, fn kind ->
      entries =
        if run do
          Map.new(
            :ets.match(run, {{{:request, provider, board, kind}, :"$1"}, :"$2"}),
            &List.to_tuple/1
          )
        else
          %{}
        end

      {counts, outcomes} = Map.split(entries, ["attempted", "finished"])
      {kind, Map.merge(%{"attempted" => 0, "finished" => 0, "outcomes" => outcomes}, counts)}
    end)
  end

  defp increment(run, key, name),
    do: :ets.update_counter(run, {key, name}, {2, 1}, {{key, name}, 0})

  defp log(log?, key, stage, outcome \\ nil)
  defp log(false, _, _, _), do: :ok

  defp log(true, {:request, provider, board, kind}, stage, outcome) do
    IO.puts(
      :stderr,
      JSON.encode!(%{
        "event" => "vagas_request",
        "provider" => Atom.to_string(provider),
        "board" => board,
        "kind" => kind,
        "stage" => stage,
        "outcome" => outcome
      })
    )
  rescue
    _ -> :ok
  end

  defp lookup(run, key, default) do
    case :ets.lookup(run, key) do
      [{^key, value}] -> value
      [] -> default
    end
  end
end
