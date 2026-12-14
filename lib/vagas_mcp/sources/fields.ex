defmodule VagasMcp.Sources.Fields do
  @moduledoc false
  alias VagasMcp.{Founding, Roles}

  @readable ~r/\A[^\p{C}<>\r\n]+\z/u
  @brazil ~r/\b(?:brazil|brasil|curitiba)\b/iu
  @open_region ~r/\b(?:latam|latin america|am[eé]rica latina|americas|amer|worldwide|anywhere)\b/iu
  @excluded ~r/\b(?:(?:excluding|except)\s+(?:brazil|brasil)|(?:brazil|brasil)\s+excluded|excluindo (?:o )?brasil)\b/iu
  @other_country ~r/\b(?:united states|u\.s\.|us only|usa|canada|argentina|mexico|m[eé]xico|chile|colombia|per[uú]|spain|germany|ireland|united kingdom|uk only|portugal|europe|emea|apac|singapore|australia|india)\b/iu
  @remote ~r/\b(?:remote(?:-first)?|remot[oa]|home[ -]based)\b/iu
  @hybrid ~r/\b(?:hybrid|h[ií]brid[oa])\b/iu
  @onsite ~r/\b(?:on[ -]?site|presencial)\b/iu
  @curitiba ~r/\bcuritiba\b/iu

  def role(title) do
    cond do
      Regex.match?(
        ~r/\b(?:engineering manager|gerente de engenharia|director|vice president|head of|quality assurance|qa engineer|software (?:test|quality) engineer|test automation engineer)\b/iu,
        title
      ) ->
        nil

      Regex.match?(~r/\bfull[ -]?stack\b/iu, title) ->
        :full_stack

      Regex.match?(~r/\b(?:product engineer|engenheir[oa] de produto)\b/iu, title) ->
        :product_engineer

      Roles.backend_title?(title) or
          Regex.match?(~r/(?:\.net\b|(?<!\w)c\#(?!\w))/iu, title) ->
        :backend

      Regex.match?(
        ~r/\b(?:software (?:engineer|developer|development engineer)|engenheir[oa](?:\([oa]\))? de software|desenvolvedor(?:a|\(a\))? de (?:software|sistemas))\b/iu,
        title
      ) or Founding.title?(title) ->
        :software_engineer

      true ->
        nil
    end
  end

  def place(title, location, declared_mode \\ :unknown) do
    text = title <> " " <> location
    mode = if declared_mode == :unknown, do: modality(text), else: declared_mode

    cond do
      Regex.match?(@excluded, text) -> {mode, :excluded}
      mode in [:hybrid, :onsite] -> {mode, if(curitiba?(location), do: :unknown, else: :excluded)}
      mode == :remote -> {mode, remote_region(text)}
      brazil?(text) or Regex.match?(@open_region, text) -> {:unknown, :unknown}
      true -> {:unknown, :excluded}
    end
  end

  def classify(title, location, declared_mode \\ :unknown) do
    with role when not is_nil(role) <- role(title),
         {_, region} = place when region != :excluded <- place(title, location, declared_mode) do
      {:ok, role, place}
    else
      nil -> {:skip, "role"}
      _ -> {:skip, "location"}
    end
  end

  def priority(%{modality: :remote, region: :eligible}), do: 0
  def priority(%{modality: :remote, region: :unknown}), do: 1
  def priority(%{modality: :unknown}), do: 3
  def priority(_posting), do: 2

  defp modality(text) do
    cond do
      Regex.match?(@hybrid, text) -> :hybrid
      Regex.match?(@onsite, text) -> :onsite
      Regex.match?(@remote, text) -> :remote
      true -> :unknown
    end
  end

  defp remote_region(text) do
    cond do
      brazil?(text) -> :eligible
      Regex.match?(@open_region, text) -> :unknown
      Regex.match?(@other_country, text) -> :excluded
      true -> :unknown
    end
  end

  def brazil?(text), do: Regex.match?(@brazil, text)
  def curitiba?(text), do: Regex.match?(@curitiba, text)

  def refine_place(posting, description) when is_binary(description) do
    labelled_scope =
      ~r/(?:\A|\n)\s*(?:work arrangement|work model|work type|work mode|local(?:iza[cç][aã]o)?|location|modalidade|modelo de trabalho|regime de trabalho)\s*:\s*([^\n]{1,150})/iu

    explicit_scope =
      Regex.scan(labelled_scope, description, capture: :all_but_first) |> List.flatten()

    scope = Enum.join(explicit_scope, " ")

    explicit_br_remote =
      ~r/\b(?:(?:work|live) (?:from )?anywhere in (?:brazil|brasil)|(?:trabalhar|morar) (?:de |em )?qualquer lugar do brasil|remote\s*[-–(]\s*brazil)\b/iu

    cond do
      Regex.match?(@excluded, description) ->
        %{posting | region: :excluded}

      modality(scope) in [:hybrid, :onsite] ->
        {mode, region} = place(posting.title, posting.location, modality(scope))
        %{posting | modality: mode, region: region}

      posting.modality in [:unknown, :remote] and posting.region == :unknown and
          ((Regex.match?(@remote, scope) and brazil?(scope <> " " <> posting.location)) or
             (Regex.match?(@remote, description) and Regex.match?(explicit_br_remote, description) and
                not Regex.match?(@hybrid, description) and not Regex.match?(@onsite, description))) ->
        %{posting | modality: :remote, region: :eligible}

      true ->
        posting
    end
  end

  def refine_place(posting, _), do: posting

  defp plain?(value) when is_binary(value),
    do: byte_size(value) <= 256 and Regex.match?(@readable, value) and not link?(value)

  defp plain?(_), do: false

  def safe_fields(fields, clean) do
    if Enum.all?(fields, &plain?/1) do
      with {:ok, text} <- clean.(:text, Enum.join(fields, "\n")),
           values <- String.split(text, "\n"),
           true <- length(values) == length(fields) and Enum.all?(values, &plain?/1) do
        {:ok, values}
      else
        {:error, :refresh_budget} = limited -> limited
        _ -> {:error, :guard_rejected}
      end
    else
      {:error, :invalid_fields}
    end
  end

  def description(value, _mode, _clean) when value in [nil, ""], do: {:ok, nil}
  def description(value, mode, clean) when is_binary(value), do: clean.(mode, value)
  def description(_, _, _), do: {:error, :invalid_description}

  def requirements(nil, posting),
    do: %{
      required: [],
      preferred: [],
      ambiguous: location_notes(posting) ++ ["Descrição indisponível."]
    }

  def requirements(text, posting) do
    {required, preferred, _section} =
      text
      |> String.split("\n", trim: true)
      |> Enum.reduce({[], [], nil}, fn line, {required, preferred, section} ->
        line = String.trim(line)
        heading = String.trim_trailing(line, ":")

        cond do
          Regex.match?(
            ~r/\A(?:required(?: qualifications| skills)?|minimum qualifications|must have|must-have|requisitos obrigat[oó]rios)\z/iu,
            heading
          ) ->
            {required, preferred, :required}

          Regex.match?(
            ~r/\A(?:preferred(?: qualifications| skills)?|nice to have|diferenciais|requisitos desej[aá]veis)\z/iu,
            heading
          ) ->
            {required, preferred, :preferred}

          String.ends_with?(line, ":") ->
            {required, preferred, nil}

          byte_size(line) > 500 or link?(line) ->
            {required, preferred, section}

          section == :required and length(required) < 10 ->
            {[{length(required), line} | required], preferred, section}

          section == :preferred and length(preferred) < 10 ->
            {required, [{length(preferred), line} | preferred], section}

          true ->
            {required, preferred, section}
        end
      end)

    ambiguous =
      if required == [] and preferred == [],
        do: ["A descrição não separa requisitos em seções explícitas."],
        else: []

    %{
      required: Enum.reverse(required),
      preferred: Enum.reverse(preferred),
      ambiguous: location_notes(posting) ++ ambiguous
    }
  end

  def date(value) when is_binary(value) and byte_size(value) <= 64 do
    case DateTime.from_iso8601(value) do
      {:ok, datetime, _offset} -> datetime
      _ -> nil
    end
  end

  def date(_), do: nil

  defp link?(text), do: Regex.match?(~r{https?://|www\.|\]\s*\(}iu, text)
  defp location_notes(%{modality: :unknown}), do: ["Modalidade não confirmada."]
  defp location_notes(%{modality: :remote, region: :unknown}), do: ["Brasil não confirmado."]
  defp location_notes(_), do: []
end
