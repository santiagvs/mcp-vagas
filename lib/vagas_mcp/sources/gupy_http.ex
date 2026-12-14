defmodule VagasMcp.Sources.GupyHTTP do
  @moduledoc false
  alias VagasMcp.LocalCommand

  @host "candidates.mcp.api.gupy.io"
  @protocol "2025-11-25"
  @limit 256 * 1024
  @marker "\n--vagas-gupy-response--\n"
  @steps %{initialize: 1, initialized: nil, listing: 2}

  def host, do: @host
  def protocol, do: @protocol
  def body_limit, do: @limit

  def post(step, message) when is_map_key(@steps, step) do
    protocol_header =
      if step == :initialize, do: [], else: ["--header", "MCP-Protocol-Version: " <> @protocol]

    # The only connection is to the candidate MCP; no session, credentials,
    # redirects, retries, or transport-level tool replay.
    args =
      [
        "--disable",
        "--silent",
        "--fail",
        "--noproxy",
        "*",
        "--proto",
        "=https",
        "--tlsv1.2",
        "--connect-timeout",
        "2",
        "--max-time",
        "4",
        "--max-filesize",
        Integer.to_string(@limit),
        "--header",
        "Accept: application/json, text/event-stream",
        "--header",
        "Content-Type: application/json",
        "--header",
        "Connection: close",
        "--user-agent",
        "mcp-vagas-local/0.2 (personal read-only job search)",
        "--data-binary",
        JSON.encode!(message),
        "--write-out",
        @marker <> "%{http_code}\n%header{retry-after}\n%{content_type}\n%header{mcp-session-id}"
      ] ++ protocol_header ++ ["--", "https://#{@host}/mcp"]

    LocalCommand.run("/usr/bin/curl", args, "", @limit + 2_048, 4_500)
    |> classify(step)
  end

  @doc false
  def classify({:ok, status, output}, step) when status in [0, 22] do
    with {at, width} <- List.last(:binary.matches(output, @marker)),
         tail <- binary_part(output, at + width, byte_size(output) - at - width),
         [status, retry_after, content_type, session] <- :binary.split(tail, "\n", [:global]),
         {code, ""} <- Integer.parse(status) do
      if at <= @limit,
        do: response(step, code, binary_part(output, 0, at), retry_after, content_type, session),
        else: {:error, :size_limit}
    else
      _ -> {:error, :invalid_response}
    end
  end

  def classify({:ok, 28, _}, _), do: {:error, :timeout}
  def classify({:ok, 63, _}, _), do: {:error, :size_limit}

  def classify({:error, reason}, _) when reason in [:timeout, :size_limit],
    do: {:error, reason}

  def classify({:error, :unavailable}, _), do: {:error, :helper_unavailable}
  def classify(_, _), do: {:error, :network_error}

  defp response(_, 429, _, retry_after, _, _), do: {:error, {:rate_limited, retry_after}}
  defp response(_, code, _, _, _, _) when code in [401, 403], do: {:error, code}
  defp response(_, code, _, _, _, _) when code not in [200, 202], do: {:error, code}
  defp response(_, _, _, _, _, session) when session != "", do: {:error, :unsupported_session}
  defp response(:initialized, 202, "", _, _, ""), do: {:ok, :accepted}

  defp response(step, 200, body, _, type, "") when step in [:initialize, :listing] do
    id = Map.fetch!(@steps, step)

    case type |> String.split(";", parts: 2) |> hd() |> String.downcase() |> String.trim() do
      "application/json" -> body |> JSON.decode() |> rpc(id)
      "text/event-stream" -> event_stream(body, id)
      _ -> {:error, :invalid_response}
    end
  end

  defp response(_, _, _, _, _, _), do: {:error, :invalid_response}

  defp event_stream(body, id) do
    body
    |> :binary.replace("\r\n", "\n", [:global])
    |> :binary.split("\n\n", [:global])
    |> Enum.drop(-1)
    |> Enum.reduce_while({:error, :invalid_response}, fn event, acc ->
      lines =
        for <<"data:", line::binary>> <- :binary.split(event, "\n", [:global]), do: data(line)

      if lines == [] do
        {:cont, acc}
      else
        decoded = JSON.decode(Enum.join(lines, "\n"))

        case decoded do
          {:ok, %{"id" => ^id}} -> {:halt, rpc(decoded, id)}
          {:ok, %{"jsonrpc" => "2.0"}} -> {:cont, acc}
          _ -> {:halt, {:error, :invalid_response}}
        end
      end
    end)
  end

  defp data(<<" ", rest::binary>>), do: rest
  defp data(line), do: line

  defp rpc({:ok, %{"jsonrpc" => "2.0", "id" => id} = reply}, id) do
    case reply do
      %{"error" => _} -> {:error, :rpc_error}
      %{"result" => result} when is_map(result) -> {:ok, result}
      _ -> {:error, :invalid_response}
    end
  end

  defp rpc(_, _), do: {:error, :invalid_response}
end
