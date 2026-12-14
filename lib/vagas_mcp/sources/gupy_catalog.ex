defmodule VagasMcp.Sources.GupyCatalog do
  @moduledoc false

  @tools ["search_jobs", "get_job_by_id"]
  @max_tools 64
  @max_parameters 32
  @types ~w(string integer number boolean array object null)
  @identifier ~r/\A[a-zA-Z_][a-zA-Z0-9_.-]{0,63}\z/

  # Read exactly one page. In particular, don't let the client auto-page or
  # pass tools/call (or remote descriptions) through to the agent.
  def read(%Snodo.Client{} = client) do
    with {:ok, page} <- Snodo.Client.request(client, "tools/list", %{}) do
      summarize(page)
    else
      _ -> {:error, :catalog_unavailable}
    end
  end

  def summarize(%{"tools" => tools} = page) when is_list(tools) and length(tools) <= @max_tools do
    with {:ok, partial?} <- partial(page["nextCursor"]),
         {:ok, by_name} <- index(tools) do
      relevant = Map.new(@tools, &{&1, describe(by_name[&1])})

      {:ok,
       %{
         "provider" => "gupy",
         "catalog_partial" => partial?,
         "catalog_compatible" =>
           not partial? and Enum.all?(relevant, fn {_, tool} -> tool["status"] == "usable" end),
         "documented_tools" => relevant,
         "other_tools_on_page" =>
           map_size(by_name) - Enum.count(@tools, &Map.has_key?(by_name, &1))
       }}
    end
  end

  def summarize(_), do: {:error, :invalid_catalog}

  defp partial(nil), do: {:ok, false}
  defp partial(cursor) when is_binary(cursor) and byte_size(cursor) in 1..256, do: {:ok, true}
  defp partial(_), do: {:error, :invalid_catalog}

  defp index(tools) do
    Enum.reduce_while(tools, {:ok, %{}}, fn
      %{"name" => name} = tool, {:ok, by_name} when is_binary(name) ->
        if identifier?(name) and not Map.has_key?(by_name, name),
          do: {:cont, {:ok, Map.put(by_name, name, tool)}},
          else: {:halt, {:error, :invalid_catalog}}

      _, _ ->
        {:halt, {:error, :invalid_catalog}}
    end)
  end

  defp describe(nil), do: %{"status" => "missing"}

  defp describe(tool) do
    cond do
      match?(%{"readOnlyHint" => false}, tool["annotations"]) or
          match?(%{"destructiveHint" => true}, tool["annotations"]) ->
        %{"status" => "unexpected_annotation"}

      true ->
        case parameters(tool["inputSchema"]) do
          {:ok, parameters} -> %{"status" => "usable", "parameters" => parameters}
          :error -> %{"status" => "unsupported_schema"}
        end
    end
  end

  defp parameters(%{"type" => "object", "properties" => props} = schema)
       when is_map(props) and map_size(props) <= @max_parameters do
    required = Map.get(schema, "required", [])
    names = Map.keys(props)

    if is_list(required) and length(required) <= @max_parameters and
         Enum.all?(required, &Map.has_key?(props, &1)) and
         Enum.all?(props, fn {key, value} -> identifier?(key) and is_map(value) end) do
      {:ok,
       for name <- Enum.sort(names) do
         type = props[name]["type"]

         %{
           "name" => name,
           "required" => name in required,
           "type" => if(type in @types, do: type, else: "unspecified")
         }
       end}
    else
      :error
    end
  end

  defp parameters(_), do: :error

  defp identifier?(value) when is_binary(value), do: Regex.match?(@identifier, value)
  defp identifier?(_), do: false
end
