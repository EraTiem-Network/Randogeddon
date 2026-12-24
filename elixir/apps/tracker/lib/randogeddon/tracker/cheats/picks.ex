defmodule Randogeddon.Tracker.Cheats.PlannedPick do
  @moduledoc """
  One item or location of a cheat for several, looked at: `value` given `count` times to `slot` (an item) or checked
  once (a location). `world`: the slot the console command names and the log keeps it under: for a location checked to
  the slot, the other world it is in (as the single cheat logs it); else `slot`.
  """

  @enforce_keys [:slot, :world, :value]
  defstruct [:slot, :world, :value, count: 1]

  @type t :: %__MODULE__{slot: String.t(), world: String.t(), value: String.t(), count: pos_integer()}
end

defmodule Randogeddon.Tracker.Cheats.PicksSent do
  @moduledoc """
  What of a cheat for several went to the game server: `done`, the picks given or checked (an item only as often as it
  went out), `commands` the console commands that went, in order. `stopped`: the game server stopped taking them on
  the way, or sending one failed (`failure`); the rest wasn't sent.
  """

  alias Randogeddon.Tracker.Cheats.PlannedPick

  defstruct done: [], commands: [], stopped: false, failure: nil

  @type t :: %__MODULE__{
          done: [PlannedPick.t()],
          commands: [String.t()],
          stopped: boolean(),
          failure: Exception.t() | nil
        }
end

defmodule Randogeddon.Tracker.Cheats.Picks do
  @moduledoc """
  A cheat for several items or locations (`CheatRequest`'s `picks`; Cheats.kt's `bySlotNumber`, `picksBySlot`,
  `planPicks`, `sendPicks`): its slots by the names the game server knows, every pick looked at before any is carried
  out, then the console commands one after the other. Pure functions but for `send`, which the caller gives.
  """

  alias Randogeddon.Tracker.Cheats.CheatPick
  alias Randogeddon.Tracker.Cheats.CheatRequest
  alias Randogeddon.Tracker.Cheats.Commands
  alias Randogeddon.Tracker.Cheats.KnownNames
  alias Randogeddon.Tracker.Cheats.PicksSent
  alias Randogeddon.Tracker.Cheats.PlannedPick
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.State.IdSet
  alias Randogeddon.Tracker.State.Views.CheatNames
  alias Randogeddon.Tracker.State.Views.FeedEvent

  # shared's MAX_CHEAT_PICKS and MAX_CHEAT_COPIES
  @max_picks 500
  @max_copies 99

  # The cheats that take several items or locations at once
  @actions [:item, :location]

  @typedoc "The name of the slot of a number; `nil`: there is none."
  @type name_of :: (integer() -> String.t() | nil)

  @typedoc "The slots' items and open locations by the slot's name; `nil`: there is no such slot."
  @type names :: %{optional(String.t()) => CheatNames.t() | nil}

  @doc "The most items or locations one cheat takes."
  @spec max_picks() :: pos_integer()
  def max_picks, do: @max_picks

  @doc "The most copies of one item in a cheat."
  @spec max_copies() :: pos_integer()
  def max_copies, do: @max_copies

  @doc """
  `request` with its slot by the name the game server knows: where it names the slot by its number, the name `name_of`
  gives for that number (its `slot` only said what was shown, an alias perhaps); a problem (400, `NO_SLOT`) where there
  is no such slot, as for an unknown name. Without a number, as it is.
  """
  @spec by_slot_number(CheatRequest.t(), name_of()) :: CheatRequest.t()
  def by_slot_number(%CheatRequest{number: nil} = request, _name_of), do: request
  def by_slot_number(%CheatRequest{number: number} = request, name_of), do: %{request | slot: named!(number, name_of)}

  defp named!(number, name_of) do
    case name_of.(number) do
      nil -> SessionProblemError.raise!(400, :no_slot, slot: number)
      name -> name
    end
  end

  @doc """
  `request`'s picks, each with its slot by the name the game server knows: its number's, else its own name, else the
  request's (by its number already). More than `max_picks/0` are refused before any is looked at.
  """
  @spec by_slot(CheatRequest.t(), name_of()) :: [CheatPick.t()]
  def by_slot(%CheatRequest{picks: picks, slot: slot}, name_of) do
    if Enum.count_until(picks, @max_picks + 1) > @max_picks,
      do: SessionProblemError.raise!(400, :too_many_picks, max: @max_picks)

    Enum.map(picks, &%{&1 | slot: slot_of(&1, slot, name_of), number: nil})
  end

  defp slot_of(%CheatPick{number: number}, _slot, name_of) when number != nil, do: named!(number, name_of)
  defp slot_of(%CheatPick{slot: nil}, slot, _name_of), do: slot
  defp slot_of(%CheatPick{slot: own}, slot, _name_of), do: if(String.trim(own) == "", do: slot, else: own)

  @doc "Refuses (400) an action that takes no several at once."
  @spec check_action!(FeedEvent.cheat_action()) :: :ok
  def check_action!(action) when action in @actions, do: :ok
  def check_action!(action), do: SessionProblemError.raise!(400, :cheat_picks_action, action: name(action))

  @doc "A cheat's action as shared's enum names it (`HINT_LOCATION`), for a refusal and the cheat log."
  @spec name(FeedEvent.cheat_action()) :: String.t()
  def name(action), do: action |> Atom.to_string() |> String.upcase()

  @doc """
  Every pick of a cheat for several (`action`: `:item` or `:location`; `picks` with their slots by name, `by_slot/2`)
  looked at before any is carried out, in the order asked. The first that fails refuses the whole cheat as the single
  cheat refuses it: its slot one of `names` (`nil`: no such slot; each slot's items and open locations, with the
  incoming ones where a location is checked to it) and of `cheat_slots`; an item of its game, 1 to `max_copies/0`
  copies; a location open in its slot, or one of the incoming ones where it is checked to the slot (`from`). Each value
  is matched with its list by `KnownNames` and planned by the name as the list has it. The same location twice is
  checked once; the same item twice for a slot is given as often as both say together (at most `max_copies/0`).
  """
  @spec plan(FeedEvent.cheat_action(), [CheatPick.t()], [String.t()], names()) :: [PlannedPick.t()]
  def plan(action, picks, cheat_slots, names) do
    :ok = check_action!(action)
    known = %{slots: IdSet.new(cheat_slots), names: names, lists: lists(action, picks, names)}

    # In the order asked (the newest first here), each by its world and value
    {order, planned} =
      Enum.reduce(picks, {[], %{}}, fn pick, {order, planned} ->
        found = planned!(action, pick, known)
        key = {found.world, found.value}

        case planned do
          %{^key => before} -> {order, %{planned | key => again(action, before, found)}}
          _new -> {[key | order], Map.put(planned, key, found)}
        end
      end)

    order |> Enum.reverse() |> Enum.map(&Map.fetch!(planned, &1))
  end

  defp again(:item, before, found), do: %{before | count: min(before.count + found.count, @max_copies)}
  defp again(:location, before, _found), do: before

  # The list each pick's value is looked up in, once for every slot (and world a location is checked in)
  defp lists(action, picks, names) do
    picks
    |> Enum.map(&{slot(&1), from(action, &1)})
    |> Enum.uniq()
    |> Enum.filter(fn {slot, _from} -> names[slot] != nil end)
    |> Map.new(fn {slot, from} -> {{slot, from}, KnownNames.new(list(action, names[slot], from))} end)
  end

  defp list(:item, names, _from), do: names.items
  defp list(:location, names, nil), do: names.locations
  defp list(:location, names, from), do: for(check <- names.incoming, check.world == from, do: check.location)

  defp slot(%CheatPick{slot: nil}), do: ""
  defp slot(%CheatPick{slot: slot}), do: slot

  # A location checked to the slot: one of another world's that holds an item for it
  defp from(:item, _pick), do: nil
  defp from(:location, pick), do: if(pick.from == pick.slot, do: nil, else: pick.from)

  defp planned!(action, pick, known) do
    slot = slot(pick)
    if known.names[slot] == nil, do: SessionProblemError.raise!(400, :no_slot, slot: slot)
    if not IdSet.member?(known.slots, slot), do: SessionProblemError.raise!(409, :slot_all_checked, slot: slot)
    found = known.lists |> Map.fetch!({slot, from(action, pick)}) |> KnownNames.find(pick.value)
    found!(action, pick, slot, found)
  end

  defp found!(:item, pick, slot, nil),
    do: SessionProblemError.raise!(400, :not_an_item, value: shown(pick.value), slot: slot)

  defp found!(:item, %{count: count}, _slot, value) when count < 1 or count > @max_copies,
    do: SessionProblemError.raise!(400, :cheat_copies, value: value, max: @max_copies)

  defp found!(:item, pick, slot, value), do: %PlannedPick{slot: slot, world: slot, value: value, count: pick.count}

  defp found!(:location, pick, slot, value) do
    world = world(from(:location, pick), slot)

    case value do
      nil -> SessionProblemError.raise!(400, :not_a_location, value: shown(pick.value), slot: world)
      value -> %PlannedPick{slot: slot, world: world, value: value}
    end
  end

  defp world(nil, slot), do: slot
  defp world(from, _slot), do: from

  @doc "What was asked, as a refusal shows it."
  @spec shown(String.t() | nil) :: String.t()
  def shown(nil), do: "–"

  def shown(value) do
    case String.trim(value) do
      "" -> "–"
      trimmed -> trimmed
    end
  end

  @doc """
  Sends `planned` to the console through `send` (`false`: no game server took it): the locations whose IDs `ids` has
  (by their world and name) in one command a world, `Commands.locations_a_command/0` at most, then one command a copy
  of an item, and one a location of the others (by name). Stops at the first that isn't taken or fails. What was done
  is given in the order asked.
  """
  @spec send_picks(
          FeedEvent.cheat_action(),
          [PlannedPick.t()],
          %{optional({String.t(), String.t()}) => integer()},
          (String.t() -> boolean())
        ) :: PicksSent.t()
  def send_picks(action, planned, ids, send) do
    {done, commands, ended} =
      action
      |> steps(planned, ids)
      |> Enum.reduce_while({%{}, [], []}, fn {command, picks}, {done, commands, _ended} ->
        case sent(command, send) do
          :taken -> {:cont, {Enum.reduce(picks, done, &Map.put(&2, key(&1), &1)), [command | commands], []}}
          ended -> {:halt, {done, commands, ended}}
        end
      end)

    done = Enum.flat_map(planned, &List.wrap(done[key(&1)]))
    struct!(%PicksSent{done: done, commands: Enum.reverse(commands)}, ended)
  end

  defp sent(command, send) do
    if send.(command), do: :taken, else: [stopped: true]
  rescue
    exception -> [stopped: true, failure: exception]
  end

  # Each command, with what is done once it is taken (an item as often as it went out until then)
  defp steps(action, planned, ids) do
    {by_id, others} = Enum.split_with(planned, &(action == :location and is_map_key(ids, key(&1))))
    by_id(by_id, ids) ++ Enum.flat_map(others, &copies(action, &1))
  end

  defp by_id(planned, ids) do
    for world <- planned |> Enum.map(& &1.world) |> Enum.uniq(),
        part <- planned |> Enum.filter(&(&1.world == world)) |> Enum.chunk_every(Commands.locations_a_command()) do
      {Commands.locations(world, Enum.map(part, &Map.fetch!(ids, key(&1)))), part}
    end
  end

  defp copies(action, pick) do
    command = Commands.command(action, pick.world, pick.value)
    Enum.map(1..pick.count//1, &{command, [%{pick | count: &1}]})
  end

  defp key(pick), do: {pick.world, pick.value}
end
