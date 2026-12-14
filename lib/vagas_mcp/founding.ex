defmodule VagasMcp.Founding do
  @moduledoc false

  @title ~r/\b(?:founding|first|second)\s+(?:(?:senior|staff|software|product|platform|ai|applied|full[ -]?stack|back[ -]?end|front[ -]?end)\s+){0,4}engineer\b/iu
  @hire ~r/\b(?:you(?:\s+will|['’]ll|['’]d|\s+would)\s+be\s+(?:our|the)|we(?:\s+are|['’]re)\s+(?:hiring|looking for)\s+(?:our|the))\s+(first|second)\s+(?:(?:software\s+)?engineer|engineering\s+hire)(?=[.!?](?:\s|$)|\s*$)/iu

  def title?(title), do: Regex.match?(@title, title)

  # Report what the ad says, not a verified headcount. Past experience as a
  # founding engineer is not evidence that the opening itself is an early hire.
  def signal(title, description) do
    claims =
      for [_, order] <- Regex.scan(@hire, description || ""),
          uniq: true,
          do: String.downcase(order)

    case claims do
      ["first"] -> :ad_says_first
      ["second"] -> :ad_says_second
      _ -> if title?(title), do: :title_only
    end
  end
end
