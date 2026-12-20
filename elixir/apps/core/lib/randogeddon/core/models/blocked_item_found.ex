defmodule Randogeddon.Core.Models.BlockedItemFound do
  @moduledoc """
  The logic's answer about an item (shared's BlockedCheck.kt `BlockedItemFound`): `item` with the checks that hold a
  copy of it not found yet, each followed on (`Randogeddon.Core.Models.BlockedItem`), and `placed`: how many copies
  of it the seed has for the slot in all, found or not (0: it isn't in this seed for that slot). Its sample:
  contract/gateway/logic_blocked_item_found.json.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.BlockedItem

  @enforce_keys [:item]
  defstruct [:item, placed: 0]

  @type t :: %__MODULE__{item: BlockedItem.t(), placed: integer()}

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = found) do
    ApiJson.encode_object(%{"item" => BlockedItem.fields(found.item), "placed" => found.placed})
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text), do: from_value(object)
  end

  @doc "Read from a decoded value (the logic's answer)."
  @spec from_value(term()) :: {:ok, t()} | {:error, String.t()}
  def from_value(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, item_value} <- required(object, "item"),
         {:ok, item} <- item(item_value),
         {:ok, placed} <- ApiJson.integer(object, "placed", 0) do
      {:ok, %__MODULE__{item: item, placed: placed}}
    end
  end

  defp required(object, key) do
    case Map.get(object, key) do
      nil -> {:error, "#{key}: missing"}
      value -> {:ok, value}
    end
  end

  defp item(value) do
    with {:error, why} <- BlockedItem.from_value(value), do: {:error, "item: #{why}"}
  end
end
