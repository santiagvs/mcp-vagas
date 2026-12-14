defmodule VagasMcp.GupyCatalogTest do
  use ExUnit.Case, async: true

  alias VagasMcp.Sources.GupyCatalog

  defmodule Fixture do
    use Snodo.Server,
      name: "gupy-catalog-fixture",
      version: "0.0.0",
      schema_validator: Snodo.Schema.Validator.Basic

    tool "search_jobs", description: "Fixture only, not the upstream schema." do
      argument "fixture_query", :string, required: true
      def call(_, _), do: raise("catalog probe must not call tools")
    end

    tool "get_job_by_id", description: "Fixture only, not the upstream schema." do
      argument "fixture_id", :integer, required: true
      def call(_, _), do: raise("catalog probe must not call tools")
    end

    tool "unrelated", description: "Do not show even the name in the report." do
      def call(_, _), do: raise("catalog probe must not call tools")
    end
  end

  test "lists documented tools through Snodo without calling or forwarding remote prose" do
    assert {:ok, client} = Snodo.Client.direct(Fixture.runtime())
    assert {:ok, report} = GupyCatalog.read(client)

    assert %{
             "catalog_partial" => false,
             "catalog_compatible" => true,
             "documented_tools" => %{
               "search_jobs" => %{
                 "parameters" => [
                   %{"name" => "fixture_query", "type" => "string", "required" => true}
                 ]
               },
               "get_job_by_id" => %{
                 "parameters" => [
                   %{"name" => "fixture_id", "type" => "integer", "required" => true}
                 ]
               }
             },
             "other_tools_on_page" => 1
           } = report

    refute JSON.encode!(report) =~ "Fixture only"
    refute JSON.encode!(report) =~ "unrelated"
    assert :ok = Snodo.Client.close(client)
  end

  test "catalog does not assert readiness for partial pages or missing tools" do
    assert {:ok, report} = GupyCatalog.summarize(%{"tools" => [], "nextCursor" => "not-exported"})
    assert %{"catalog_partial" => true, "catalog_compatible" => false} = report
    assert %{"status" => "missing"} = report["documented_tools"]["search_jobs"]
    refute JSON.encode!(report) =~ "not-exported"
  end

  test "unexpected write annotation or schema fails closed and strips arbitrary fields" do
    catalog = %{
      "tools" => [
        %{"name" => "search_jobs", "annotations" => %{"readOnlyHint" => false}},
        %{
          "name" => "get_job_by_id",
          "inputSchema" => %{"type" => "array", "description" => "do not include this"}
        }
      ]
    }

    assert {:ok, %{"catalog_compatible" => false, "documented_tools" => tools}} =
             GupyCatalog.summarize(catalog)

    assert tools == %{
             "search_jobs" => %{"status" => "unexpected_annotation"},
             "get_job_by_id" => %{"status" => "unsupported_schema"}
           }
  end

  test "rejects malformed, duplicate and oversized catalogs with no fallback" do
    assert {:error, :invalid_catalog} = GupyCatalog.summarize(%{"tools" => "invalid"})
    tool = %{"name" => "search_jobs"}
    assert {:error, :invalid_catalog} = GupyCatalog.summarize(%{"tools" => [tool, tool]})

    assert {:error, :invalid_catalog} =
             GupyCatalog.summarize(%{"tools" => List.duplicate(tool, 65)})
  end
end
