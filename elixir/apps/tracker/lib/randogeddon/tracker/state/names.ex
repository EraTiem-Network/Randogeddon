defmodule Randogeddon.Tracker.State.Names do
  @moduledoc """
  How the session's state names what it knows (SessionState.kt's names): a slot by its alias (0 is the server), items
  and locations in their owner's game (or Archipelago's), a key of the lock slot by the worlds it opens
  (`KeyNames`), a world's lock and what is known of its key.
  """

  alias Randogeddon.Tracker.State.IdSet
  alias Randogeddon.Tracker.State.KeyNames
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.State.Views.LockInfo

  @doc "The slots of the lock games: they hold keys, they are not worlds anyone plays."
  @spec lock_slots(SessionState.t()) :: [integer()]
  def lock_slots(%SessionState{lock_slots: slots}), do: IdSet.to_list(slots)

  @doc "Whether `slot` is one of the lock games' slots."
  @spec lock_slot?(SessionState.t(), integer() | nil) :: boolean()
  def lock_slot?(%SessionState{lock_slots: slots}, slot), do: IdSet.member?(slots, slot)

  @doc "`slot`'s name as the feed shows it: its alias, a group's name, `Player N`; 0 is the server."
  @spec player_name(SessionState.t(), integer()) :: String.t()
  def player_name(_s, 0), do: "Server"

  def player_name(%SessionState{} = s, slot) do
    case Map.fetch(s.players, slot) do
      {:ok, player} -> player.alias
      :error -> group_field(s, slot, 0) || "Player #{slot}"
    end
  end

  @doc "`slot`'s game (a group's too); `nil`: not known."
  @spec game_of(SessionState.t(), integer()) :: String.t() | nil
  def game_of(%SessionState{} = s, slot) do
    case Map.fetch(s.players, slot) do
      {:ok, player} -> player.game
      :error -> group_field(s, slot, 1)
    end
  end

  defp group_field(s, slot, field) do
    case Map.fetch(s.groups, slot) do
      {:ok, group} -> elem(group, field)
      :error -> nil
    end
  end

  @doc "`item` named in its owner's game, or in Archipelago's; `Item N` without."
  @spec item_name(SessionState.t(), integer(), integer()) :: String.t()
  def item_name(%SessionState{} = s, item, owner), do: lookup(s, s.item_names, item, owner) || "Item #{item}"

  @doc "`location` named in its owner's game, or in Archipelago's; `Location N` without."
  @spec location_name(SessionState.t(), integer(), integer()) :: String.t()
  def location_name(%SessionState{} = s, location, owner),
    do: lookup(s, s.location_names, location, owner) || "Location #{location}"

  defp lookup(s, names, id, owner) do
    [game_of(s, owner), "Archipelago"]
    |> Enum.reject(&is_nil/1)
    |> Enum.find_value(fn game -> names |> Map.get(game, %{}) |> Map.get(id) end)
  end

  @doc "The worlds' names `key_name` opens (raw, as the lock slot's data has them)."
  @spec lock_worlds(SessionState.t(), String.t()) :: [String.t()]
  def lock_worlds(%SessionState{locks: locks}, key_name) do
    case List.keyfind(locks, key_name, 0) do
      {_key, worlds} -> worlds
      nil -> []
    end
  end

  @doc "The slots of the worlds that `key_name` opens (one, but a SyncLock's key opens several)."
  @spec locked_slots(SessionState.t(), String.t()) :: [integer()]
  def locked_slots(%SessionState{} = s, key_name) do
    s |> lock_worlds(key_name) |> Enum.map(&slot_named(s, &1)) |> Enum.reject(&is_nil/1)
  end

  @doc "The number of the slot named `name` (its name, not its alias); `nil`: none."
  @spec slot_named(SessionState.t(), String.t()) :: integer() | nil
  def slot_named(%SessionState{} = s, name) do
    case s |> SessionState.players() |> Enum.find(&(&1.name == name)) do
      nil -> nil
      player -> player.slot
    end
  end

  @doc """
  Keys are shown as `Key to <world>` (`KeyNames`: the game's own word, the plural and the worlds of a SyncLock's key;
  `Key 2 to <world>` when the world has several keys) instead of the apworld's generic name.
  """
  @spec display_item_name(SessionState.t(), integer(), integer()) :: String.t()
  def display_item_name(%SessionState{} = s, item, owner) do
    name = item_name(s, item, owner)

    case lock_slot?(s, owner) && locked_slots(s, name) do
      opened when is_list(opened) and opened != [] -> key_name(s, name, opened)
      _other -> name
    end
  end

  # Its place among the keys of the very same worlds, when there are several
  defp key_name(s, name, opened) do
    worlds = lock_worlds(s, name)
    same = for {key, ^worlds} <- s.locks, do: key
    number = if length(same) > 1, do: Enum.find_index(same, &(&1 == name)) + 1
    KeyNames.of(Enum.map(opened, &player_name(s, &1)), Enum.map(opened, &game_of(s, &1)), number)
  end

  @doc "A key is \"for\" the worlds it unlocks, not for the lock slot that technically receives it."
  @spec receiver_name_of(SessionState.t(), integer(), integer()) :: String.t()
  def receiver_name_of(%SessionState{} = s, item, receiver) do
    case lock_slot?(s, receiver) && locked_slots(s, item_name(s, item, receiver)) do
      worlds when is_list(worlds) and worlds != [] -> worlds |> Enum.map(&player_name(s, &1)) |> KeyNames.list()
      _other -> player_name(s, receiver)
    end
  end

  @doc """
  The lock of `slot`, if it starts locked: the key and whether, by whom and where it was found. With several keys any
  one opens the world: the key found, else the one hinted, else the first.
  """
  @spec lock_of(SessionState.t(), integer()) :: LockInfo.t() | nil
  def lock_of(%SessionState{} = s, slot) do
    with %{name: name} <- SessionState.player(s, slot),
         [_first | _rest] = keys <- for({key, worlds} <- s.locks, name in worlds, do: key) do
      found_lock(s, name, keys) || hinted_lock(s, keys)
    else
      _none -> nil
    end
  end

  defp found_lock(s, name, keys) do
    Enum.find_value(lock_slots(s), fn lock_slot ->
      with %{} = player <- SessionState.player(s, lock_slot),
           {item, key} <- Enum.find_value(player.items, &received_key(s, &1, keys, lock_slot)) do
        found = Enum.find(s.events, &(&1.type == :unlock and &1.item == item.item and &1.receiver == lock_slot))

        %LockInfo{
          key: key,
          unlocked: true,
          found_by: player_name(s, item.player),
          found_at: found && found.ts,
          by_server: IdSet.member?(s.unlocked_by_server, name)
        }
      else
        _none -> nil
      end
    end)
  end

  defp received_key(s, item, keys, lock_slot) do
    name = item_name(s, item.item, lock_slot)
    if name in keys, do: {item, name}
  end

  defp hinted_lock(s, keys) do
    hint = Enum.find(SessionState.hints(s), &lock_hint?(s, &1.receiving_player, &1.item, keys))
    by_slot = if hint, do: nil, else: slot_hinted_key(s, keys)

    cond do
      by_slot ->
        # A key hinted by its slot alone: the world that holds it, never its location
        world = player_name(s, by_slot.finder)
        key = item_name(s, by_slot.item, by_slot.receiver)
        %LockInfo{key: key, unlocked: false, hinted_at: world, hint_slot: world}

      hint ->
        location = location_name(s, hint.location, hint.finding_player)
        world = player_name(s, hint.finding_player)

        %LockInfo{
          key: item_name(s, hint.item, hint.receiving_player),
          unlocked: false,
          hinted_at: "#{location} (in #{world})",
          hint_location: location,
          hint_slot: world
        }

      true ->
        %LockInfo{key: hd(keys), unlocked: false}
    end
  end

  defp slot_hinted_key(s, keys) do
    s
    |> SessionState.slot_hints()
    |> Enum.reject(&Map.has_key?(s.hints, {&1.finder, &1.location}))
    |> Enum.find(&lock_hint?(s, &1.receiver, &1.item, keys))
  end

  defp lock_hint?(s, receiver, item, keys), do: lock_slot?(s, receiver) and item_name(s, item, receiver) in keys
end
