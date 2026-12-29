defmodule Randogeddon.Tracker.State.Room do
  @moduledoc """
  A session's `room.json`, written by the gateway before its game server starts: its seed and its slots (a player's
  world, a lock slot, or a group). Read by `Randogeddon.Tracker.Sessions.RoomFiles`.
  """

  alias Randogeddon.Tracker.State.Model

  defmodule Slot do
    @moduledoc "A slot of the room: its number, name, game and type (1: a player's, 2: a group)."

    @enforce_keys [:slot, :name, :game]
    defstruct [:slot, :name, :game, type: 1]

    @type t :: %__MODULE__{slot: integer(), name: String.t(), game: String.t(), type: integer()}
  end

  defstruct seed_name: nil, slots: []

  @type t :: %__MODULE__{seed_name: String.t() | nil, slots: [Slot.t()]}

  @doc "Slots a client can connect as; groups (item links) can't."
  @spec players(t()) :: [Slot.t()]
  def players(%__MODULE__{slots: slots}), do: Enum.filter(slots, &(&1.type == Model.player_type()))

  @doc """
  The room of a `room.json`'s content; `nil` if one of its slots isn't an object. A slot without a number or a name is
  left out.
  """
  @spec parse(map()) :: t() | nil
  def parse(%{} = json) do
    entries = json |> Model.array("slots") |> List.wrap()

    if Enum.all?(entries, &is_map/1) do
      %__MODULE__{seed_name: Model.string(json, "seed_name"), slots: Enum.flat_map(entries, &slot/1)}
    end
  end

  defp slot(entry) do
    with slot when slot != nil <- Model.int(entry, "slot"),
         name when name != nil <- Model.string(entry, "name") do
      [%Slot{slot: slot, name: name, game: Model.string(entry, "game") || "", type: Model.int(entry, "type") || 1}]
    else
      _none -> []
    end
  end
end
