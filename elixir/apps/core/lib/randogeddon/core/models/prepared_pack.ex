defmodule Randogeddon.Core.Models.PreparedPack do
  @moduledoc """
  A tracker pack as the gateway keeps it in `trackerpacks/<id>/pack.json` (shared's TrackerPacks.kt `PreparedPack`):
  what its manifest says, the game and variant it is set to, its maps with their images (`PreparedMap`: the file of
  the pack's folder, its type, hash and size) and places, the counts, the notes, its tabs, each Archipelago location's
  section and its item grid (`Randogeddon.Core.Models.PackItems`). The tracker reads it. Its sample is in
  contract/gateway/tracker_pack_prepared.json.

  A map is a map with shared's `PreparedMap` fields (`image`, `type`, `hash`, `width`, `height` `nil` when it has no
  image), its places `Randogeddon.Core.Models.PackParts.place()`.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.PackItems
  alias Randogeddon.Core.Models.PackParts

  @enforce_keys [:id, :name]
  defstruct [
    :id,
    :name,
    game_name: nil,
    uid: nil,
    version: nil,
    variants: [],
    game: nil,
    variant: "",
    in_use: false,
    matched_with: nil,
    maps: [],
    locations: nil,
    placed: 0,
    unmatched: 0,
    notes: [],
    size: 0,
    uploaded_at: 0,
    reader: 0,
    tabs: [],
    check_sections: %{},
    items: nil
  ]

  @typedoc "A map of the pack and its image in the pack's folder (shared's `PreparedMap`)."
  @type prepared_map :: %{
          name: String.t(),
          image: String.t() | nil,
          type: String.t() | nil,
          hash: String.t() | nil,
          width: integer() | nil,
          height: integer() | nil,
          size: integer(),
          border: integer(),
          places: [PackParts.place()]
        }

  @type t :: %__MODULE__{
          id: String.t(),
          name: String.t(),
          game_name: String.t() | nil,
          uid: String.t() | nil,
          version: String.t() | nil,
          variants: [PackParts.variant()],
          game: String.t() | nil,
          variant: String.t(),
          in_use: boolean(),
          matched_with: String.t() | nil,
          maps: [prepared_map()],
          locations: integer() | nil,
          placed: integer(),
          unmatched: integer(),
          notes: [String.t()],
          size: integer(),
          uploaded_at: integer(),
          reader: integer(),
          tabs: [PackParts.tab()],
          check_sections: %{optional(String.t()) => String.t()},
          items: PackItems.t() | nil
        }

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = pack) do
    ApiJson.encode_object(%{
      "id" => pack.id,
      "name" => pack.name,
      "gameName" => pack.game_name,
      "uid" => pack.uid,
      "version" => pack.version,
      "variants" => Enum.map(pack.variants, &PackParts.variant_map/1),
      "game" => pack.game,
      "variant" => pack.variant,
      "inUse" => pack.in_use,
      "matchedWith" => pack.matched_with,
      "maps" => Enum.map(pack.maps, &map_map/1),
      "locations" => pack.locations,
      "placed" => pack.placed,
      "unmatched" => pack.unmatched,
      "notes" => pack.notes,
      "size" => pack.size,
      "uploadedAt" => pack.uploaded_at,
      "reader" => pack.reader,
      "tabs" => Enum.map(pack.tabs, &PackParts.tab_map/1),
      "checkSections" => pack.check_sections,
      "items" => pack.items && PackItems.to_map(pack.items)
    })
  end

  defp map_map(map) do
    ApiJson.compact(%{
      "name" => map.name,
      "image" => map.image,
      "type" => map.type,
      "hash" => map.hash,
      "width" => map.width,
      "height" => map.height,
      "size" => map.size,
      "border" => map.border,
      "places" => Enum.map(map.places, &PackParts.place_map/1)
    })
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, head} <- head(object),
         {:ok, counts} <- counts(object),
         {:ok, parts} <- parts(object) do
      {:ok, struct!(__MODULE__, head |> Map.merge(counts) |> Map.merge(parts))}
    end
  end

  defp head(object) do
    with {:ok, id} <- ApiJson.string(object, "id", :required),
         {:ok, name} <- ApiJson.string(object, "name", :required),
         {:ok, game_name} <- ApiJson.optional_string(object, "gameName"),
         {:ok, uid} <- ApiJson.optional_string(object, "uid"),
         {:ok, version} <- ApiJson.optional_string(object, "version"),
         {:ok, game} <- ApiJson.optional_string(object, "game"),
         {:ok, variant} <- ApiJson.string(object, "variant", ""),
         {:ok, in_use} <- ApiJson.boolean(object, "inUse", false),
         {:ok, matched_with} <- ApiJson.optional_string(object, "matchedWith") do
      {:ok,
       %{
         id: id,
         name: name,
         game_name: game_name,
         uid: uid,
         version: version,
         game: game,
         variant: variant,
         in_use: in_use,
         matched_with: matched_with
       }}
    end
  end

  defp counts(object) do
    with {:ok, locations} <- ApiJson.optional_integer(object, "locations"),
         {:ok, placed} <- ApiJson.integer(object, "placed", 0),
         {:ok, unmatched} <- ApiJson.integer(object, "unmatched", 0),
         {:ok, size} <- ApiJson.integer(object, "size", 0, 64),
         {:ok, uploaded_at} <- ApiJson.integer(object, "uploadedAt", 0, 64),
         {:ok, reader} <- ApiJson.integer(object, "reader", 0) do
      {:ok,
       %{
         locations: locations,
         placed: placed,
         unmatched: unmatched,
         size: size,
         uploaded_at: uploaded_at,
         reader: reader
       }}
    end
  end

  defp parts(object) do
    with {:ok, variants} <- ApiJson.list(object, "variants", [], &PackParts.variant_from/1),
         {:ok, maps} <- ApiJson.list(object, "maps", [], &map_from/1),
         {:ok, notes} <- ApiJson.list(object, "notes", [], &ApiJson.string_value/1),
         {:ok, tabs} <- ApiJson.list(object, "tabs", [], &PackParts.tab_from/1),
         {:ok, check_sections} <- ApiJson.string_map(object, "checkSections", %{}),
         {:ok, items} <- items(object) do
      {:ok, %{variants: variants, maps: maps, notes: notes, tabs: tabs, check_sections: check_sections, items: items}}
    end
  end

  defp items(object) do
    case Map.get(object, "items") do
      nil -> {:ok, nil}
      value -> with {:error, why} <- PackItems.from_map(value), do: {:error, "items: #{why}"}
    end
  end

  defp map_from(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, name} <- ApiJson.string(object, "name", :required),
         {:ok, image} <- ApiJson.optional_string(object, "image"),
         {:ok, type} <- ApiJson.optional_string(object, "type"),
         {:ok, hash} <- ApiJson.optional_string(object, "hash"),
         {:ok, width} <- ApiJson.optional_integer(object, "width"),
         {:ok, height} <- ApiJson.optional_integer(object, "height"),
         {:ok, size} <- ApiJson.integer(object, "size", :required),
         {:ok, border} <- ApiJson.integer(object, "border", 0),
         {:ok, places} <- ApiJson.list(object, "places", [], &PackParts.place_from/1) do
      {:ok,
       %{
         name: name,
         image: image,
         type: type,
         hash: hash,
         width: width,
         height: height,
         size: size,
         border: border,
         places: places
       }}
    end
  end
end
