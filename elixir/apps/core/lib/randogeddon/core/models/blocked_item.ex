defmodule Randogeddon.Core.Models.BlockedItem do
  @moduledoc """
  An item a blocked check waits for (shared's BlockedCheck.kt `BlockedItem`): `item` (its ID) of the slot `player`,
  still to come; `at`: the checks that hold a copy of it not found yet, each followed on
  (`Randogeddon.Core.Models.BlockedCheck`); `copies`: how many such checks there are in all.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.BlockedCheck

  @enforce_keys [:item, :player]
  defstruct [:item, :player, at: [], copies: 0]

  @type t :: %__MODULE__{item: integer(), player: integer(), at: [BlockedCheck.t()], copies: integer()}

  @doc "Its fields as an object, as `ApiJson` writes it."
  @spec fields(t()) :: ApiJson.object()
  def fields(%__MODULE__{} = item) do
    %{
      "item" => item.item,
      "player" => item.player,
      "at" => Enum.map(item.at, &BlockedCheck.fields/1),
      "copies" => item.copies
    }
  end

  @doc "Read from a decoded value (a list's item, the logic's answer)."
  @spec from_value(term()) :: {:ok, t()} | {:error, String.t()}
  def from_value(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, item} <- ApiJson.integer(object, "item", :required, 64),
         {:ok, player} <- ApiJson.integer(object, "player", :required),
         {:ok, at} <- ApiJson.list(object, "at", [], &BlockedCheck.from_value/1),
         {:ok, copies} <- ApiJson.integer(object, "copies", 0) do
      {:ok, %__MODULE__{item: item, player: player, at: at, copies: copies}}
    end
  end
end
