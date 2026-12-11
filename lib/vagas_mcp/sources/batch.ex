defmodule VagasMcp.Sources.Batch do
  @moduledoc false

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
  def error_label(:refresh_budget), do: "refresh_budget"
  def error_label(_), do: "unavailable"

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
