defmodule VagasMcp.NativePostingGuard do
  @moduledoc false
  alias VagasMcp.{GuardWorkers, NativeGuardArtifact, NativeGuardPin, PostingGuard}

  @compile {:no_warn_undefined,
            [NativeGuardArtifact, Elixir.PostingGuard, Elixir.PostingGuard.HTMLEntities]}
  @core [
    Elixir.PostingGuard,
    Elixir.PostingGuard.Encoding,
    Elixir.PostingGuard.HTML,
    Elixir.PostingGuard.HTMLEntities,
    Elixir.PostingGuard.ISO2022JP,
    Elixir.PostingGuard.Tables,
    Elixir.PostingGuard.Unicode
  ]
  @escaped_open ~r/\A\s*&(?:amp;)*lt;[!a-zA-Z]/u

  def available?(:native) do
    Process.whereis(GuardWorkers) != nil and artifact_available?()
  end

  def available?(_), do: false

  defp artifact_available? do
    with path when is_list(path) <- :code.which(NativeGuardArtifact),
         true <- Code.ensure_loaded?(NativeGuardArtifact),
         true <- function_exported?(NativeGuardArtifact, :source_digest, 0),
         true <- NativeGuardArtifact.source_digest() == NativeGuardPin.digest() do
      Enum.all?(@core, fn module ->
        case :code.which(module) do
          beam when is_list(beam) -> Path.dirname(beam) == Path.dirname(path)
          _ -> false
        end
      end)
    else
      _ -> false
    end
  rescue
    _ -> false
  catch
    _, _ -> false
  end

  def clean(:native, mode, input) when mode in [:html, :text] and is_binary(input) do
    if byte_size(input) <= PostingGuard.max_input_bytes() and available?(:native) do
      GuardWorkers.run(fn -> evaluate(mode, input) end)
    else
      {:error, :guard_input_or_path}
    end
  end

  def clean(_, _, _), do: {:error, :guard_input_or_path}

  defp evaluate(mode, input) do
    with true <- mode != :html or String.valid?(input),
         data <- if(mode == :html, do: unwrap(input, 2), else: input),
         {:ok, text, findings} <- Elixir.PostingGuard.evaluate(data, mode),
         true <- is_binary(text) and byte_size(text) <= 2 * PostingGuard.max_input_bytes() do
      PostingGuard.approve(text, findings)
    else
      _ -> {:error, :guard_rejected}
    end
  end

  defp unwrap(text, 0), do: text

  defp unwrap(text, left) do
    if Regex.match?(@escaped_open, text),
      do: unwrap(Elixir.PostingGuard.HTMLEntities.decode(text), left - 1),
      else: text
  end
end
