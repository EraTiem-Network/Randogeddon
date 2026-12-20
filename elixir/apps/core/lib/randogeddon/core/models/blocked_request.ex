defmodule Randogeddon.Core.Models.BlockedRequest do
  @moduledoc """
  Tracker to gateway: `POST /internal/sessions/{id}/logic/blocked` (shared's BlockedCheck.kt `BlockedRequest`): what
  blocks `location` (its ID) of `slot`. `slots`: every slot of the session the logic may be asked about
  (`AvailableSlot`), `locks` likewise (`LocksFound`); `depth`: how many checks deep the chain is followed at the most;
  `most`: how many items one check names at the most, and how many places of one item; `full`: resolved fully (then
  `depth` and `most` count for nothing). Its sample: contract/gateway/logic_blocked_request.json.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.AvailableSlot
  alias Randogeddon.Core.Models.LocksFound

  @enforce_keys [:slots, :slot, :location]
  defstruct [:slots, :slot, :location, locks: nil, depth: 8, most: 6, full: false]

  @type t :: %__MODULE__{
          slots: [AvailableSlot.t()],
          slot: integer(),
          location: integer(),
          locks: LocksFound.t() | nil,
          depth: integer(),
          most: integer(),
          full: boolean()
        }

  @doc "As `ApiJson` writes it: `locks` left out when `nil`."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = request) do
    ApiJson.encode_object(%{
      "slots" => Enum.map(request.slots, &AvailableSlot.fields/1),
      "slot" => request.slot,
      "location" => request.location,
      "locks" => LocksFound.fields(request.locks),
      "depth" => request.depth,
      "most" => request.most,
      "full" => request.full
    })
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, slots} <- ApiJson.list(object, "slots", :required, &AvailableSlot.from_value/1),
         {:ok, slot} <- ApiJson.integer(object, "slot", :required),
         {:ok, location} <- ApiJson.integer(object, "location", :required, 64),
         {:ok, locks} <- LocksFound.from_field(object),
         {:ok, depth} <- ApiJson.integer(object, "depth", 8),
         {:ok, most} <- ApiJson.integer(object, "most", 6),
         {:ok, full} <- ApiJson.boolean(object, "full", false) do
      request = %__MODULE__{slots: slots, slot: slot, location: location, locks: locks}
      {:ok, %{request | depth: depth, most: most, full: full}}
    end
  end
end
