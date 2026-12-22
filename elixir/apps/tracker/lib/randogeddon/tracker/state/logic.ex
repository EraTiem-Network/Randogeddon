defmodule Randogeddon.Tracker.State.Logic do
  @moduledoc """
  The two logics that count a slot's available checks, as the session's state asks and hears them (SessionState.kt):
  the session's own (the gateway's logic: what to ask it, `on_available/5` its answer, the chain of what blocks a
  check by names) and the pack's (PopTracker's: the open checks to judge, `on_pack_count/3` its judgement, a slot's
  last known items), and which of them counts a slot (`available_by_of/2`: the slot's choice where both know it).
  """

  alias Randogeddon.Core.Models.AvailableAnswer
  alias Randogeddon.Core.Models.AvailableSlot
  alias Randogeddon.Core.Models.BlockedCheck
  alias Randogeddon.Core.Models.BlockedItem
  alias Randogeddon.Core.Models.BlockedItemFound
  alias Randogeddon.Core.Models.LocksFound
  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Tracker.State.IdSet
  alias Randogeddon.Tracker.State.Model
  alias Randogeddon.Tracker.State.Names
  alias Randogeddon.Tracker.State.PackCount
  alias Randogeddon.Tracker.State.Player
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.State.Views.BlockedItemStep
  alias Randogeddon.Tracker.State.Views.BlockedNeed
  alias Randogeddon.Tracker.State.Views.BlockedStep
  alias Randogeddon.Tracker.State.Views.LockInfo

  @progression 1
  @item_events [:item, :handout, :unlock, :hint]

  @doc """
  `player`'s own progression locations, the checked ones, and of those the ones meant for others; `nil` until
  scouted.
  """
  @spec progression_checks(SessionState.t(), Player.t()) ::
          %{locations: integer(), checked: integer(), sent: integer()} | nil
  def progression_checks(%SessionState{} = s, %Player{} = p) do
    if IdSet.member?(s.scouted, p.slot) do
      own = Map.get(s.progression_placements, p.slot, %{})
      checked = Enum.filter(own, fn {location, _receiver} -> IdSet.member?(p.checked, location) end)
      sent = Enum.count(checked, fn {_location, receiver} -> receiver != p.slot end)
      %{locations: map_size(own), checked: length(checked), sent: sent}
    end
  end

  @doc "Progression items `player` received from a location (not the starting inventory, not a cheat's)."
  @spec progression_received(Player.t()) :: non_neg_integer()
  def progression_received(%Player{items: items}) do
    Enum.count(items, &(&1.location >= 0 and Bitwise.band(&1.flags, @progression) != 0))
  end

  @doc """
  The slots to ask the session's logic about: those whose items or checks changed since it was last asked about them.
  Every slot is asked again when the lock slot received another key (`locks_found/1`).
  """
  @spec available_asks(SessionState.t()) :: [AvailableSlot.t()]
  def available_asks(%SessionState{} = s) do
    keys = keys_found(locks_found(s))

    Enum.filter(logic_slots(s), fn a ->
      SessionState.player(s, a.slot).available_asked != {length(a.items), length(a.checked), keys}
    end)
  end

  defp keys_found(nil), do: 0
  defp keys_found(%LocksFound{items: items}), do: length(items)

  @doc """
  Every slot the session's logic is asked about (not the lock slots), with what it received (without the starting
  inventory: the logic has it) and checked.
  """
  @spec logic_slots(SessionState.t()) :: [AvailableSlot.t()]
  def logic_slots(%SessionState{} = s) do
    for p <- SessionState.players(s), logic_slot?(s, p) do
      %AvailableSlot{slot: p.slot, items: own_items(p), checked: IdSet.to_list(p.checked)}
    end
  end

  defp logic_slot?(s, p), do: not Names.lock_slot?(s, p.slot) and not Model.lock_game?(p.game)

  defp own_items(p), do: for(item <- p.items, item.location != Model.starting_inventory(), do: item.item)

  @doc """
  The keys found, given with every question to the logic so that a world whose key was found is open there: the lock
  slot and the item IDs it received (without its starting inventory); `nil`: the session has no locks.
  """
  @spec locks_found(SessionState.t()) :: LocksFound.t() | nil
  def locks_found(%SessionState{} = s) do
    case Names.lock_slots(s) do
      [] -> nil
      [slot | _rest] -> %LocksFound{slot: slot, items: s |> SessionState.player(slot) |> own_items_of()}
    end
  end

  defp own_items_of(nil), do: []
  defp own_items_of(player), do: own_items(player)

  @doc "The slots whose map the logic wasn't asked for since it was built."
  @spec maps_wanted(SessionState.t()) :: [integer()]
  def maps_wanted(%SessionState{} = s) do
    for p <- SessionState.players(s), logic_slot?(s, p), p.map == nil, not p.map_asked, do: p.slot
  end

  @doc """
  The logic's `answer` to `asked` (with the keys found, `locks`): each slot's available checks (`nil`: no answer for
  it), whether its goal is in reach, whether its rebuild fits the seed, and the maps of the slots in `maps`.
  """
  @spec on_available(SessionState.t(), [AvailableSlot.t()], AvailableAnswer.t(), [integer()], LocksFound.t() | nil) ::
          SessionState.t()
  def on_available(%SessionState{} = s, asked, %AvailableAnswer{} = answer, maps \\ [], locks \\ nil) do
    keys = keys_found(locks)

    s =
      Enum.reduce(asked, s, fn a, s -> SessionState.update_player(s, a.slot, &answered(&1, a, answer, keys)) end)

    s = Enum.reduce(maps, s, fn slot, s -> SessionState.update_player(s, slot, &%{&1 | map_asked: true}) end)
    s = Enum.reduce(answer.maps, s, fn {slot, map}, s -> SessionState.update_player(s, slot, &%{&1 | map: map}) end)
    SessionState.touch(s)
  end

  defp answered(p, a, answer, keys) do
    p = %{
      p
      | available: Map.get(answer.available, a.slot),
        finishable: Map.get(answer.finishable, a.slot),
        region_needs: Map.get(answer.needs, a.slot, %{}),
        logic_mismatch: Map.get(answer.mismatches, a.slot),
        available_asked: {length(a.items), length(a.checked), keys}
    }

    p =
      case Map.fetch(answer.locations, a.slot) do
        {:ok, locations} -> %{p | available_locations: IdSet.new(locations)}
        :error -> p
      end

    case Map.fetch(answer.regions, a.slot) do
      {:ok, regions} -> %{p | reached_regions: IdSet.new(regions)}
      :error -> p
    end
  end

  @doc "The logic was built again: every slot is asked anew (its map too, kept until then)."
  @spec forget_available_asks(SessionState.t()) :: SessionState.t()
  def forget_available_asks(%SessionState{} = s) do
    SessionState.update_players(s, &%{&1 | available_asked: nil, map_asked: false})
  end

  @doc """
  Every slot's game and the names of its open checks, for the pack's own logic: only the slots it counts
  (`pack_counts?/3`).
  """
  @spec open_checks(SessionState.t()) :: %{optional(integer()) => {String.t(), [String.t()]}}
  def open_checks(%SessionState{} = s) do
    for p <- SessionState.players(s), pack_counts?(s, p), into: %{} do
      {p.slot, {p.game, p |> Player.open() |> Enum.map(&Names.location_name(s, &1, p.slot)) |> Enum.uniq()}}
    end
  end

  @doc """
  Whether the pack's own logic counts `player`'s available checks: not for a slot of the lock games, nor for one still
  locked (`lock`: its key not found).
  """
  @spec pack_counts?(SessionState.t(), Player.t(), LockInfo.t() | nil | :unknown) :: boolean()
  def pack_counts?(%SessionState{} = s, %Player{} = p, lock \\ :unknown) do
    lock = if lock == :unknown, do: Names.lock_of(s, p.slot), else: lock
    logic_slot?(s, p) and not match?(%LockInfo{unlocked: false}, lock)
  end

  @doc "`player`'s available checks by its pack where the pack counts them; else `nil`."
  @spec pack_available_of(SessionState.t(), Player.t(), LockInfo.t() | nil | :unknown) :: [integer()] | nil
  def pack_available_of(%SessionState{} = s, %Player{} = p, lock \\ :unknown) do
    if pack_counts?(s, p, lock), do: Player.pack_available(p)
  end

  @doc """
  Which logic counts `player`'s available checks where both know them: the pack counts them and the session's logic
  knows its count; then its choice (the pack's unless chosen otherwise). `nil`: there is nothing to choose.
  """
  @spec available_by_of(Player.t(), [integer()] | nil) :: :pack | :ours | nil
  def available_by_of(%Player{} = p, pack_available) do
    if pack_available != nil and p.available != nil, do: p.available_by || :pack
  end

  @doc "`player`'s available checks by its pack where they are its count; else `nil` (the session's logic counts)."
  @spec pack_shown_of(Player.t(), [integer()] | nil) :: [integer()] | nil
  def pack_shown_of(%Player{} = p, pack_available) do
    if pack_available != nil and available_by_of(p, pack_available) != :ours, do: pack_available
  end

  @doc "`slot`'s name as the game server knows it (not its alias); `nil`: no such slot (or a lock slot)."
  @spec slot_name(SessionState.t(), integer()) :: String.t() | nil
  def slot_name(%SessionState{} = s, slot) do
    case SessionState.player(s, slot) do
      %Player{} = p -> if logic_slot?(s, p), do: p.name
      nil -> nil
    end
  end

  @doc """
  `slot`'s choice of the logic that counts its available checks, only where both know them: `nil` where it hasn't
  both (or there is no such slot), nothing changed; `true`: the choice changed (a new version), `false`: it was so.
  """
  @spec choose_available_by(SessionState.t(), integer(), :pack | :ours) :: {SessionState.t(), boolean() | nil}
  def choose_available_by(%SessionState{} = s, slot, by) do
    with %Player{} = p <- SessionState.player(s, slot),
         before when before != nil <- available_by_of(p, pack_available_of(s, p)) do
      s = SessionState.update_player(s, slot, &%{&1 | available_by: by})
      if before == by, do: {s, false}, else: {SessionState.touch(s), true}
    else
      _none -> {s, nil}
    end
  end

  @doc """
  What the background question for `slot`'s pack logic gave (`PackCount`): a live judgement, the last one kept as not
  live, or none. A new version only where something changed.
  """
  @spec on_pack_count(SessionState.t(), integer(), PackCount.t()) :: SessionState.t()
  def on_pack_count(%SessionState{} = s, slot, count) do
    case SessionState.player(s, slot) do
      nil -> s
      p -> pack_counted(s, p, count)
    end
  end

  defp pack_counted(s, p, {:live, %{judged: judged, reachable: reachable}}) do
    ids = location_ids_by_name(s, p)
    judged = judged |> Enum.map(&Map.get(ids, &1)) |> Enum.reject(&is_nil/1) |> IdSet.new()
    reachable = reachable |> Enum.map(&Map.get(ids, &1)) |> Enum.reject(&is_nil/1) |> IdSet.new()

    if p.pack_judged == judged and p.pack_reachable == reachable and p.pack_live do
      s
    else
      s
      |> SessionState.update_player(p.slot, &%{&1 | pack_judged: judged, pack_reachable: reachable, pack_live: true})
      |> SessionState.touch()
    end
  end

  defp pack_counted(s, %Player{pack_judged: judged, pack_live: live} = p, :kept) when judged != nil and live do
    s |> SessionState.update_player(p.slot, &%{&1 | pack_live: false}) |> SessionState.touch()
  end

  defp pack_counted(s, %Player{pack_judged: judged} = p, :dropped) when judged != nil do
    s |> SessionState.update_player(p.slot, &drop_pack/1) |> SessionState.touch()
  end

  defp pack_counted(s, _p, _count), do: s

  # Its locations by name (a name of several: the last one, as Kotlin's `associateBy`)
  defp location_ids_by_name(s, p) do
    (IdSet.to_list(p.missing) ++ IdSet.to_list(p.checked))
    |> Map.new(&{Names.location_name(s, &1, p.slot), &1})
  end

  defp drop_pack(p), do: %{p | pack_judged: nil, pack_reachable: %{}, pack_live: false}

  @doc "No PopTracker reports now for any slot: the counts kept are the last known."
  @spec pack_not_live(SessionState.t()) :: SessionState.t()
  def pack_not_live(%SessionState{} = s) do
    live = for p <- SessionState.players(s), p.pack_judged != nil and p.pack_live, do: p.slot
    each_then_touch(s, live, &%{&1 | pack_live: false})
  end

  # Each of `slots` changed by `fun`, one new version for all; none: nothing
  defp each_then_touch(s, [], _fun), do: s

  defp each_then_touch(s, slots, fun) do
    slots |> Enum.reduce(s, &SessionState.update_player(&2, &1, fun)) |> SessionState.touch()
  end

  @doc """
  The pack counts of the slots whose game isn't one of `games` go, and those of the slots the pack doesn't count (one
  still locked).
  """
  @spec drop_packs_other_than(SessionState.t(), [String.t()]) :: SessionState.t()
  def drop_packs_other_than(%SessionState{} = s, games) do
    gone =
      for p <- SessionState.players(s),
          p.pack_judged != nil and (p.game not in games or not pack_counts?(s, p)),
          do: p.slot

    each_then_touch(s, gone, &drop_pack/1)
  end

  @doc """
  What `slot`'s PopTracker reported: a running one's items, where it reported some, are the slot's last known ones
  from now on. None for a slot the pack doesn't count. Nothing every viewer hears of (no new version).
  """
  @spec on_pack_items(SessionState.t(), integer(), PopTrackerReport.t()) :: SessionState.t()
  def on_pack_items(%SessionState{} = s, slot, %PopTrackerReport{} = report) do
    with %Player{} = p <- SessionState.player(s, slot),
         true <- pack_counts?(s, p),
         %PopTrackerReport{} = items <- PackCount.last_items_of(report) do
      SessionState.update_player(s, slot, &%{&1 | pack_items: items})
    else
      _none -> s
    end
  end

  @doc "`slot`'s last known items; `nil`: none known, or a slot the pack doesn't count."
  @spec last_pack_items(SessionState.t(), integer()) :: PopTrackerReport.t() | nil
  def last_pack_items(%SessionState{} = s, slot) do
    case SessionState.player(s, slot) do
      %Player{} = p -> if pack_counts?(s, p), do: p.pack_items
      nil -> nil
    end
  end

  @doc "Every slot's last known items, by slot."
  @spec last_pack_items(SessionState.t()) :: %{optional(integer()) => PopTrackerReport.t()}
  def last_pack_items(%SessionState{} = s) do
    for p <- SessionState.players(s), p.pack_items != nil, pack_counts?(s, p), into: %{}, do: {p.slot, p.pack_items}
  end

  @doc """
  The last known items of the slots whose game's pack in use (`packs`: game to the pack's ID) isn't the one they are
  of go, and those of the slots the pack doesn't count.
  """
  @spec drop_pack_items_other_than(SessionState.t(), %{optional(String.t()) => String.t()}) :: SessionState.t()
  def drop_pack_items_other_than(%SessionState{} = s, packs) do
    SessionState.update_players(s, fn p ->
      if p.pack_items != nil and (Map.get(packs, p.game) != p.pack_items.pack or not pack_counts?(s, p)),
        do: %{p | pack_items: nil},
        else: p
    end)
  end

  @doc """
  The logic's `check` of what blocks a check, by names: each check's slot by its name and game, its location's name
  only where `checks` asks for them (the check asked about, `top`, always), each item by its name in its own slot
  with its flags where they are at hand.
  """
  @spec blocked_step(SessionState.t(), BlockedCheck.t(), boolean(), boolean()) :: BlockedStep.t()
  def blocked_step(%SessionState{} = s, %BlockedCheck{} = check, checks, top \\ true) do
    %BlockedStep{
      slot: check.slot,
      slot_name: Names.player_name(s, check.slot),
      game: Names.game_of(s, check.slot) || "",
      location: if(checks or top, do: Names.location_name(s, check.location, check.slot)),
      state: check.state,
      by: check.by,
      needs: Enum.map(check.needs, &blocked_need(s, &1, checks)),
      more: check.more,
      enough: check.enough,
      note: check.note,
      ref: check.ref,
      again: check.again
    }
  end

  @doc "The logic's `found` about where an item of `slot` still lies, by names."
  @spec blocked_item_step(SessionState.t(), integer(), BlockedItemFound.t(), boolean()) :: BlockedItemStep.t()
  def blocked_item_step(%SessionState{} = s, slot, %BlockedItemFound{} = found, checks) do
    %BlockedItemStep{
      slot: slot,
      slot_name: Names.player_name(s, slot),
      game: Names.game_of(s, slot) || "",
      need: blocked_need(s, found.item, checks),
      placed: found.placed
    }
  end

  defp blocked_need(s, %BlockedItem{} = need, checks) do
    %BlockedNeed{
      item: Names.display_item_name(s, need.item, need.player),
      flags: item_flags(s, need.item, need.player, need.at),
      player_name: Names.player_name(s, need.player),
      at: Enum.map(need.at, &blocked_step(s, &1, checks, false)),
      copies: need.copies
    }
  end

  # The flags of `item` for `receiver`, as the feed has them: from a copy it received, a feed line or a hint of one,
  # the lock slots' scouting of one of `at`, or the scouting of the progression items there; 0 where none is at hand
  defp item_flags(s, item, receiver, at) do
    received_flags(s, item, receiver) || feed_flags(s, item, receiver) || hint_flags(s, item, receiver) ||
      Enum.find_value(at, &place_flags(s, item, receiver, &1)) || 0
  end

  defp received_flags(s, item, receiver) do
    with %Player{items: items} <- SessionState.player(s, receiver),
         %{flags: flags} <- Enum.find(items, &(&1.item == item)) do
      flags
    else
      _none -> nil
    end
  end

  defp feed_flags(s, item, receiver) do
    case Enum.find(s.events, &(&1.item == item and &1.receiver == receiver and &1.type in @item_events)) do
      nil -> nil
      event -> event.flags
    end
  end

  defp hint_flags(s, item, receiver) do
    case Enum.find(SessionState.hints(s), &(&1.item == item and &1.receiving_player == receiver)) do
      nil -> nil
      hint -> hint.item_flags
    end
  end

  defp place_flags(s, item, receiver, place) do
    scouted = Names.lock_slot?(s, place.slot) && Map.get(s.lock_scouted, place.location)
    placed = s.progression_placements |> Map.get(place.slot, %{}) |> Map.get(place.location)

    cond do
      match?(%{item: ^item, player: ^receiver}, scouted) -> scouted.flags
      placed == receiver -> @progression
      true -> nil
    end
  end
end
