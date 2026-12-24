defmodule Randogeddon.Tracker.Cheats.CheatPick do
  @moduledoc """
  One of the items or locations of a cheat for several (shared's `CheatPick`): `value`, the item or the location;
  `from`: a location checked to the slot, the other world it is in; `count`: how many copies of an item are given;
  `slot` and `number`: the slot it is for where that isn't the request's own.
  """

  @enforce_keys [:value]
  defstruct [:value, from: nil, count: 1, slot: nil, number: nil]

  @type t :: %__MODULE__{
          value: String.t(),
          from: String.t() | nil,
          count: integer(),
          slot: String.t() | nil,
          number: integer() | nil
        }
end

defmodule Randogeddon.Tracker.Cheats.CheatRequest do
  @moduledoc """
  A cheat asked for (shared's `CheatRequest`): what (`action`), for which slot (by name, or by its `number` for a
  caller that knows it only as it is shown), the item or location (`value`); `from`: a location checked to the slot,
  the other world it is in; for a hint, which copy it names (`pick`) and whether its location too (`detail`); `picks`:
  several items or locations at once, which count instead of `value` and `from`.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Tracker.Cheats.CheatPick
  alias Randogeddon.Tracker.State.Lines
  alias Randogeddon.Tracker.State.Views.FeedEvent

  @enforce_keys [:action, :slot]
  defstruct [:action, :slot, value: nil, from: nil, pick: :random, detail: :slot, number: nil, picks: []]

  @typedoc "Which copy of an item a hint names: one by chance, or the one the playthrough needs first."
  @type pick :: :random | :next

  @typedoc "What a hint names: only the slot whose world holds the item or key, or its location there too."
  @type detail :: :slot | :location

  @type t :: %__MODULE__{
          action: FeedEvent.cheat_action(),
          slot: String.t(),
          value: String.t() | nil,
          from: String.t() | nil,
          pick: pick(),
          detail: detail(),
          number: integer() | nil,
          picks: [CheatPick.t()]
        }

  @doc "As `ApiJson` reads it: unknown keys ignored, what is missing its default, the types and the enums strictly."
  @spec from_object(ApiJson.object()) :: {:ok, t()} | {:error, String.t()}
  def from_object(object) do
    with {:ok, action} <- action(object),
         {:ok, slot} <- ApiJson.string(object, "slot", :required),
         {:ok, value} <- ApiJson.optional_string(object, "value"),
         {:ok, from} <- ApiJson.optional_string(object, "from"),
         {:ok, pick} <- one_of(object, "pick", %{"random" => :random, "next" => :next}, "random"),
         {:ok, detail} <- one_of(object, "detail", %{"slot" => :slot, "location" => :location}, "slot"),
         {:ok, number} <- ApiJson.optional_integer(object, "number"),
         {:ok, picks} <- ApiJson.list(object, "picks", [], &pick/1) do
      request = %__MODULE__{action: action, slot: slot, value: value, from: from}
      {:ok, %{request | pick: pick, detail: detail, number: number, picks: picks}}
    end
  end

  defp action(object) do
    with {:ok, name} <- ApiJson.string(object, "action", :required),
         :error <- Lines.cheat_action(name),
         do: {:error, "action: not a cheat's action"}
  end

  defp one_of(object, key, values, default) do
    with {:ok, name} <- ApiJson.string(object, key, default) do
      case Map.fetch(values, name) do
        {:ok, value} -> {:ok, value}
        :error -> {:error, "#{key}: none of its values"}
      end
    end
  end

  defp pick(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, value} <- ApiJson.string(object, "value", :required),
         {:ok, from} <- ApiJson.optional_string(object, "from"),
         {:ok, count} <- ApiJson.integer(object, "count", 1),
         {:ok, slot} <- ApiJson.optional_string(object, "slot"),
         {:ok, number} <- ApiJson.optional_integer(object, "number") do
      {:ok, %CheatPick{value: value, from: from, count: count, slot: slot, number: number}}
    end
  end
end
