defmodule VagasMcp.Posting do
  @moduledoc false
  alias VagasMcp.{Founding, Roles}

  @enforce_keys [:id, :source, :source_id, :title, :company, :location, :modality, :role, :url]
  defstruct @enforce_keys ++
              [
                :published_at,
                :publication_basis,
                :updated_at,
                :checked_at,
                :status_evidence,
                :description,
                :triage_evidence,
                :location_issue,
                :location_claims,
                region: :unknown,
                status: :unconfirmed,
                required: [],
                preferred: [],
                ambiguous: []
              ]

  def identity(posting), do: {posting.source, posting.source_id}
  def founding_signal(%{triage_evidence: %{founding: signal}}), do: signal
  def founding_signal(posting), do: Founding.signal(posting.title, posting.description)

  def description_checked?(posting),
    do: is_binary(posting.description) or is_map(posting.triage_evidence)

  def ambitious?(posting) do
    not is_nil(founding_signal(posting)) or
      Regex.match?(
        ~r/\b(?:senior|s[eê]nior|sr\.?|staff|principal|lead|especialista)\b/iu,
        posting.title
      )
  end

  def location_issue(%{location_issue: issue}) when not is_nil(issue), do: issue

  def location_issue(%{modality: :remote, region: :eligible, description: nil, source: source})
      when source in ["greenhouse", "ashby"],
      do: :detail_unchecked

  def location_issue(%{modality: :remote, region: :unknown}), do: :remote_region_unverified
  def location_issue(%{modality: :unknown, region: :unknown}), do: :modality_unverified
  def location_issue(_), do: nil

  def public(posting) do
    %{
      "id" => posting.id,
      "title" => posting.title,
      "company" => posting.company,
      "location" => posting.location,
      "modality" => label(posting.modality),
      "role" => label(posting.role),
      "backend_evidence" => Roles.evidence(posting, "backend"),
      "founding_signal" => label(founding_signal(posting)),
      "brazil_eligibility" =>
        if(location_issue(posting) && posting.region == :eligible,
          do: "unknown",
          else: label(posting.region)
        ),
      "location_issue" => label(location_issue(posting)),
      "location_claims" => posting.location_claims,
      "source" => posting.source,
      "url" => posting.url,
      "publication" => %{
        "date" => iso8601(posting.published_at),
        "basis" => label(posting.publication_basis)
      },
      "availability" => %{
        "status" => label(posting.status),
        "checked_at" => iso8601(posting.checked_at),
        "evidence" => posting.status_evidence
      }
    }
  end

  def detail(posting, options \\ []) do
    public(posting)
    |> Map.put(
      "description",
      if(Keyword.get(options, :include_description, true), do: posting.description)
    )
    |> Map.put("requirements", %{
      "required" => Enum.map(posting.required, &elem(&1, 1)),
      "preferred" => Enum.map(posting.preferred, &elem(&1, 1)),
      "ambiguous" => posting.ambiguous
    })
  end

  defp iso8601(%DateTime{} = date), do: DateTime.to_iso8601(date)
  defp iso8601(%Date{} = date), do: Date.to_iso8601(date)
  defp iso8601(nil), do: nil

  defp label(nil), do: nil
  defp label(value), do: Atom.to_string(value)
end
