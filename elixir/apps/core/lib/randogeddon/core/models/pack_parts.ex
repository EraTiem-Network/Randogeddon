defmodule Randogeddon.Core.Models.PackParts do
  @moduledoc """
  The small parts of a tracker pack's models (shared's TrackerPacks.kt): a variant (`TrackerPackVariant`), a place on
  a map (`PackPlace`) and a tab (`PackTab`), as maps with the Kotlin fields (snake_case), written and read as
  `ApiJson` does. `Randogeddon.Core.Models.PreparedPack` and `Randogeddon.Core.Models.TrackerPackInfo` use them.
  """

  alias Randogeddon.Core.ApiJson

  @typedoc "A variant of a pack (shared's `TrackerPackVariant`): its key, its name, its flags, how many maps it has."
  @type variant :: %{key: String.t(), name: String.t(), flags: [String.t()], maps: integer()}

  @typedoc "A place on a map (shared's `PackPlace`): the Archipelago locations it stands for in `checks`."
  @type place :: %{
          name: String.t(),
          area: String.t(),
          x: integer(),
          y: integer(),
          size: integer(),
          checks: [String.t()]
        }

  @typedoc "A tab of the pack's layouts (shared's `PackTab`) and the maps it shows."
  @type tab :: %{title: String.t(), maps: [String.t()]}

  @doc "A variant as `ApiJson` writes it."
  @spec variant_map(variant()) :: ApiJson.object()
  def variant_map(variant) do
    %{"key" => variant.key, "name" => variant.name, "flags" => Map.get(variant, :flags, []), "maps" => variant.maps}
  end

  @doc "A variant as `ApiJson` reads it."
  @spec variant_from(term()) :: {:ok, variant()} | {:error, String.t()}
  def variant_from(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, key} <- ApiJson.string(object, "key", :required),
         {:ok, name} <- ApiJson.string(object, "name", :required),
         {:ok, flags} <- ApiJson.list(object, "flags", [], &ApiJson.string_value/1),
         {:ok, maps} <- ApiJson.integer(object, "maps", 0) do
      {:ok, %{key: key, name: name, flags: flags, maps: maps}}
    end
  end

  @doc "A place as `ApiJson` writes it."
  @spec place_map(place()) :: ApiJson.object()
  def place_map(place) do
    %{
      "name" => place.name,
      "area" => place.area,
      "x" => place.x,
      "y" => place.y,
      "size" => place.size,
      "checks" => place.checks
    }
  end

  @doc "A place as `ApiJson` reads it."
  @spec place_from(term()) :: {:ok, place()} | {:error, String.t()}
  def place_from(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, name} <- ApiJson.string(object, "name", :required),
         {:ok, area} <- ApiJson.string(object, "area", ""),
         {:ok, x} <- ApiJson.integer(object, "x", :required),
         {:ok, y} <- ApiJson.integer(object, "y", :required),
         {:ok, size} <- ApiJson.integer(object, "size", :required),
         {:ok, checks} <- ApiJson.list(object, "checks", :required, &ApiJson.string_value/1) do
      {:ok, %{name: name, area: area, x: x, y: y, size: size, checks: checks}}
    end
  end

  @doc "A tab as `ApiJson` writes it."
  @spec tab_map(tab()) :: ApiJson.object()
  def tab_map(tab), do: %{"title" => tab.title, "maps" => tab.maps}

  @doc "A tab as `ApiJson` reads it."
  @spec tab_from(term()) :: {:ok, tab()} | {:error, String.t()}
  def tab_from(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, title} <- ApiJson.string(object, "title", :required),
         {:ok, maps} <- ApiJson.list(object, "maps", [], &ApiJson.string_value/1) do
      {:ok, %{title: title, maps: maps}}
    end
  end
end
