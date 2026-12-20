defmodule Randogeddon.Core.Models.LocksFound do
  @moduledoc """
  The World Locks (or Lockageddon) slot (`slot`) and the item IDs it received so far (`items`: its keys), the same for
  every asked slot (shared's GameServer.kt `LocksFound`): the logic collects them through the locks' world, so a world
  whose key was found is open in its rules too. In the logic's questions; `nil` there: the session has no locks.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.LogicJson

  @enforce_keys [:slot, :items]
  defstruct [:slot, :items]

  @type t :: %__MODULE__{slot: integer(), items: [integer()]}

  @doc "Its fields as an object, as `ApiJson` writes it; `nil` for none."
  @spec fields(t() | nil) :: ApiJson.object() | nil
  def fields(nil), do: nil
  def fields(%__MODULE__{} = locks), do: %{"slot" => locks.slot, "items" => locks.items}

  @doc "A question's `locks`: missing or `null` is `nil`."
  @spec from_field(ApiJson.object()) :: {:ok, t() | nil} | {:error, String.t()}
  def from_field(object) do
    case Map.get(object, "locks") do
      nil -> {:ok, nil}
      value -> with {:error, why} <- from_value(value), do: {:error, "locks: #{why}"}
    end
  end

  defp from_value(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, slot} <- ApiJson.integer(object, "slot", :required),
         {:ok, items} <- ApiJson.list(object, "items", :required, &LogicJson.long/1) do
      {:ok, %__MODULE__{slot: slot, items: items}}
    end
  end
end
