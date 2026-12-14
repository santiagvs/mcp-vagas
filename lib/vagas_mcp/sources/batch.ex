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
  def scan(rows, classify, rank, allowance \\ @scan_limit) do
    selected = Enum.take(rows, allowance)

    {candidates, examined, excluded, exhausted?} =
      Enum.reduce_while(selected, {[], 0, %{}, false}, fn row, {items, n, excluded, false} ->
        case classify.(row) do
          {:ok, item} ->
            {:cont, {[item | items], n + 1, excluded, false}}

          {:error, :refresh_budget} ->
            {:halt, {items, n, excluded, true}}

          {:skip, reason} ->
            {:cont, {items, n + 1, count(excluded, reason), false}}

          {:error, :invalid_fields} ->
            {:cont, {items, n + 1, count(excluded, "invalid_fields"), false}}

          {:error, _} ->
            {:cont, {items, n + 1, count(excluded, "blocked_by_guard"), false}}
        end
      end)

    candidates_selected =
      candidates |> Enum.reverse() |> Enum.sort_by(rank) |> Enum.take(@candidate_limit)

    capped? = length(rows) > length(selected)
    candidates_limited? = length(candidates) > length(candidates_selected)

    {candidates_selected,
     %{
       "scan_allowance" => allowance,
       "rows_selected" => length(selected),
       "rows_examined" => examined,
       "unexamined_rows" => length(rows) - examined,
       "candidates" => length(candidates),
       "candidates_omitted" => length(candidates) - length(candidates_selected),
       "excluded_in_adapter" => excluded,
       "scan_limited" => capped? or exhausted? or candidates_limited?,
       "refresh_budget_exhausted" => exhausted?
     }}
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
    state = %{state | scan_limited: state.scan_limited or reason == :refresh_budget}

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

  def stop(state, _, _), do: state

  def error_label({:rate_limited, _}), do: "rate_limited"
  def error_label(code) when code in [401, 403], do: "access_denied"
  def error_label(404), do: "not_found"
  def error_label(410), do: "gone"
  def error_label(code) when code in 100..599, do: "http_error"
  def error_label(:refresh_budget), do: "refresh_budget"
  def error_label(:timeout), do: "timeout"
  def error_label(:size_limit), do: "size_limit"
  def error_label(:invalid_response), do: "invalid_response"
  def error_label(:network_error), do: "network_error"
  def error_label(:helper_unavailable), do: "helper_unavailable"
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
