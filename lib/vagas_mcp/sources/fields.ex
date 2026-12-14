defmodule VagasMcp.Sources.Fields do
  @moduledoc false
  alias VagasMcp.{Founding, Roles}

  @readable ~r/\A[^\p{C}<>\r\n]+\z/u
  @brazil ~r/\b(?:brazil|brasil|curitiba)\b/iu
  @open_region ~r/\b(?:latam|latin america|am[eé]rica latina|americas|amer|worldwide|anywhere)\b/iu
  @excluded ~r/\b(?:(?:excluding|except)\s+(?:brazil|brasil)|(?:brazil|brasil)\s+excluded|excluindo (?:o )?brasil)\b/iu
  @other_country ~r/\b(?:united states|u\.s\.|us only|usa|eua|canada|argentina|mexico|m[eé]xico|chile|colombia|per[uú]|spain|germany|ireland|united kingdom|uk only|portugal|europe|emea|apac|singapore|australia|india)\b/iu
  @remote ~r/\b(?:remote(?:-first)?|remot[oa]|home[ -](?:based|office))\b/iu
  @hybrid ~r/\b(?:hybrid|h[ií]brid[oa])\b/iu
  @onsite ~r/\b(?:on[ -]?site|presencial)\b/iu
  @curitiba ~r/\bcuritiba\b/iu
  @known_br_city ~r/\b(?:curitiba|s[aã]o paulo|rio de janeiro|belo horizonte|florian[oó]polis|recife|porto alegre|campinas|bras[ií]lia)\b/iu
  @remote_first ~r/\bremote[- ]first\b/iu
  @full_remote ~r/\b(?:fully remote|work from anywhere in (?:brazil|brasil)|work from home and (?:can )?live anywhere in (?:brazil|brasil)|100\s*%\s*(?:remote|remot[oa]|home[ -]office)|(?:trabalhar|morar) (?:de |em )?qualquer lugar do brasil)\b/iu
  @body_mode ~r/(?:\A|\n)\s*(?:work arrangement|work model|work type|work mode|local(?:iza[cç][aã]o)?|location|modalidade|modelo de trabalho|regime de trabalho)\s*:\s*([^\n]{1,150})/iu
  @direct_mode ~r/\b(?:this (?:is an?|role is)|regime|modalidade|modelo de trabalho)\s+(hybrid|on[- ]site|h[ií]brid[oa]|presencial)\b/iu
  @br_remote ~r/\b(?:remote(?:ly)?\s*(?:[-–:(,]\s*|from\s+|in\s+)(?:brazil|brasil)|remot[oa](?:mente)?\s*(?:[-–:(,]\s*|n[oa]\s+|d[oa]\s+)(?:brazil|brasil))\b/iu
  @attendance ~r/\b(?:(?:office|in[- ]office|on[- ]site|escrit[oó]rio|presencial(?:mente)?)\b[^.\n]{0,90}\b(?:required|mandatory|per week|per month|each week|a week|a month|por semana|por m[eê]s|obrigat[oó]ri[oa])|(?:required to|must|obrigat[oó]ri[oa]|dever[aá])\b[^.\n]{0,90}\b(?:attend|work from|ir ao|comparecer|in[- ]office|on[- ]site)\b[^.\n]{0,65}\b(?:office|on[- ]site|escrit[oó]rio|presencial(?:mente)?)|(?:days? (?:per|a) week|dias? por semana|vez(?:es)? por semana)\b[^.\n]{0,55}\b(?:office|on[- ]site|escrit[oó]rio|presencial(?:mente)?))\b/iu
  @optional_attendance ~r/\b(?:not required|no mandatory|no (?:required |regular )?office attendance|optional|op[cç][aã]o de|opcional|option of|sem (?:presen[çc]a|frequ[eê]ncia|obrigatoriedade))\b/iu
  @restricted_base ~r/\b(?:must (?:live|reside|be based) in|only (?:in|from)|(?:deve|dever[aá]) (?:morar|residir) em|(?:apenas|somente) (?:em|nas? cidades))\b/iu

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
      Regex.match?(@excluded, text) ->
        {mode, :excluded}

      mode in [:hybrid, :onsite] ->
        {mode, if(Regex.match?(@known_br_city, location), do: :unknown, else: :excluded)}

      mode == :remote ->
        {mode, remote_region(text)}

      brazil?(text) or Regex.match?(@open_region, text) or Regex.match?(@known_br_city, text) or
          Regex.match?(@remote_first, text) ->
        {:unknown, :unknown}

      true ->
        {:unknown, :excluded}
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
  def priority(%{modality: :remote, region: :unknown}), do: 2
  def priority(%{modality: :unknown}), do: 3
  def priority(%{location: location}), do: if(curitiba?(location), do: 1, else: 3)

  defp modality(text) do
    cond do
      Regex.match?(@hybrid, text) -> :hybrid
      Regex.match?(@onsite, text) -> :onsite
      Regex.match?(@remote, Regex.replace(@remote_first, text, "")) -> :remote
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
    explicit_scope =
      Regex.scan(@body_mode, description, capture: :all_but_first) |> List.flatten()

    scope = Enum.join(explicit_scope, " ")
    body_modes = Enum.map(explicit_scope, &modality/1)

    body_remote =
      :remote in body_modes or Regex.match?(@full_remote, description) or
        Regex.match?(@br_remote, description)

    body_local =
      Enum.find(body_modes, &(&1 in [:hybrid, :onsite])) ||
        case Regex.run(@direct_mode, description, capture: :all_but_first) do
          [mode] -> modality(mode)
          _ -> nil
        end

    clauses = String.split(description, ~r/[.;\n]+|\b(?:but|however|mas|por[eé]m)\b/iu)

    attendance =
      Enum.any?(
        clauses,
        &(Regex.match?(@attendance, &1) and not Regex.match?(@optional_attendance, &1))
      )

    # A city-only header outside Curitiba is not a statement of nationwide
    # remote hiring, even if the description mentions home office.
    city_only =
      posting.modality == :unknown and Regex.match?(@known_br_city, posting.location) and
        not curitiba?(posting.location)

    remote_scope = scope <> " " <> posting.location

    br_remote =
      body_remote and
        (brazil?(remote_scope) or Regex.match?(@br_remote, description) or
           Regex.match?(
             ~r/\b(?:anywhere in (?:brazil|brasil)|qualquer lugar do brasil)\b/iu,
             description
           ))

    cond do
      Regex.match?(@excluded, description) ->
        if posting.region == :eligible,
          do: location_review(posting, :header_body_conflict, :brazil_excluded),
          else: %{posting | region: :excluded}

      (posting.modality == :remote or body_remote) and
          Enum.any?(
            clauses,
            &(Regex.match?(@restricted_base, &1) and not brazil?(&1) and
                  Regex.match?(@other_country, &1))
          ) ->
        location_review(posting, :header_body_conflict, :foreign_base_required)

      (body_remote and (body_local != nil or posting.modality in [:hybrid, :onsite] or city_only)) or
        (posting.modality == :remote and body_local != nil) or
          (posting.region == :eligible and :remote in body_modes and not brazil?(scope) and
             Regex.match?(@other_country, scope) and not Regex.match?(@open_region, scope)) ->
        location_review(
          posting,
          :header_body_conflict,
          body_local || if(body_remote, do: :remote)
        )

      attendance and (posting.modality == :remote or body_remote) ->
        location_review(posting, :required_office_attendance, :office_attendance)

      body_local && (curitiba?(scope) or curitiba?(posting.location)) &&
          (Regex.match?(@known_br_city, Regex.replace(@curitiba, scope, "")) or
             Regex.match?(@other_country, scope) or city_only) ->
        location_review(posting, :location_scope_unverified, body_local)

      body_local ->
        {mode, region} = place(posting.title, posting.location <> " " <> scope, body_local)

        claims =
          if curitiba?(scope),
            do: %{"body_city" => "Curitiba", "body_signal" => Atom.to_string(body_local)}

        %{posting | modality: mode, region: region, location_claims: claims}

      (posting.modality == :remote or body_remote) and Regex.match?(@restricted_base, description) and
        Regex.match?(@known_br_city, description) and not curitiba?(description) ->
        location_review(posting, :location_scope_unverified)

      br_remote ->
        %{posting | modality: :remote, region: :eligible}

      body_remote and posting.modality == :unknown ->
        %{posting | modality: :remote, region: :unknown}

      true ->
        posting
    end
  end

  def refine_place(posting, _), do: posting

  defp location_review(posting, issue, body \\ nil) do
    claims = %{
      "header_modality" => Atom.to_string(posting.modality),
      "body_signal" => body && Atom.to_string(body)
    }

    %{
      posting
      | modality: :unknown,
        region: :unknown,
        location_issue: issue,
        location_claims: claims
    }
  end

  def plain_field?(value) when is_binary(value),
    do:
      byte_size(value) <= 256 and String.valid?(value) and Regex.match?(@readable, value) and
        not link?(value)

  def plain_field?(_), do: false

  def safe_fields(fields, clean) do
    if Enum.all?(fields, &plain_field?/1) do
      with {:ok, text} <- clean.(:text, Enum.join(fields, "\n")),
           values <- String.split(text, "\n"),
           true <- length(values) == length(fields) and Enum.all?(values, &plain_field?/1) do
        {:ok, values}
      else
        {:error, why} = limited when why in [:refresh_budget, :detail_time_reserved] -> limited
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

  defp location_notes(%{location_issue: :header_body_conflict}),
    do: ["Cabeçalho e descrição trazem sinais conflitantes de modalidade ou localização."]

  defp location_notes(%{location_issue: :required_office_attendance}),
    do: ["O anúncio indica frequência obrigatória em escritório; confirme o endereço."]

  defp location_notes(%{modality: :unknown}), do: ["Modalidade não confirmada."]
  defp location_notes(%{modality: :remote, region: :unknown}), do: ["Brasil não confirmado."]
  defp location_notes(_), do: []
end
