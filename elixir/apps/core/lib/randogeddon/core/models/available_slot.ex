defmodule Randogeddon.Core.Models.AvailableSlot do
  @moduledoc """
  One slot as the logic is asked about it (shared's GameServer.kt `AvailableSlot`): the item IDs it received
  (`items`, not its starting inventory) and its checked locations (`checked`). In the logic's questions
  (`AvailableRequest`, `BlockedRequest`, `BlockedItemRequest`).
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.LogicJson

  @enforce_keys [:slot, :items, :checked]
  defstruct [:slot, :items, :checked]

  @type t :: %__MODULE__{slot: integer(), items: [integer()], checked: [integer()]}

  @doc "Its fields as an object, as `ApiJson` writes it."
  @spec fields(t()) :: ApiJson.object()
  def fields(%__MODULE__{} = slot), do: %{"slot" => slot.slot, "items" => slot.items, "checked" => slot.checked}

  @doc "Read from a value of a list (`ApiJson.list/4`): every field required, as Kotlin has no defaults for them."
  @spec from_value(term()) :: {:ok, t()} | {:error, String.t()}
  def from_value(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, slot} <- ApiJson.integer(object, "slot", :required),
         {:ok, items} <- ApiJson.list(object, "items", :required, &LogicJson.long/1),
         {:ok, checked} <- ApiJson.list(object, "checked", :required, &LogicJson.long/1) do
      {:ok, %__MODULE__{slot: slot, items: items, checked: checked}}
    end
  end
end
