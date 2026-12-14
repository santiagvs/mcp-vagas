defmodule VagasMcp.Roles do
  @moduledoc false

  @backend_title ~r/\b(?:back[ -]?end|server[ -]side)\b/iu
  @actions ~S"build|design|develop|implement|maintain|own|operate|scale|desenvolver|implementar|projetar|manter|operar|escalar"
  @qualifiers ~S"our|the|new|core|internal|secure|scalable|distributed|production|rest(?:ful)?|graphql|http|backend|high[ -]performance|noss[oa]s?|nov[oa]s?"
  @backend_duty ~r/(?:\A|[\n.!?][ \t]*)[ \t]*(?:[-–•*][ \t]*)?(?:you(?:[ \t]+will|['’]ll)[ \t]+|voc[eê][ \t]+(?:vai|ir[aá])[ \t]+)?(?:#{@actions})\b(?:[, \t]+(?:(?:and|e)[ \t]+)?(?:#{@actions})\b){0,3}[ \t]+(?:(?:#{@qualifiers})[ \t]+){0,4}(?:apis?|microservi[cç]os?|microservices?|(?:back[ -]?end|server[ -]side)[ \t]+(?:services?|systems?)|servi[cç]os?[ \t]+(?:de[ \t]+)?back[ -]?end)\b/iu
  @backend_adjacent [:software_engineer, :full_stack]

  def backend_title?(title), do: Regex.match?(@backend_title, title)

  def evidence(%{triage_evidence: %{backend: evidence}}, "backend"), do: evidence

  def evidence(posting, role) do
    case {role, title_priority(posting, role)} do
      {_, 0} -> "title"
      {"backend", 1} -> if backend_responsibility?(posting.description), do: "description"
      _ -> nil
    end
  end

  # 0: explicit title; 1: adjacent role whose description may establish fit;
  # 2: no evidence that warrants spending a detail request for this search.
  def title_priority(_posting, nil), do: 0

  def title_priority(posting, role) do
    cond do
      Atom.to_string(posting.role) == role ->
        0

      role == "backend" and posting.role in @backend_adjacent and backend_title?(posting.title) ->
        0

      role == "backend" and posting.role in @backend_adjacent ->
        1

      true ->
        2
    end
  end

  defp backend_responsibility?(text) when is_binary(text), do: Regex.match?(@backend_duty, text)
  defp backend_responsibility?(_), do: false
end
