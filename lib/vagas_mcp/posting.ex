defmodule VagasMcp.Posting do
  @moduledoc false

  @enforce_keys [:id, :source, :source_id, :title, :company, :location, :modality, :role, :url]
  defstruct @enforce_keys ++
              [
                :published_at,
                :publication_basis,
                :updated_at,
                :checked_at,
                :status_evidence,
                :description,
                region: :unknown,
                status: :unconfirmed,
                required: [],
                preferred: [],
                ambiguous: []
              ]

  def identity(posting), do: {posting.source, posting.source_id}

  def public(posting) do
    %{
      "id" => posting.id,
      "title" => posting.title,
      "company" => posting.company,
      "location" => posting.location,
      "modality" => label(posting.modality),
      "role" => label(posting.role),
      "brazil_eligibility" => label(posting.region),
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

  def detail(posting) do
    public(posting)
    |> Map.put("description", posting.description)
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
