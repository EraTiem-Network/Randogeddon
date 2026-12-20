defmodule Randogeddon.Core.Models.TrackerPackInfo do
  @moduledoc """
  A tracker pack as the Administrators' list shows it (shared's TrackerPacks.kt `TrackerPackInfo`): what its manifest
  says, its variants, the game and variant it is set to, the game suggested for it, the counts of its maps and places
  and item cells, the notes of reading it. Its sample is in contract/gateway/tracker_pack_list.json (a list's pack).
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.PackParts

  @enforce_keys [:id, :name]
  defstruct [
    :id,
    :name,
    game_name: nil,
    version: nil,
    variants: [],
    game: nil,
    variant: "",
    in_use: false,
    suggestion: nil,
    matched_with: nil,
    maps: 0,
    images: 0,
    locations: nil,
    placed: 0,
    unmatched: 0,
    notes: [],
    size: 0,
    uploaded_at: 0,
    items_compact: 0,
    items_all: 0
  ]

  @type t :: %__MODULE__{
          id: String.t(),
          name: String.t(),
          game_name: String.t() | nil,
          version: String.t() | nil,
          variants: [PackParts.variant()],
          game: String.t() | nil,
          variant: String.t(),
          in_use: boolean(),
          suggestion: String.t() | nil,
          matched_with: String.t() | nil,
          maps: integer(),
          images: integer(),
          locations: integer() | nil,
          placed: integer(),
          unmatched: integer(),
          notes: [String.t()],
          size: integer(),
          uploaded_at: integer(),
          items_compact: integer(),
          items_all: integer()
        }

  # The `Int` fields besides `locations` (their default 0): JSON key and field
  @integers [
    {"maps", :maps},
    {"images", :images},
    {"placed", :placed},
    {"unmatched", :unmatched},
    {"itemsCompact", :items_compact},
    {"itemsAll", :items_all}
  ]

  @doc "As `ApiJson` writes it, as a value to put into an object (a list's or a result's)."
  @spec to_map(t()) :: ApiJson.object()
  def to_map(%__MODULE__{} = info) do
    ApiJson.compact(%{
      "id" => info.id,
      "name" => info.name,
      "gameName" => info.game_name,
      "version" => info.version,
      "variants" => Enum.map(info.variants, &PackParts.variant_map/1),
      "game" => info.game,
      "variant" => info.variant,
      "inUse" => info.in_use,
      "suggestion" => info.suggestion,
      "matchedWith" => info.matched_with,
      "maps" => info.maps,
      "images" => info.images,
      "locations" => info.locations,
      "placed" => info.placed,
      "unmatched" => info.unmatched,
      "notes" => info.notes,
      "size" => info.size,
      "uploadedAt" => info.uploaded_at,
      "itemsCompact" => info.items_compact,
      "itemsAll" => info.items_all
    })
  end

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(info), do: info |> to_map() |> ApiJson.encode_object()

  @doc "As `ApiJson` reads it, from a value of an object."
  @spec from_map(term()) :: {:ok, t()} | {:error, String.t()}
  def from_map(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, texts} <- texts(object),
         {:ok, integers} <- integers(object),
         {:ok, variants} <- ApiJson.list(object, "variants", [], &PackParts.variant_from/1),
         {:ok, in_use} <- ApiJson.boolean(object, "inUse", false),
         {:ok, locations} <- ApiJson.optional_integer(object, "locations"),
         {:ok, notes} <- ApiJson.list(object, "notes", [], &ApiJson.string_value/1),
         {:ok, size} <- ApiJson.integer(object, "size", 0, 64),
         {:ok, uploaded_at} <- ApiJson.integer(object, "uploadedAt", 0, 64) do
      rest = %{
        variants: variants,
        in_use: in_use,
        locations: locations,
        notes: notes,
        size: size,
        uploaded_at: uploaded_at
      }

      {:ok, struct!(__MODULE__, texts |> Map.merge(integers) |> Map.merge(rest))}
    end
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text), do: from_map(object)
  end

  defp texts(object) do
    with {:ok, id} <- ApiJson.string(object, "id", :required),
         {:ok, name} <- ApiJson.string(object, "name", :required),
         {:ok, game_name} <- ApiJson.optional_string(object, "gameName"),
         {:ok, version} <- ApiJson.optional_string(object, "version"),
         {:ok, game} <- ApiJson.optional_string(object, "game"),
         {:ok, variant} <- ApiJson.string(object, "variant", ""),
         {:ok, suggestion} <- ApiJson.optional_string(object, "suggestion"),
         {:ok, matched_with} <- ApiJson.optional_string(object, "matchedWith") do
      {:ok,
       %{
         id: id,
         name: name,
         game_name: game_name,
         version: version,
         game: game,
         variant: variant,
         suggestion: suggestion,
         matched_with: matched_with
       }}
    end
  end

  defp integers(object) do
    Enum.reduce_while(@integers, {:ok, %{}}, fn {key, field}, {:ok, acc} ->
      case ApiJson.integer(object, key, 0) do
        {:ok, value} -> {:cont, {:ok, Map.put(acc, field, value)}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end
end
