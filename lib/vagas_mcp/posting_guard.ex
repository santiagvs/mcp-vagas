defmodule VagasMcp.PostingGuard do
  @moduledoc """
  Approval boundary before triage or presentation. The offline source wires a simulated
  verdict; no external posting is eligible while the canonical script is unavailable.
  """

  alias VagasMcp.LocalCommand

  @max_input 96 * 1024
  @timeout 350
  @bootstrap """
  import html, io, re, resource, runpy, sys
  resource.setrlimit(resource.RLIMIT_CPU, (1, 1))
  path, mode, size = sys.argv[1:]
  data = sys.stdin.buffer.read(int(size))
  if len(data) != int(size):
      raise SystemExit(2)
  if mode == "--html":
      text = data.decode("utf-8")
      for _ in range(2):
          if not re.match(r"\\s*&(?:amp;)*lt;[!a-zA-Z]", text):
              break
          text = html.unescape(text)
      data = text.encode("utf-8")
  sys.stdin = io.TextIOWrapper(io.BytesIO(data), encoding="utf-8")
  sys.argv = [path, mode, "--json"]
  runpy.run_path(path, run_name="__main__")
  """

  def max_input_bytes, do: @max_input

  def available?(path) when is_binary(path) do
    Path.type(path) == :absolute and Path.basename(path) == "posting_guard.py" and
      File.regular?(path) and File.regular?(Path.join(Path.dirname(path), "page_decode.py")) and
      File.regular?("/usr/bin/python3")
  end

  def available?(_), do: false

  def clean(path, mode, input) when mode in [:text, :html] and is_binary(input) do
    if byte_size(input) <= @max_input and available?(path) do
      args = [
        "-I",
        "-B",
        "-c",
        @bootstrap,
        path,
        "--#{mode}",
        Integer.to_string(byte_size(input))
      ]

      case LocalCommand.run("/usr/bin/python3", args, input, @max_input * 2, @timeout) do
        {:ok, status, output} -> decode(status, output)
        _ -> {:error, :guard_unavailable}
      end
    else
      {:error, :guard_input_or_path}
    end
  end

  @doc false
  def decode(0, output) do
    with [verdict, rest] <- :binary.split(output, "\n--- findings ---\n"),
         [json, text] <- :binary.split(rest, "\n--- text ---\n"),
         {:ok, %{"verdict" => ^verdict} = findings} <- JSON.decode(json) do
      approve(text, findings)
    else
      _ -> {:error, :guard_rejected}
    end
  end

  def decode(_status, _output), do: {:error, :guard_rejected}

  @doc false
  def approve(text, %{"verdict" => verdict} = findings)
      when is_binary(text) and is_binary(verdict) do
    with true <- clean_verdict?(verdict, findings),
         true <- String.valid?(text),
         text <- String.trim(text),
         false <- text == "" or Regex.match?(~r/<\/?[a-z][^>]*>/iu, text) do
      {:ok, text}
    else
      _ -> {:error, :guard_rejected}
    end
  end

  def approve(_, _), do: {:error, :guard_rejected}

  defp clean_verdict?(verdict, %{
         "hidden_blocks" => [],
         "hidden_urls" => [],
         "instruction_like" => [],
         "invisible_flagged" => 0,
         "invisible_text" => [],
         "homoglyph_runs" => [],
         "invisible_chars" => invisible
       })
       when is_map(invisible) do
    Regex.match?(
      ~r/\Aposting_guard: clean(?: \([0-9]+ removed, none instruction-like\))?\z/,
      verdict
    ) and
      Map.get(invisible, "tag", 0) == 0
  end

  defp clean_verdict?(_verdict, _findings), do: false

  def allow?(posting, check) when is_function(check, 1) do
    check.(posting) == :ok
  rescue
    _ -> false
  catch
    _, _ -> false
  end

  def allow?(_posting, _check), do: false
end
