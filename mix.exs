defmodule VagasMcp.MixProject do
  use Mix.Project

  def project do
    [
      app: :vagas_mcp,
      version: "0.1.0",
      elixir: "~> 1.20.0",
      hex: [cooldown: "7d"],
      deps: [{:snodo, "0.5.0"}]
    ]
  end

  def application, do: [extra_applications: [:inets]]
end
