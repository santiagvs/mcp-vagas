defmodule VagasMcp.Server do
  @moduledoc false
  use Snodo.Server,
    name: "vagas",
    version: "0.1.0",
    schema_validator: Snodo.Schema.Validator.Basic

  alias VagasMcp.{Fixtures, Live, Posting, PostingGuard, Triage}

  def serve do
    if Live.enabled?(), do: {:ok, _pid} = Live.start_link()
    Snodo.Transport.Stdio.serve(runtime())
  end

  @doc false
  def result({:ok, result}), do: {:ok, result}
  def result({:error, :guard_unavailable}), do: unavailable("Guard canônico indisponível.")
  def result({:error, :invalid_config}), do: unavailable("Configuração inválida das fontes.")

  def result({:error, :access_denied}),
    do: unavailable("A fonte recusou acesso; consulta pausada.")

  def result({:error, :cooldown}),
    do: unavailable("A fonte limitou acesso; aguarde antes de consultar.")

  def result({:error, :not_in_cache}),
    do: unavailable("Vaga indisponível no cache. Faça uma busca primeiro.")

  defp unavailable(message), do: {:ok, Snodo.Result.error(message)}

  tool "search_jobs",
    description: "Busca vagas nas fontes configuradas; não usa perfil nem histórico.",
    additional_properties: false do
    annotations(%{"readOnlyHint" => true, "destructiveHint" => false, "openWorldHint" => true})

    argument "role", :string,
      description: "Família de cargo; omita para todas.",
      enum: ["software_engineer", "backend", "product_engineer", "full_stack"]

    argument "founding_only", :boolean,
      description: "Mostra só vagas com sinal de contratação inicial no título ou anúncio."

    argument "window_days", :integer,
      description: "Janela de publicação de 7 (padrão), 14 ou 30 dias. Usa o mesmo cache.",
      enum: [7, 14, 30]

    argument "limit", :integer,
      minimum: 1,
      maximum: 20,
      description: "Máximo de resultados no total (padrão: 10)."

    @impl true
    def call(arguments, _context) do
      if Live.enabled?(),
        do: VagasMcp.Server.result(Live.search(arguments)),
        else: simulated(arguments)
    end

    defp simulated(arguments) do
      result =
        Fixtures.postings()
        |> Triage.search(
          Fixtures.now(),
          &Fixtures.guard_simulado/1,
          Triage.tool_options(arguments)
        )
        |> Triage.public(Map.get(arguments, "limit", 10))
        |> Map.put("mode", "simulated")
        |> Map.put("reference_time", DateTime.to_iso8601(Fixtures.now()))

      {:ok, result}
    end
  end

  tool "get_job",
    description: "Lê os detalhes já consultados de uma vaga conhecida pelo ID.",
    additional_properties: false do
    annotations(%{"readOnlyHint" => true, "destructiveHint" => false, "openWorldHint" => false})

    argument "id", :string,
      required: true,
      max_length: 64,
      pattern: "^[a-z0-9-]+(?:\\.[a-z0-9-]+)*$",
      description: "ID retornado na busca."

    @impl true
    def call(%{"id" => id}, _context) do
      if Live.enabled?(), do: VagasMcp.Server.result(Live.job(id)), else: simulated(id)
    end

    defp simulated(id) do
      with %Posting{} = posting <- Enum.find(Fixtures.postings(), &(&1.id == id)),
           true <- PostingGuard.allow?(posting, &Fixtures.guard_simulado/1) do
        {:ok, posting |> Posting.detail() |> Map.put("mode", "simulated")}
      else
        _ -> {:ok, Snodo.Result.error("Vaga indisponível para consulta.")}
      end
    end
  end

  tool "list_sources",
    description: "Lista as fontes configuradas e limitações sem fazer consulta externa.",
    additional_properties: false do
    annotations(%{"readOnlyHint" => true, "destructiveHint" => false, "openWorldHint" => false})

    @impl true
    def call(_arguments, _context) do
      if Live.enabled?(), do: {:ok, Live.sources()}, else: simulated()
    end

    defp simulated do
      {:ok,
       %{
         "mode" => "simulated",
         "network_sources_enabled" => false,
         "guard" => "simulated_for_fixtures_only",
         "sources" => [%{"id" => "fixtures", "name" => "Vagas fictícias locais"}]
       }}
    end
  end
end
