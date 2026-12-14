defmodule VagasMcp.Sources.Ashby do
  @moduledoc false
  alias VagasMcp.{Boards, Posting, Roles}
  alias VagasMcp.Sources.{Batch, Fields}

  @uuid ~r/\A[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\z/

  def load(boards, now, get, clean, intent \\ []) do
    role = intent[:role]

    boards
    |> Enum.reduce(Batch.empty(), fn board, state ->
      next = list(board, state, now, get, clean, role)
      if checkpoint = intent[:checkpoint], do: checkpoint.(ordered(next))
      next
    end)
    |> ordered()
  end

  defp ordered(state), do: %{state | sources: Enum.reverse(state.sources)}

  defp list({board, company}, %{stopped: true} = state, _, _, _, _) do
    Batch.report(state, :ashby, board, company, "paused")
  end

  defp list({board, company}, state, now, get, clean, role) do
    case get.(Boards.url(:ashby, board)) do
      {:ok, %{"apiVersion" => "1", "jobs" => jobs}} when is_list(jobs) ->
        listed = Enum.filter(jobs, &match?(%{"isListed" => true}, &1))

        {candidates, counts} =
          listed
          |> Enum.sort_by(&publication_order/1)
          |> Batch.scan(&normalize(&1, board, company, now, clean), fn {posting, _} ->
            priority = date_priority(posting.published_at, now)

            {priority == 3, Roles.title_priority(posting, role), priority,
             Fields.priority(posting)}
          end)

        {postings, rejected, exhausted?} = enrich_candidates(candidates, clean)
        limited = counts["scan_limited"] or exhausted?

        counts =
          Map.merge(counts, %{
            "rows_received" => length(jobs),
            "listed_rows" => length(listed),
            "normalized" => length(postings),
            "out_of_scope" => Batch.out_of_scope(counts["excluded_in_adapter"]),
            "scan_limited" => limited,
            "detail_priority_role" => role,
            "refresh_budget_exhausted" => counts["refresh_budget_exhausted"] or exhausted?,
            "descriptions_rejected" => rejected,
            "candidates_not_enriched" => length(candidates) - length(postings) - rejected
          })

        %{state | postings: postings ++ state.postings, blocked: state.blocked + rejected}
        |> Batch.apply_scan(counts)
        |> Batch.report(:ashby, board, company, "listed", counts)

      {:error, reason} ->
        Batch.report_error(state, :ashby, board, company, reason, now)

      _ ->
        Batch.report(state, :ashby, board, company, "invalid_response")
    end
  end

  defp enrich_candidates(candidates, clean) do
    Enum.reduce_while(candidates, {[], 0, false}, fn {posting, job}, {items, rejected, false} ->
      case description(job, clean) do
        {:ok, description} ->
          posting = Fields.refine_place(posting, description)
          requirements = Fields.requirements(description, posting)

          enriched = %{
            posting
            | description: description,
              required: requirements.required,
              preferred: requirements.preferred,
              ambiguous: requirements.ambiguous
          }

          {:cont, {[enriched | items], rejected, false}}

        {:error, :refresh_budget} ->
          {:halt, {items, rejected, true}}

        {:error, _} ->
          {:cont, {items, rejected + 1, false}}
      end
    end)
  end

  defp normalize(
         %{"isListed" => true, "title" => title, "location" => location, "jobUrl" => url} = job,
         board,
         company,
         now,
         clean
       ) do
    with {:ok, id} <- job_id(url, board),
         {:ok, [title | locations]} <-
           Fields.safe_fields([title, location | extra_locations(job)], clean),
         location = locations |> Enum.uniq() |> Enum.join("; "),
         {:ok, role, {modality, region}} <-
           Fields.classify(title, location, workplace(job["workplaceType"])) do
      published_at = Fields.date(job["publishedAt"])

      posting = %Posting{
        id: "ashby-#{board}-#{id}",
        source: "ashby",
        source_id: "#{board}/#{id}",
        title: title,
        company: company,
        location: location,
        modality: modality,
        region: region,
        role: role,
        url: "https://jobs.ashbyhq.com/#{board}/#{id}",
        published_at: published_at,
        publication_basis: if(published_at, do: :original_last),
        checked_at: now,
        status: :listed_original,
        status_evidence: "Marcada como listada pelo board oficial na hora da consulta."
      }

      {:ok, {posting, job}}
    end
  end

  defp normalize(_, _, _, _, _), do: {:error, :invalid_fields}

  defp job_id(url, board) when is_binary(url) and byte_size(url) <= 160 do
    with ["https:", "", "jobs.ashbyhq.com", slug, id] <- String.split(url, "/"),
         true <- String.downcase(slug, :ascii) == board,
         true <- Regex.match?(@uuid, id) do
      {:ok, id}
    else
      _ -> {:error, :invalid_fields}
    end
  end

  defp job_id(_, _), do: {:error, :invalid_fields}

  defp extra_locations(job) do
    primary =
      case job["address"] do
        %{"postalAddress" => %{"addressCountry" => country}} -> [country]
        _ -> []
      end

    secondary =
      case job["secondaryLocations"] do
        entries when is_list(entries) ->
          entries
          |> Enum.take(12)
          |> Enum.flat_map(fn
            %{"location" => text, "address" => %{"addressCountry" => country}} -> [text, country]
            %{"location" => text} -> [text]
            _ -> []
          end)

        _ ->
          []
      end

    (primary ++ secondary) |> Enum.reject(&(&1 in [nil, ""])) |> Enum.uniq()
  end

  defp workplace("Remote"), do: :remote
  defp workplace("Hybrid"), do: :hybrid
  defp workplace("OnSite"), do: :onsite
  defp workplace(_), do: :unknown

  # Prefer HTML so the guard can evaluate hidden content before stripping it.
  defp description(%{"descriptionHtml" => html}, clean) when html not in [nil, ""],
    do: Fields.description(html, :html, clean)

  defp description(job, clean), do: Fields.description(job["descriptionPlain"], :text, clean)

  defp date_priority(nil, _now), do: 2

  defp date_priority(date, now) do
    case DateTime.diff(now, date, :microsecond) do
      age when age >= 0 and age <= 7 * 86_400_000_000 -> 0
      age when age >= 0 and age <= 30 * 86_400_000_000 -> 1
      _ -> 3
    end
  end

  defp publication_order(job) do
    case Fields.date(job["publishedAt"]) do
      %DateTime{} = published_at -> -DateTime.to_unix(published_at)
      _ -> 0
    end
  end
end
