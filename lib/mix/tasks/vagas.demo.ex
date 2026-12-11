defmodule Mix.Tasks.Vagas.Demo do
  @shortdoc "Exibe a triagem privada com perfil e histórico fictícios"
  use Mix.Task

  alias VagasMcp.{Fixtures, Triage}

  @impl true
  def run([]) do
    Mix.Task.run("app.start")

    Fixtures.postings()
    |> Triage.search(Fixtures.now(), &Fixtures.guard_simulado/1)
    |> Triage.private(Fixtures.profile(), Fixtures.history())
    |> Map.put("mode", "simulated")
    |> JSON.encode!()
    |> Mix.shell().info()
  end

  def run(_), do: Mix.raise("Uso: mix vagas.demo")
end
