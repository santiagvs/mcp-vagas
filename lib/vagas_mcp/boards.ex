defmodule VagasMcp.Boards do
  @moduledoc false

  # Candidate boards are opt-in; adding a token here does not activate it.
  @max_boards_per_refresh 8
  @boards %{
    greenhouse: %{
      "vtex" => "VTEX",
      "quintoandar" => "Grupo QuintoAndar",
      "wikimedia" => "Wikimedia Foundation",
      "ebanx" => "EBANX",
      "c6bank" => "C6 Bank",
      "inter" => "Inter",
      "xpinc" => "XP Inc.",
      "arcoeducacao" => "Arco Educação / Arcotech",
      "canonical" => "Canonical",
      "sezzle" => "Sezzle",
      "stone" => "Stone"
    },
    ashby: %{
      "canals" => "Canals",
      "nubank" => "Nu / Nubank",
      "alternativepayments" => "Alternative Payments",
      "ascertain" => "Ascertain",
      "infisical" => "Infisical",
      "reacher" => "Reacher",
      "savvy" => "Savvy Wealth",
      "supabase" => "Supabase",
      "careers.mural" => "Mural",
      "sardine" => "Sardine"
    }
  }

  def host(:greenhouse), do: "boards-api.greenhouse.io"
  def host(:ashby), do: "api.ashbyhq.com"

  def configured(greenhouse_tokens, ashby_tokens) do
    with {:ok, greenhouse} <- select(:greenhouse, greenhouse_tokens),
         {:ok, ashby} <- select(:ashby, ashby_tokens),
         count <- length(greenhouse) + length(ashby),
         true <- count in 1..@max_boards_per_refresh do
      {:ok,
       Map.new(
         for {provider, boards} <- [greenhouse: greenhouse, ashby: ashby],
             boards != [],
             do: {provider, boards}
       )}
    else
      _ -> {:error, :invalid_config}
    end
  end

  def select(provider, value) do
    available = Map.fetch!(@boards, provider)
    tokens = if value in [nil, ""], do: [], else: String.split(value, ",")

    if Enum.uniq(tokens) == tokens and Enum.all?(tokens, &Map.has_key?(available, &1)) do
      {:ok, Enum.map(tokens, &{&1, Map.fetch!(available, &1)})}
    else
      {:error, :invalid_config}
    end
  end

  def url(:greenhouse, board), do: "https://#{host(:greenhouse)}/v1/boards/#{board}/jobs"
  def url(:ashby, board), do: "https://#{host(:ashby)}/posting-api/job-board/#{board}"

  def allowed_url?(url) do
    Enum.any?(@boards.greenhouse, fn {board, _company} ->
      base = url(:greenhouse, board)

      case url do
        ^base ->
          true

        <<^base::binary-size(byte_size(^base)), "/", id::binary>> ->
          Regex.match?(~r/\A[1-9][0-9]{0,14}\z/, id)

        _ ->
          false
      end
    end) or Enum.any?(@boards.ashby, fn {board, _company} -> url == url(:ashby, board) end)
  end
end
