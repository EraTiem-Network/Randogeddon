defmodule Randogeddon.Core.Models.AvailableAnswer do
  @moduledoc """
  The answer of `POST /internal/sessions/{id}/logic/available` (shared's GameServer.kt `AvailableAnswer`), each map by
  slot: how many of each asked slot's unchecked locations its logic reaches (`available`; `nil`: no answer for it),
  which they are (`locations`, their IDs), the maps asked for (`maps`: a slot's `regions`, each a `name` and its
  `locations`, its start first, and which of them connect, `links`: pairs of their places), which of each map's
  regions its logic reaches (`regions`), for each blocked region the item IDs still to come of which one opens it
  (`needs`: region place to item IDs), the asked slots whose rebuild doesn't fit the seed (`mismatches`, one line of
  what didn't), and whether each slot's goal is in reach (`finishable`). The maps' keys are numbers here, strings in
  the JSON, as kotlinx.serialization writes a `Map<Int, ...>`. Its sample: contract/gateway/logic_available_answer.json.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.LogicJson

  defstruct available: %{}, locations: %{}, maps: %{}, regions: %{}, needs: %{}, mismatches: %{}, finishable: %{}

  @typedoc "A region of a slot's map (`MapRegion`)."
  @type region :: %{name: String.t(), locations: [integer()]}

  @typedoc "A slot's map as its logic has it (`SlotMap`)."
  @type slot_map :: %{regions: [region()], links: [[integer()]]}

  @type t :: %__MODULE__{
          available: %{optional(integer()) => integer() | nil},
          locations: %{optional(integer()) => [integer()]},
          maps: %{optional(integer()) => slot_map()},
          regions: %{optional(integer()) => [integer()]},
          needs: %{optional(integer()) => %{optional(integer()) => [integer()]}},
          mismatches: %{optional(integer()) => String.t()},
          finishable: %{optional(integer()) => boolean()}
        }

  @doc "As `ApiJson` writes it: a slot without an answer as `null` in `available`."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = answer) do
    ApiJson.encode_object(%{
      "available" => LogicJson.string_keys(answer.available),
      "locations" => LogicJson.string_keys(answer.locations),
      "maps" => LogicJson.string_keys(answer.maps, &map_fields/1),
      "regions" => LogicJson.string_keys(answer.regions),
      "needs" => LogicJson.string_keys(answer.needs, &LogicJson.string_keys/1),
      "mismatches" => LogicJson.string_keys(answer.mismatches),
      "finishable" => LogicJson.string_keys(answer.finishable)
    })
  end

  defp map_fields(%{regions: regions, links: links}) do
    %{"regions" => Enum.map(regions, &%{"name" => &1.name, "locations" => &1.locations}), "links" => links}
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, available} <- by_slot(object, "available", &optional_int/1),
         {:ok, locations} <- by_slot(object, "locations", &LogicJson.longs/1),
         {:ok, maps} <- by_slot(object, "maps", &slot_map/1),
         {:ok, regions} <- by_slot(object, "regions", &LogicJson.ints/1),
         {:ok, needs} <- by_slot(object, "needs", &needs/1),
         {:ok, mismatches} <- by_slot(object, "mismatches", &ApiJson.string_value/1),
         {:ok, finishable} <- by_slot(object, "finishable", &boolean/1) do
      answer = %__MODULE__{available: available, locations: locations, maps: maps, regions: regions}
      {:ok, %{answer | needs: needs, mismatches: mismatches, finishable: finishable}}
    end
  end

  defp by_slot(object, key, item), do: object |> ApiJson.map(key, %{}, item) |> LogicJson.int_keys(key)

  defp optional_int(nil), do: {:ok, nil}
  defp optional_int(value), do: LogicJson.int(value)

  defp boolean(value) when is_boolean(value), do: {:ok, value}
  defp boolean(_value), do: {:error, "not a boolean"}

  defp needs(value) do
    with {:ok, object} <- ApiJson.object(value) do
      %{"needs" => object} |> ApiJson.map("needs", %{}, &LogicJson.longs/1) |> LogicJson.int_keys("needs")
    end
  end

  @doc """
  A slot's map from a decoded value (`SlotMap`: `regions` and `links` default to none, a region's `name` required,
  its `locations` default to none); `{:error, why}` for one that isn't a map.
  """
  @spec slot_map(term()) :: {:ok, slot_map()} | {:error, String.t()}
  def slot_map(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, regions} <- ApiJson.list(object, "regions", [], &region/1),
         {:ok, links} <- ApiJson.list(object, "links", [], &LogicJson.ints/1) do
      {:ok, %{regions: regions, links: links}}
    end
  end

  defp region(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, name} <- ApiJson.string(object, "name", :required),
         {:ok, locations} <- ApiJson.list(object, "locations", [], &LogicJson.long/1) do
      {:ok, %{name: name, locations: locations}}
    end
  end
end
