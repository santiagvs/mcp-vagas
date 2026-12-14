Code.require_file("../lib/vagas_mcp/native_guard_pin.ex", __DIR__)

defmodule VagasMcp.BuildNativeGuard do
  @moduledoc false
  alias VagasMcp.NativeGuardPin

  def run([source, output]) do
    output = Path.expand(output)
    inputs = verified_inputs(Path.expand(source))
    # Require a new directory. No in-place updates to an artifact that a
    # running VM might load from, and no source loaded before verifying it.
    File.mkdir!(output)
    File.chmod!(output, 0o700)
    snapshot = Path.join(output, ".source")
    File.mkdir!(snapshot)

    try do
      for {path, data} <- inputs do
        path = Path.join(snapshot, path)
        File.mkdir_p!(Path.dirname(path))
        File.write!(path, data, [:exclusive])
      end

      manifest = Path.join(snapshot, "artifact.ex")

      File.write!(
        manifest,
        """
        defmodule VagasMcp.NativeGuardArtifact do
          @moduledoc false
          def source_digest, do: #{inspect(NativeGuardPin.digest())}
        end
        """,
        [:exclusive]
      )

      compile!(Enum.map(NativeGuardPin.sources(), &Path.join(snapshot, &1)), output)

      File.cp!(
        Path.join(snapshot, NativeGuardPin.license()),
        Path.join(output, "CPython-LICENSE.txt")
      )

      # An incomplete build must not be considered available.
      compile!([manifest], snapshot)
      beam = "Elixir.VagasMcp.NativeGuardArtifact.beam"
      File.rename!(Path.join(snapshot, beam), Path.join(output, beam))

      IO.puts(
        "Prepared native posting guard #{NativeGuardPin.digest()} (no packages downloaded)."
      )
    after
      File.rm_rf!(snapshot)
    end
  end

  def run(_), do: raise(ArgumentError, "expected: GUARD_SOURCE NEW_ARTIFACT_DIRECTORY")

  defp verified_inputs(source) do
    inputs =
      ([NativeGuardPin.license() | NativeGuardPin.sources()] ++ NativeGuardPin.tables())
      |> Enum.sort()
      |> Enum.map(fn name ->
        path = Path.join(source, name)

        case File.lstat!(path) do
          %File.Stat{type: :regular, size: size} when size <= 512 * 1024 ->
            {name, File.read!(path)}

          _ ->
            raise "invalid guard input: #{name}"
        end
      end)

    actual =
      inputs
      |> Enum.map(fn {name, data} -> [name, "\t", digest(data), "\n"] end)
      |> digest()

    if actual != NativeGuardPin.digest(),
      do: raise("native guard source does not match the reviewed pin")

    inputs
  end

  defp digest(data), do: :crypto.hash(:sha256, data) |> Base.encode16(case: :lower)

  defp compile!(paths, output) do
    case Kernel.ParallelCompiler.compile_to_path(paths, output, return_diagnostics: true) do
      {:ok, _modules, %{compile_warnings: [], runtime_warnings: []}} -> :ok
      _ -> raise "native guard artifact did not compile without warnings"
    end
  end
end

VagasMcp.BuildNativeGuard.run(System.argv())
