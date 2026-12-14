defmodule VagasMcp.HTTPS do
  @moduledoc false
  alias VagasMcp.{Boards, LocalCommand}

  @max_body 2 * 1024 * 1024
  @marker "\n--vagas-response--\n"

  def get(url) do
    if Boards.allowed_url?(url) do
      args = [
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
        Integer.to_string(@max_body),
        "--header",
        "Accept: application/json",
        "--user-agent",
        "mcp-vagas-local/0.2 (personal read-only job search)",
        "--write-out",
        @marker <> "%{http_code}\n%header{retry-after}\n%{content_type}",
        "--",
        url
      ]

      LocalCommand.run("/usr/bin/curl", args, "", @max_body + 2_048, 4_500)
      |> classify_command()
    else
      {:error, :invalid_endpoint}
    end
  end

  @doc false
  def classify_command({:ok, status, output}) when status in [0, 22], do: parse(output)
  def classify_command({:ok, 28, _}), do: {:error, :timeout}
  def classify_command({:ok, 63, _}), do: {:error, :size_limit}

  def classify_command({:error, reason}) when reason in [:timeout, :size_limit],
    do: {:error, reason}

  def classify_command({:error, :unavailable}), do: {:error, :helper_unavailable}
  def classify_command(_), do: {:error, :network_error}

  defp parse(output) do
    with {at, width} <- List.last(:binary.matches(output, @marker)),
         body <- binary_part(output, 0, at),
         tail <- binary_part(output, at + width, byte_size(output) - at - width),
         [status, retry_after, type] <- :binary.split(tail, "\n", [:global]),
         {code, ""} <- Integer.parse(status) do
      if byte_size(body) <= @max_body,
        do: classify(code, body, retry_after, type),
        else: {:error, :size_limit}
    else
      _ -> {:error, :invalid_response}
    end
  end

  defp classify(200, body, _, type) do
    if type |> String.split(";", parts: 2) |> hd() |> String.downcase() == "application/json" do
      case JSON.decode(body) do
        {:ok, result} when is_map(result) -> {:ok, result}
        _ -> {:error, :invalid_response}
      end
    else
      {:error, :invalid_response}
    end
  end

  defp classify(429, _, retry_after, _), do: {:error, {:rate_limited, retry_after}}
  defp classify(code, _, _, _) when code in [401, 403, 404, 410], do: {:error, code}
  defp classify(code, _, _, _) when code in 100..599, do: {:error, code}
  defp classify(_, _, _, _), do: {:error, :invalid_response}
end
