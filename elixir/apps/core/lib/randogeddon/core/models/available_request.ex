defmodule Randogeddon.Core.Models.AvailableRequest do
  @moduledoc """
  Tracker to gateway: `POST /internal/sessions/{id}/logic/available` (shared's GameServer.kt `AvailableRequest`): the
  asked `slots` (`AvailableSlot`), the slots whose map it wants too (`maps`) and the keys found (`locks`, `LocksFound`;
  `nil`: the session has no locks). Its sample: contract/gateway/logic_available_request.json.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.AvailableSlot
  alias Randogeddon.Core.Models.LocksFound
  alias Randogeddon.Core.Models.LogicJson

  @enforce_keys [:slots]
  defstruct [:slots, maps: [], locks: nil]

  @type t :: %__MODULE__{slots: [AvailableSlot.t()], maps: [integer()], locks: LocksFound.t() | nil}

  @doc "As `ApiJson` writes it: `locks` left out when `nil`."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = request) do
    ApiJson.encode_object(%{
      "slots" => Enum.map(request.slots, &AvailableSlot.fields/1),
      "maps" => request.maps,
      "locks" => LocksFound.fields(request.locks)
    })
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, slots} <- ApiJson.list(object, "slots", :required, &AvailableSlot.from_value/1),
         {:ok, maps} <- ApiJson.list(object, "maps", [], &LogicJson.int/1),
         {:ok, locks} <- LocksFound.from_field(object) do
      {:ok, %__MODULE__{slots: slots, maps: maps, locks: locks}}
    end
  end
end
