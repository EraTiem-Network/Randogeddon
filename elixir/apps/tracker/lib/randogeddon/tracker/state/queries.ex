defmodule Randogeddon.Tracker.State.Queries do
  @moduledoc """
  What the cheats, the admin panel and the routes ask the session's state: slots and locations by their names, the names
  a cheat can take, the locked worlds and their keys, the key locations to hand out, whether every world is done.
  """

  alias Randogeddon.Tracker.State.IdSet
  alias Randogeddon.Tracker.State.Lines.CheckedLocation
  alias Randogeddon.Tracker.State.Lines.SlotHint
  alias Randogeddon.Tracker.State.Logic
  alias Randogeddon.Tracker.State.Model
  alias Randogeddon.Tracker.State.Names
  alias Randogeddon.Tracker.State.Player
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.State.Views.AvailableNow
  alias Randogeddon.Tracker.State.Views.CheatNames
  alias Randogeddon.Tracker.State.Views.Handout

  @doc "`slot`'s location named `name`, checked or not; `nil`: it has none of that name (or there is no such slot)."
  @spec location_id(SessionState.t(), integer(), String.t()) :: integer() | nil
  def location_id(%SessionState{} = s, slot, name) do
    case SessionState.player(s, slot) do
      nil -> nil
      p -> p |> all_locations() |> Enum.find(&(Names.location_name(s, &1, slot) == name))
    end
  end

  # Its locations, checked or not: the missing ones first
  defp all_locations(p), do: Enum.uniq(IdSet.to_list(p.missing) ++ IdSet.to_list(p.checked))

  @doc """
  The IDs of the slot named `slot_name`'s locations named in `names`, checked or not, by name; a name it has no
  location of isn't in it, and nothing is for a slot that isn't there.
  """
  @spec location_ids(SessionState.t(), String.t(), [String.t()]) :: %{optional(String.t()) => integer()}
  def location_ids(%SessionState{} = s, slot_name, names) do
    case named(s, slot_name) do
      nil ->
        %{}

      p ->
        wanted = IdSet.new(names)

        p
        |> all_locations()
        |> Enum.map(&{Names.location_name(s, &1, p.slot), &1})
        |> Enum.filter(fn {name, _id} -> IdSet.member?(wanted, name) end)
        |> Map.new()
    end
  end

  @doc "`slot_name`'s locations not checked yet, by their IDs."
  @spec open_checks(SessionState.t(), String.t()) :: [CheckedLocation.t()]
  def open_checks(%SessionState{} = s, slot_name) do
    case named(s, slot_name) do
      nil -> []
      p -> for id <- IdSet.to_list(p.missing), do: %CheckedLocation{slot: p.slot, location: id}
    end
  end

  defp named(s, name), do: s |> SessionState.players() |> Enum.find(&(&1.name == name))

  @doc "The number of the slot named `slot_name`; `nil`: there is none of that name."
  @spec slot_number(SessionState.t(), String.t()) :: integer() | nil
  def slot_number(%SessionState{} = s, slot_name), do: Names.slot_named(s, slot_name)

  @doc "The names of `slot`'s game's items, as the data package has them; `nil`: no such slot."
  @spec item_names_of(SessionState.t(), integer()) :: [String.t()] | nil
  def item_names_of(%SessionState{} = s, slot) do
    case SessionState.player(s, slot) do
      nil -> nil
      p -> s.item_names |> Map.get(p.game, %{}) |> Map.values()
    end
  end

  @doc "`slot`'s game's item named `name`; `nil`: it has none of that name (or there is no such slot)."
  @spec item_id(SessionState.t(), integer(), String.t()) :: integer() | nil
  def item_id(%SessionState{} = s, slot, name) do
    case SessionState.player(s, slot) do
      nil -> nil
      p -> item_id_in(s, p.game, name)
    end
  end

  defp item_id_in(s, game, name) do
    Enum.find_value(Map.get(s.item_names, game, %{}), fn {id, item} -> if item == name, do: id end)
  end

  defp worlds(s), do: s |> SessionState.players() |> Enum.reject(&Model.lock_game?(&1.game))

  @doc "Every slot (the lock slot aside) has reached its goal or was released; `false` while no slot is known yet."
  @spec all_done?(SessionState.t()) :: boolean()
  def all_done?(%SessionState{} = s) do
    slots = worlds(s)
    slots != [] and Enum.all?(slots, &(goal?(&1) or &1.released_at != nil))
  end

  @doc "The slot names an admin can cheat for (not the lock slot, not a complete one)."
  @spec cheat_slots(SessionState.t()) :: [String.t()]
  def cheat_slots(%SessionState{} = s), do: for(p <- worlds(s), not Player.complete?(p), do: p.name)

  @doc "Every slot has checked all its locations: nothing is left to cheat."
  @spec every_check_done?(SessionState.t()) :: boolean()
  def every_check_done?(%SessionState{} = s) do
    slots = worlds(s)
    slots != [] and Enum.all?(slots, &Player.complete?/1)
  end

  @doc "For cheats: every item of the slot's game and the slot's locations not checked yet; `nil`: unknown slot."
  @spec cheat_names(SessionState.t(), String.t()) :: CheatNames.t() | nil
  def cheat_names(%SessionState{} = s, slot_name) do
    case world_named(s, slot_name) do
      nil ->
        nil

      p ->
        items = s.item_names |> Map.get(p.game, %{}) |> Map.values() |> Enum.sort()
        locations = p.missing |> IdSet.to_list() |> Enum.map(&Names.location_name(s, &1, p.slot)) |> Enum.sort()
        %CheatNames{items: items, locations: locations}
    end
  end

  defp world_named(s, name), do: Enum.find(worlds(s), &(&1.name == name))

  @doc """
  For the cheats' list: `slot_name`'s unchecked locations available now, by their names, from what its count of
  available checks is made of in the summary and the slot's details; `nil` for an unknown slot.
  """
  @spec available_now(SessionState.t(), String.t()) :: AvailableNow.t() | nil
  def available_now(%SessionState{} = s, slot_name) do
    case world_named(s, slot_name) do
      nil ->
        nil

      p ->
        open = IdSet.new(Player.open(p))
        pack = Logic.pack_shown_of(p, Logic.pack_available_of(s, p))
        ours = if p.available != nil, do: open_names(s, p, open, IdSet.to_list(p.available_locations))
        %AvailableNow{pack: pack && open_names(s, p, open, pack), ours: ours, asked: p.available_asked != nil}
    end
  end

  defp open_names(s, p, open, ids) do
    ids |> Enum.filter(&IdSet.member?(open, &1)) |> Enum.map(&Names.location_name(s, &1, p.slot)) |> Enum.sort()
  end

  @doc "Each world's locations not checked yet, by its name (the lock slots left out)."
  @spec open_locations(SessionState.t()) :: %{optional(String.t()) => [String.t()]}
  def open_locations(%SessionState{} = s) do
    Map.new(worlds(s), fn p -> {p.name, names_of(s, p, IdSet.to_list(p.missing))} end)
  end

  @doc "Each world's checked locations, by its name (the lock slots left out)."
  @spec checked_locations(SessionState.t()) :: %{optional(String.t()) => [String.t()]}
  def checked_locations(%SessionState{} = s) do
    Map.new(worlds(s), fn p -> {p.name, names_of(s, p, IdSet.to_list(p.checked))} end)
  end

  defp names_of(s, p, ids), do: ids |> Enum.map(&Names.location_name(s, &1, p.slot)) |> Enum.uniq() |> Enum.sort()

  @doc "Each world's hinted locations, by its name: where a hint says an item is, found or not."
  @spec hinted_locations(SessionState.t()) :: %{optional(String.t()) => [String.t()]}
  def hinted_locations(%SessionState{} = s), do: by_world(s, Map.keys(s.hints))

  @doc "Each world's locations whose copy was hinted by its slot alone, by its name (never shown)."
  @spec slot_hinted_locations(SessionState.t()) :: %{optional(String.t()) => [String.t()]}
  def slot_hinted_locations(%SessionState{} = s), do: by_world(s, Map.keys(s.slot_hints))

  defp by_world(s, keys) do
    keys
    |> Enum.flat_map(fn {finder, location} ->
      case SessionState.player(s, finder) do
        nil -> []
        p -> [{p.name, Names.location_name(s, location, finder)}]
      end
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Map.new(fn {world, names} -> {world, names |> Enum.uniq() |> Enum.sort()} end)
  end

  @doc """
  The copy of `item` for `receiver` at `location` of `finder` (slot names, as the spoiler log has them) by slots and
  IDs, for a hint of only its slot; `nil` when one of them isn't known. A key's receiver is the lock slot.
  """
  @spec slot_hint_of(SessionState.t(), String.t(), String.t(), String.t(), String.t()) :: SlotHint.t() | nil
  def slot_hint_of(%SessionState{} = s, receiver, finder, item, location) do
    with %Player{} = to <- named(s, receiver),
         %Player{} = from <- world_named(s, finder),
         at when at != nil <- Enum.find(all_locations(from), &(Names.location_name(s, &1, from.slot) == location)),
         id when id != nil <- receiver_item(s, to.slot, item) do
      %SlotHint{receiver: to.slot, finder: from.slot, item: id, location: at}
    else
      _none -> nil
    end
  end

  defp receiver_item(s, slot, item) do
    [Names.game_of(s, slot), "Archipelago"]
    |> Enum.reject(&is_nil/1)
    |> Enum.find_value(&item_id_in(s, &1, item))
  end

  @typedoc "An own hint still open: the slot and the item (as shown) it is for, and the slot that holds it."
  @type open_pick :: %{slot: String.t(), item: String.t(), finder: String.t()}

  @doc """
  The own hints of the account `by` (its ID) still open: the copy isn't found yet and someone still needs it (its slot
  isn't at its goal, a key's slots aren't all open).
  """
  @spec open_picks(SessionState.t(), String.t()) :: [open_pick()]
  def open_picks(%SessionState{} = s, by) do
    for %SlotHint{asked_by: ^by} = hint <- SessionState.slot_hints(s), open_pick?(s, hint) do
      %{
        slot: Names.receiver_name_of(s, hint.item, hint.receiver),
        item: Names.display_item_name(s, hint.item, hint.receiver),
        finder: Names.player_name(s, hint.finder)
      }
    end
  end

  defp open_pick?(s, hint) do
    finder = SessionState.player(s, hint.finder)
    (finder == nil or not IdSet.member?(finder.checked, hint.location)) and needed?(s, hint)
  end

  defp needed?(s, %SlotHint{receiver: receiver, item: item}) do
    if Names.lock_slot?(s, receiver),
      do: s |> Names.locked_slots(Names.item_name(s, item, receiver)) |> Enum.any?(&still_locked?(s, &1)),
      else: not goal?(SessionState.player(s, receiver))
  end

  defp goal?(nil), do: false
  defp goal?(%Player{} = p), do: p.status == Model.goal_status() or p.goal_at != nil

  @doc "The slots not at their goal yet, by name: the ones that still need their items."
  @spec unfinished_slots(SessionState.t()) :: [String.t()]
  def unfinished_slots(%SessionState{} = s), do: for(p <- worlds(s), not goal?(p), do: p.name)

  @doc "`slot`'s game and the names of all its locations, checked ones and the ones left; `nil`: no such slot."
  @spec locations_of(SessionState.t(), integer()) :: {String.t(), [String.t()]} | nil
  def locations_of(%SessionState{} = s, slot) do
    case SessionState.player(s, slot) do
      nil -> nil
      p -> {p.game, names_of(s, p, all_locations(p))}
    end
  end

  @doc """
  The slots still locked, for the lock cheats: each one's name, its key, and the lock slot that gets the key (by their
  names).
  """
  @spec locked_slots(SessionState.t()) :: [{String.t(), String.t(), String.t()}]
  def locked_slots(%SessionState{} = s) do
    case s |> Names.lock_slots() |> Enum.map(&SessionState.player(s, &1)) |> Enum.find(&(&1 != nil)) do
      nil ->
        []

      lock_slot ->
        Enum.flat_map(worlds(s), &locked_world(s, &1, lock_slot))
    end
  end

  defp locked_world(s, p, lock_slot) do
    case Names.lock_of(s, p.slot) do
      %{unlocked: false, key: key} -> [{p.name, key, lock_slot.name}]
      _open -> []
    end
  end

  @doc "Whether `slot` is still locked: it starts locked and none of its keys is found yet."
  @spec still_locked?(SessionState.t(), integer()) :: boolean()
  def still_locked?(%SessionState{} = s, slot), do: match?(%{unlocked: false}, Names.lock_of(s, slot))

  @doc "The keys that open `slot_name`'s world (raw names, as the lock slot's data has them)."
  @spec keys_to(SessionState.t(), String.t()) :: [String.t()]
  def keys_to(%SessionState{locks: locks}, slot_name), do: for({key, worlds} <- locks, slot_name in worlds, do: key)

  @doc "The names of the worlds that `key_name` opens, for a key hint's refusal (`Key to ...`)."
  @spec key_display_name(SessionState.t(), String.t(), String.t()) :: String.t()
  def key_display_name(%SessionState{} = s, key_name, lock_slot_name) do
    with lock_slot when lock_slot != nil <- Names.slot_named(s, lock_slot_name),
         game when game != nil <- Names.game_of(s, lock_slot),
         id when id != nil <- item_id_in(s, game, key_name) do
      Names.display_item_name(s, id, lock_slot)
    else
      _none -> key_name
    end
  end

  @doc """
  The items to hand out now: the locations of the keys the Lockageddon slot received that the room doesn't show
  checked and the tracker hasn't had checked yet.
  """
  @spec handouts_due(SessionState.t()) :: [Handout.t()]
  def handouts_due(%SessionState{} = s) do
    with [slot | _rest] <- Names.lock_slots(s),
         %Player{} = p <- SessionState.player(s, slot),
         true <- p.game == Model.lockageddon_game() do
      received = IdSet.new(Enum.map(p.items, &Names.item_name(s, &1.item, slot)))

      for {location, key} <- Enum.sort(s.key_locations),
          IdSet.member?(received, key),
          not IdSet.member?(p.checked, location),
          not IdSet.member?(s.handouts_sent, location),
          do: %Handout{slot_name: p.name, location: location}
    else
      _none -> []
    end
  end
end
