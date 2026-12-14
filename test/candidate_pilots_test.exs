defmodule VagasMcp.CandidatePilotsTest do
  use ExUnit.Case, async: true

  alias VagasMcp.{Boards, Live}

  @now ~U[2026-12-13 12:00:00Z]
  @recent "2026-12-12T12:00:00Z"
  @uuid "a0000000-0000-4000-8000-000000000001"

  defmodule Guard do
    def available?("fixture"), do: true
    def clean("fixture", _, text), do: {:ok, text}
  end

  defp start_live(boards, responses) do
    self = self()

    get = fn url ->
      send(self, {:get, url})
      Map.fetch!(responses, url)
    end

    {:ok, pid} =
      GenServer.start_link(Live, {{:ok, boards, "fixture"}, get, Guard, fn -> @now end})

    pid
  end

  defp listing(rows), do: {:ok, %{"jobs" => rows}}

  defp row(id, title, location \\ "Home Office Brasil") do
    %{
      "id" => id,
      "title" => title,
      "location" => %{"name" => location},
      "updated_at" => DateTime.to_iso8601(@now)
    }
  end

  defp detail(id, date, description),
    do: {:ok, %{"id" => id, "first_published" => date, "content" => description}}

  defp calls do
    receive do
      {:get, url} -> [url | calls()]
    after
      0 -> []
    end
  end

  test "founding refresh checks explicit titles across boards and keeps a generic detail slot" do
    stone = Boards.url(:greenhouse, "stone")
    inter = Boards.url(:greenhouse, "inter")
    # More than the per-board candidate limit of explicit titles: the
    # generic candidate must survive both the scan shortlist and detail quota.
    explicit = for id <- 11..42, do: row(id, "Founding Backend Engineer")
    generic = row(1, "Software Engineer")
    second_board = row(4, "Founding Backend Engineer")

    responses =
      Map.new(explicit, fn %{"id" => id} ->
        {"#{stone}/#{id}", detail(id, @recent, "You will build APIs.")}
      end)
      |> Map.merge(%{
        stone => listing([generic | explicit]),
        inter => listing([second_board]),
        (stone <> "/1") =>
          detail(1, @recent, "You will be our second engineering hire. You will build APIs."),
        (inter <> "/4") => detail(4, @recent, "You will build APIs.")
      })

    boards = %{greenhouse: [{"stone", "Stone"}, {"inter", "Inter"}]}
    pid = start_live(boards, responses)

    assert {:ok, result} = Live.search(%{"founding_only" => true}, pid)
    assert result["diagnostics"]["details_requested"] == 5
    assert result["coverage_partial"]

    assert Enum.find(result["ambitious"], &(&1["id"] == "gh-stone-1"))["founding_signal"] ==
             "ad_says_second"

    assert Enum.find(result["ambitious"], &(&1["id"] == "gh-inter-4"))["founding_signal"] ==
             "title_only"

    assert [^stone, ^inter, first, second, probe, _, _] = calls()

    assert Enum.any?([first, second], &(&1 == inter <> "/4"))
    assert Enum.any?([first, second], &String.starts_with?(&1, stone <> "/"))

    assert probe == stone <> "/1"

    assert [%{"details_partial" => true, "cache_intent" => intent}, _] = result["sources"]
    assert intent == %{"role" => nil, "founding_only" => true}

    assert {:ok, warm} = Live.search(%{"role" => "backend", "window_days" => 30}, pid)
    assert warm["window_days"] == 30
    assert hd(warm["sources"])["cache_intent"] == intent
    assert calls() == []
  end

  test "ordinary role priority remains in force and a warm founding search does not expand coverage" do
    stone = Boards.url(:greenhouse, "stone")
    explicit = for id <- 1..5, do: row(id, "Backend Engineer")
    generic = row(6, "Software Engineer")

    responses =
      Map.new(explicit, fn %{"id" => id} ->
        {"#{stone}/#{id}", detail(id, @recent, "You own APIs.")}
      end)
      |> Map.put(stone, listing(explicit ++ [generic]))

    pid = start_live(%{greenhouse: [{"stone", "Stone"}]}, responses)
    assert {:ok, result} = Live.search(%{"role" => "backend"}, pid)
    assert length(result["recent"]) == 5
    assert [^stone | details] = calls()
    assert Enum.sort(details) == for(id <- 1..5, do: "#{stone}/#{id}")
    assert {:ok, warm} = Live.search(%{"founding_only" => true, "window_days" => 14}, pid)
    assert warm["recent"] == [] and warm["undated"] == []
    assert hd(warm["sources"])["cache_intent"] == %{"role" => "backend", "founding_only" => false}
    assert hd(warm["sources"])["details_partial"]
    assert calls() == []
  end

  test "geography prioritizes contracted-region evidence over a bare remote label" do
    stone = Boards.url(:greenhouse, "stone")

    rows = [
      row(1, "Backend Engineer", "Remote"),
      row(2, "Backend Engineer", "Híbrido — Curitiba"),
      row(3, "Backend Engineer", "Home Office Brasil")
    ]

    responses =
      Map.new(rows, fn %{"id" => id} -> {"#{stone}/#{id}", detail(id, @recent, "Build APIs.")} end)
      |> Map.put(stone, listing(rows))

    pid = start_live(%{greenhouse: [{"stone", "Stone"}]}, responses)
    assert {:ok, result} = Live.search(%{}, pid)
    assert Enum.map(result["recent"], & &1["id"]) == ["gh-stone-3", "gh-stone-2"]

    assert [%{"id" => "gh-stone-1", "location_issue" => "remote_region_unverified"}] =
             result["location_review"]

    assert calls() == [stone, stone <> "/3", stone <> "/2", stone <> "/1"]
  end

  test "Brazil candidate evidence, duplicate, age and ambiguous locations remain distinct" do
    stone = Boards.url(:greenhouse, "stone")
    # Trinks is deliberately NOT in the outbound allowlist. Only the injected
    # fixture provider can supply this board for this test.
    trinks = Boards.url(:greenhouse, "trinks")
    recent = row(1, "Backend Engineer C# Pleno")

    responses = %{
      stone =>
        listing([
          recent,
          recent,
          row(2, "Software Engineer", "Remote"),
          row(3, "Full Stack Engineer", "Híbrido — Curitiba"),
          row(4, "Backend Engineer")
        ]),
      (stone <> "/1") => detail(1, @recent, "Construir APIs C#."),
      (stone <> "/2") => detail(2, @recent, "Build the product."),
      (stone <> "/3") => detail(3, nil, "Modalidade híbrida; frequência não informada."),
      (stone <> "/4") => detail(4, "2026-11-01T00:00:00Z", "Anúncio editado hoje."),
      trinks => listing([row(6, "Full Stack Engineer C# .NET", "Rio de Janeiro")]),
      (trinks <> "/6") => detail(6, @recent, "Vaga 100% home office.")
    }

    pid = start_live(%{greenhouse: [{"stone", "Stone"}, {"trinks", "Trinks"}]}, responses)
    assert {:ok, result} = Live.search(%{}, pid)
    assert [eligible] = result["recent"]
    assert eligible["id"] == "gh-stone-1" and eligible["brazil_eligibility"] == "eligible"
    assert [review, conflict] = Enum.sort_by(result["location_review"], & &1["id"])
    assert review["id"] == "gh-stone-2" and review["brazil_eligibility"] == "unknown"

    assert %{
             "id" => "gh-trinks-6",
             "location" => "Rio de Janeiro",
             "location_issue" => "header_body_conflict",
             "location_claims" => %{"header_modality" => "unknown", "body_signal" => "remote"}
           } = conflict

    assert [%{"id" => "gh-stone-3", "modality" => "hybrid", "publication" => %{"date" => nil}}] =
             result["undated"]

    assert result["diagnostics"]["duplicates_removed"] == 1
    assert result["diagnostics"]["excluded_in_triage"]["older_than_window"] == 1
    assert length(calls()) == 7
  end

  test "international candidates keep city uncertainty and distinguish 429 from an empty board" do
    mural = Boards.url(:ashby, "careers.mural")
    sardine = Boards.url(:ashby, "sardine")
    stone = Boards.url(:greenhouse, "stone")
    link = "https://jobs.ashbyhq.com/careers.mural/#{@uuid}"
    private_marker = "fixture description that must not leave the live cache"

    job = %{
      "isListed" => true,
      "title" => "Software Engineer (LATAM)",
      "location" => "Mexico City",
      "secondaryLocations" => [%{"location" => "São Paulo"}],
      "workplaceType" => "Remote",
      "jobUrl" => link,
      "publishedAt" => @recent,
      "descriptionPlain" => private_marker
    }

    sardine_job = %{
      job
      | "title" => "Senior Backend Engineer",
        "location" => "Brazil",
        "secondaryLocations" => [%{"location" => "Curitiba"}],
        "jobUrl" => "https://jobs.ashbyhq.com/sardine/#{@uuid}",
        "publishedAt" => nil
    }

    responses = %{
      mural => {:ok, %{"apiVersion" => "1", "jobs" => [job]}},
      sardine => {:ok, %{"apiVersion" => "1", "jobs" => [sardine_job]}},
      stone => {:error, {:rate_limited, "7200"}}
    }

    boards = %{
      greenhouse: [{"stone", "Stone"}],
      ashby: [{"careers.mural", "Mural"}, {"sardine", "Sardine"}]
    }

    pid = start_live(boards, responses)
    id = "ashby-careers.mural-#{@uuid}"
    assert {:error, :not_in_cache} = Live.job(id, pid)
    assert calls() == []
    assert {:ok, result} = Live.search(%{}, pid)
    assert [%{"id" => ^id, "brazil_eligibility" => "unknown"}] = result["location_review"]

    assert [%{"title" => "Senior Backend Engineer", "publication" => %{"date" => nil}}] =
             result["ambitious"]

    assert result["coverage_partial"] and result["source_paused"]

    assert [%{"status" => "rate_limited", "http_status" => 429, "next_refresh_at" => next} | _] =
             result["sources"]

    assert {:ok, datetime, 0} = DateTime.from_iso8601(next)
    assert DateTime.compare(datetime, DateTime.add(@now, 7200)) == :eq

    assert Enum.sort(calls()) == Enum.sort([mural, sardine, stone])

    assert {:ok, %{"id" => ^id, "url" => ^link, "description" => nil} = meta} = Live.job(id, pid)
    assert meta["availability"]["status"] == "listed_original"
    refute JSON.encode!(meta) =~ private_marker
    refute Map.has_key?(meta, "fit")
    assert {:error, :not_in_cache} = Live.job("ashby-careers.mural-unknown", pid)
    assert calls() == []

    empty = start_live(%{greenhouse: [{"stone", "Stone"}]}, %{stone => listing([])})

    assert {:ok,
            %{
              "coverage_partial" => false,
              "sources" => [%{"status" => "listed", "rows_received" => 0}]
            }} =
             Live.search(%{}, empty)

    assert calls() == [stone]
  end

  test "remote scope and office evidence are guard-checked without treating remote-first as remote" do
    base = Boards.url(:ashby, "careers.mural")

    jobs =
      for {suffix, title, location, workplace, body} <- [
            {"1", "Backend Engineer", "Brazil", "Remote",
             "Fully remote. Optional access to our São Paulo office twice a week."},
            {"2", "Backend Engineer", "Brazil", "Remote",
             "This is fully remote. You must attend our São Paulo office twice a week."},
            {"3", "Backend Engineer", "Global", "Remote",
             "We are a global company with teams across LATAM."},
            {"4", "Backend Engineer", "Brazil (remote-first)", nil, "Developer tooling."},
            {"5", "Backend Engineer", "Brazil", "Remote", "Work model: Hybrid — São Paulo."},
            {"6", "Senior Backend Engineer", "Curitiba", "OnSite",
             "Build the product in Curitiba."},
            {"7", "Backend Engineer", "São Paulo", "Hybrid", "Work model: Hybrid — São Paulo."},
            {"8", "Backend Engineer", "Brazil", "Remote", "You must be based in Mexico."},
            {"9", "Backend Engineer", "Brazil", nil, "Work model: Hybrid — Curitiba."}
          ] do
        %{
          "isListed" => true,
          "title" => title,
          "location" => location,
          "workplaceType" => workplace,
          "jobUrl" =>
            "https://jobs.ashbyhq.com/careers.mural/#{binary_part(@uuid, 0, 35)}#{suffix}",
          "publishedAt" => @recent,
          "descriptionPlain" => body
        }
      end

    pid =
      start_live(%{ashby: [{"careers.mural", "Mural"}]}, %{
        base => {:ok, %{"apiVersion" => "1", "jobs" => jobs}}
      })

    assert {:ok, result} = Live.search(%{}, pid)

    assert [
             %{"id" => "ashby-careers.mural-" <> @uuid},
             %{"modality" => "hybrid", "location_claims" => %{"body_city" => "Curitiba"}}
           ] = result["recent"]

    assert [%{"modality" => "onsite", "location" => "Curitiba"}] = result["ambitious"]
    assert result["diagnostics"]["excluded_in_triage"] == %{"location" => 1}

    assert Enum.map(result["location_review"], & &1["location_issue"]) == [
             "required_office_attendance",
             "remote_region_unverified",
             "modality_unverified",
             "header_body_conflict",
             "header_body_conflict"
           ]

    assert calls() == [base]
  end

  test "allowlist keeps the proposed sets bounded and Trinks off the HTTP path" do
    gh = "sezzle,canonical"
    ashby = "ascertain,canals,infisical,savvy,careers.mural,sardine"
    assert {:ok, _} = Boards.configured(gh, ashby)
    assert {:error, :invalid_config} = Boards.configured(gh <> ",stone", ashby)
    assert {:error, :invalid_config} = Boards.configured("trinks", nil)
    assert Boards.allowed_url?(Boards.url(:ashby, "careers.mural"))
    refute Boards.allowed_url?(Boards.url(:ashby, "careers.mural") <> "/other")
    refute Boards.allowed_url?(Boards.url(:greenhouse, "trinks"))
  end
end
