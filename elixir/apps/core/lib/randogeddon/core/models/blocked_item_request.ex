defmodule Randogeddon.Core.Models.BlockedItemRequest do
  @moduledoc """
  Tracker to gateway: `POST /internal/sessions/{id}/logic/blocked-item`: where `item` (its ID) of `slot` (the slot that
  gets it) still lies and what blocks those checks. `slots`, `locks`, `depth`, `most`, `full` and `nearest` as
  `BlockedRequest`. Its sample: contract/gateway/logic_blocked_item_request.json.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.AvailableSlot
  alias Randogeddon.Core.Models.LocksFound

  @enforce_keys [:slots, :slot, :item]
  defstruct [:slots, :slot, :item, locks: nil, depth: 8, most: 6, full: false, nearest: false]

  @type t :: %__MODULE__{
          slots: [AvailableSlot.t()],
          slot: integer(),
          item: integer(),
          locks: LocksFound.t() | nil,
          depth: integer(),
          most: integer(),
          full: boolean(),
          nearest: boolean()
        }

  @doc "As `ApiJson` writes it: `locks` left out when `nil`."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = request) do
    ApiJson.encode_object(%{
      "slots" => Enum.map(request.slots, &AvailableSlot.fields/1),
      "slot" => request.slot,
      "item" => request.item,
      "locks" => LocksFound.fields(request.locks),
      "depth" => request.depth,
      "most" => request.most,
      "full" => request.full,
      "nearest" => request.nearest
    })
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, slots} <- ApiJson.list(object, "slots", :required, &AvailableSlot.from_value/1),
         {:ok, slot} <- ApiJson.integer(object, "slot", :required),
         {:ok, item} <- ApiJson.integer(object, "item", :required, 64),
         {:ok, locks} <- LocksFound.from_field(object),
         {:ok, depth} <- ApiJson.integer(object, "depth", 8),
         {:ok, most} <- ApiJson.integer(object, "most", 6),
         {:ok, full} <- ApiJson.boolean(object, "full", false),
         {:ok, nearest} <- ApiJson.boolean(object, "nearest", false) do
      request = %__MODULE__{slots: slots, slot: slot, item: item, locks: locks}
      {:ok, %{request | depth: depth, most: most, full: full, nearest: nearest}}
    end
  end
end
