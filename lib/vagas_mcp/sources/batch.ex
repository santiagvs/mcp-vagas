defmodule VagasMcp.Sources.Batch do
  @moduledoc false

  @scan_limit 90
  @candidate_limit 30

  def scan_limit, do: @scan_limit
  def candidate_limit, do: @candidate_limit

  # Share unused metadata work without allowing one large board to take it all.
  # Only successful listings contribute to the pool.
  def scan_allowances(sizes) do
    base = Enum.map(sizes, &min(&1, @scan_limit))
    caps = Enum.map(sizes, &min(&1, 2 * @scan_limit))
    spread(base, caps, length(sizes) * @scan_limit - Enum.sum(base))
  end

  defp spread(base, caps, free) do
    {next, remaining} =
      Enum.zip_reduce(base, caps, {[], free}, fn current, cap, {used, left} ->
        if left > 0 and current < cap,
          do: {[current + 1 | used], left - 1},
          else: {[current | used], left}
      end)

    next = Enum.reverse(next)
    if remaining == 0 or remaining == free, do: next, else: spread(next, caps, remaining)
  end

  def empty do
    %{
      postings: [],
      sources: [],
      blocked: 0,
      out_of_scope: 0,
      invalid: 0,
      cooldown: 3_600,
      stopped: false,
      details_requested: 0,
      scan_limited: false,
      details_limited: false
    }
  end

  # Each callback guards the textual fields before it classifies the row.
  # The candidate cap applies after classification, not to raw rows.
  def scan(rows, classify, rank, allowance \\ @scan_limit, reorder \\ &Function.identity/1) do
    [{nil, candidates, counts}] = scan_fair([{nil, rows, allowance, classify}], rank, reorder)
    {candidates, counts}
  end

  # One guarded row per board per round. A shared deadline stops all scans
  # without marking rows that never passed the guard as examined.
  def scan_fair(boards, rank, reorder) do
    pending =
      Enum.map(boards, fn {key, rows, allowance, classify} ->
        selected = Enum.take(rows, allowance)

        %{
          key: key,
          pending: selected,
          selected: length(selected),
          total: length(rows),
          allowance: allowance,
          classify: classify,
          examined: 0,
          candidates: [],
          excluded: %{},
          invalid_reasons: %{}
        }
      end)

    {scans, stop} = scan_rounds(pending, [])
    Enum.map(scans, &finish_scan(&1, stop, rank, reorder))
  end

  defp scan_rounds([], []), do: {[], nil}
  defp scan_rounds([], next), do: scan_rounds(Enum.reverse(next), [])

  defp scan_rounds([%{pending: []} = scan | rest], next) do
    {scans, stop} = scan_rounds(rest, next)
    {[scan | scans], stop}
  end

  defp scan_rounds([%{pending: [row | remaining]} = scan | rest], next) do
    case scan.classify.(row) do
      {:error, reason} when reason in [:refresh_budget, :detail_time_reserved] ->
        {Enum.reverse(next, [scan | rest]), reason}

      outcome ->
        updated = %{observe(scan, outcome) | pending: remaining, examined: scan.examined + 1}
        scan_rounds(rest, [updated | next])
    end
  end

  defp observe(scan, {:ok, item}), do: %{scan | candidates: [item | scan.candidates]}
  defp observe(scan, {:skip, reason}), do: exclude(scan, reason)

  # Reasons are fixed adapter labels; count a rejected row only once overall.
  defp observe(scan, {:error, {:invalid_fields, reasons}}) do
    counts =
      reasons
      |> Enum.uniq()
      |> Enum.reduce(scan.invalid_reasons, fn reason, acc ->
        count(acc, Atom.to_string(reason))
      end)

    %{exclude(scan, "invalid_fields") | invalid_reasons: counts}
  end

  defp observe(scan, {:error, :invalid_fields}), do: exclude(scan, "invalid_fields")
  defp observe(scan, {:error, _}), do: exclude(scan, "blocked_by_guard")

  defp exclude(scan, reason), do: %{scan | excluded: count(scan.excluded, reason)}

  defp finish_scan(scan, stop, rank, reorder) do
    stop = if scan.pending != [], do: stop

    candidates_selected =
      scan.candidates
      |> Enum.reverse()
      |> Enum.sort_by(rank)
      |> reorder.()
      |> Enum.take(@candidate_limit)

    omitted = length(scan.candidates) - length(candidates_selected)

    counts = %{
      "scan_allowance" => scan.allowance,
      "rows_selected" => scan.selected,
      "rows_examined" => scan.examined,
      "unexamined_rows" => scan.total - scan.examined,
      "candidates" => length(scan.candidates),
      "candidates_omitted" => omitted,
      "excluded_in_adapter" => scan.excluded,
      "scan_limited" => scan.total > scan.selected or stop != nil or omitted > 0,
      "scan_stop_reason" => stop && error_label(stop),
      "refresh_budget_exhausted" => stop == :refresh_budget
    }

    counts =
      if map_size(scan.invalid_reasons) > 0,
        do: Map.put(counts, "invalid_fields_by_reason", scan.invalid_reasons),
        else: counts

    {scan.key, candidates_selected, counts}
  end

  def count(counts, key), do: Map.update(counts, key, 1, &(&1 + 1))

  def apply_scan(state, %{"scan_limited" => limited, "excluded_in_adapter" => excluded}) do
    %{
      state
      | scan_limited: state.scan_limited or limited,
        blocked: state.blocked + Map.get(excluded, "blocked_by_guard", 0),
        invalid: state.invalid + Map.get(excluded, "invalid_fields", 0),
        out_of_scope: state.out_of_scope + out_of_scope(excluded)
    }
  end

  def out_of_scope(excluded),
    do: Enum.sum_by(["role", "location", "not_a_posting"], &Map.get(excluded, &1, 0))

  def report_error(state, provider, board, company, reason, now) do
    code = http_status(reason)

    state = %{
      state
      | scan_limited: state.scan_limited or reason in [:refresh_budget, :detail_time_reserved]
    }

    state
    |> stop(reason, now)
    |> report(
      provider,
      board,
      company,
      error_label(reason),
      if(code, do: %{"http_status" => code}, else: %{})
    )
  end

  def report(state, provider, board, company, status, counts \\ %{}) do
    source =
      Map.merge(counts, %{
        "id" => Atom.to_string(provider),
        "board" => board,
        "company" => company,
        "status" => status
      })

    %{state | sources: [source | state.sources]}
  end

  def stop(state, {:rate_limited, retry_after}, now) do
    %{state | stopped: true, cooldown: max(state.cooldown, retry_seconds(retry_after, now))}
  end

  def stop(state, code, _) when code in [401, 403] do
    %{state | stopped: true, cooldown: :disabled}
  end

  def stop(state, :pause_state_unavailable, _), do: %{state | stopped: true, cooldown: :disabled}

  def stop(state, _, _), do: state

  def error_label({:rate_limited, _}), do: "rate_limited"
  def error_label(code) when code in [401, 403], do: "access_denied"
  def error_label(404), do: "not_found"
  def error_label(410), do: "gone"
  def error_label(code) when code in 100..599, do: "http_error"
  def error_label(:refresh_budget), do: "refresh_budget"
  def error_label(:detail_time_reserved), do: "detail_time_reserved"
  def error_label(:pause_state_unavailable), do: "pause_state_unavailable"
  def error_label(:timeout), do: "timeout"
  def error_label(:size_limit), do: "size_limit"
  def error_label(:invalid_response), do: "invalid_response"
  def error_label(:network_error), do: "network_error"
  def error_label(:helper_unavailable), do: "helper_unavailable"
  def error_label(:rpc_error), do: "rpc_error"
  def error_label(:tool_error), do: "tool_error"
  def error_label(:unsupported_session), do: "unsupported_session"
  def error_label(_), do: "unavailable"

  defp http_status({:rate_limited, _}), do: 429
  defp http_status(code) when code in 100..599, do: code
  defp http_status(_), do: nil

  defp retry_seconds(value, now) when is_binary(value) and byte_size(value) <= 128 do
    case Integer.parse(String.trim(value)) do
      {seconds, ""} when seconds >= 0 ->
        seconds

      _ ->
        with {{_, _, _}, {_, _, _}} = erl <-
               :httpd_util.convert_request_date(String.to_charlist(value)),
             {:ok, native} <- NaiveDateTime.from_erl(erl),
             {:ok, dt} <- DateTime.from_naive(native, "Etc/UTC") do
          DateTime.diff(dt, now, :second)
        else
          _ -> 86_400
        end
    end
  rescue
    _ -> 86_400
  end

  defp retry_seconds(_, _), do: 86_400
end
