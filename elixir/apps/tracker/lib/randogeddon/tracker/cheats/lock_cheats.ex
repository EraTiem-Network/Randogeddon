defmodule Randogeddon.Tracker.Cheats.LockCheats do
  @moduledoc """
  The cheats for a locked slot: its key's location checked (*Unlock*: the key comes from that world, the lock says the
  server did it; without the placements the key given to the lock slot), or hinted. Logged and shown under the locked
  slot, with where the key was. Without the spoiler log's placements a hint can't say where a key is: refused, so no
  location is ever revealed.
  """

  alias Randogeddon.Tracker.Cheats.Carrying
  alias Randogeddon.Tracker.Cheats.CheatRequest
  alias Randogeddon.Tracker.Cheats.Commands
  alias Randogeddon.Tracker.Cheats.Hints
  alias Randogeddon.Tracker.Cheats.Source
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Spoiler.Placements.Placement
  alias Randogeddon.Tracker.State.Feed
  alias Randogeddon.Tracker.State.Lines.SlotHint
  alias Randogeddon.Tracker.State.Queries

  @actions [:key_location, :key_hint, :unlock]

  @typedoc "A slot still locked: its key, and where that lies (not checked yet; `nil` without the placements)."
  @type locked :: %{
          slot: String.t(),
          key: String.t(),
          key_location: String.t() | nil,
          key_world: String.t() | nil
        }

  # A locked slot's name, its key, the lock slot that gets the key
  @typep lock :: {String.t(), String.t(), String.t()}

  @doc "The cheats for a locked slot: no item or location to pick."
  @spec actions() :: [atom()]
  def actions, do: @actions

  @doc "The slots still locked, each with where its key lies, if the spoiler log says."
  @spec locked(Source.t(), LiveSession.t()) :: [locked()]
  def locked(source, live) do
    locks = Source.read(source, live, &Queries.locked_slots/1)
    keys = key_placements(source, live, locks)

    for {slot, key, _lock_slot} <- locks, do: Map.merge(%{slot: slot, key: key}, lies(keys[slot]))
  end

  defp lies(nil), do: %{key_location: nil, key_world: nil}
  defp lies(%Placement{} = at), do: %{key_location: at.location, key_world: at.finder}

  # Where each of the locks' keys lies, by the locked slot: the placement of its key for the lock slot, at a location
  # not checked yet (none without the spoiler log's placements)
  @spec key_placements(Source.t(), LiveSession.t(), [lock()]) :: %{optional(String.t()) => Placement.t()}
  defp key_placements(_source, _live, []), do: %{}

  defp key_placements(source, live, locks) do
    open = Source.locations(source, live, :open)
    lock_slots = locks |> Enum.map(&elem(&1, 2)) |> Enum.uniq()
    placed = Map.new(lock_slots, &{&1, open_keys(source, live, &1, open)})

    for {slot, key, lock_slot} <- locks, at = placed[lock_slot][key], into: %{}, do: {slot, at}
  end

  # The first open placement of each key for the lock slot
  defp open_keys(source, live, lock_slot, open) do
    source
    |> Source.placed(live, lock_slot)
    |> or_none()
    |> Enum.filter(&Hints.at?(open, &1))
    |> Enum.reduce(%{}, &Map.put_new(&2, &1.item, &1))
  end

  # Without the spoiler log's placements: none
  defp or_none(nil), do: []
  defp or_none(placed), do: placed

  @doc "Runs a cheat for the locked slot `request` names (409, `NO_SLOT`, for one that isn't locked)."
  @spec run(Source.t(), LiveSession.t(), CheatRequest.t(), Carrying.by()) :: :ok
  def run(source, live, %CheatRequest{action: action, slot: slot} = request, by) do
    locks = Source.read(source, live, &Queries.locked_slots/1)

    case Enum.find(locks, fn {name, _key, _lock_slot} -> name == slot end) do
      nil -> SessionProblemError.raise!(409, :no_slot, slot: slot)
      lock when action == :key_hint -> hint(source, live, lock, request.detail, by)
      lock -> check(source, live, lock, action, by)
    end
  end

  defp check(source, live, {slot, key, lock_slot} = lock, action, by) do
    {command, shown} =
      case key_placements(source, live, [lock])[slot] do
        %Placement{} = at -> {Commands.command(action, at.finder, at.location), where(at)}
        # Unlock without the placements: the key straight to the lock slot
        nil when action == :unlock -> {Commands.give(lock_slot, key), nil}
        nil -> not_known!(lock)
      end

    Carrying.carry_out(source, live, %{command: command, action: action, slot: slot, shown: shown, by: by, about: slot})
  end

  defp where(at), do: "#{at.location} (in #{at.finder})"

  @spec not_known!(lock()) :: no_return()
  defp not_known!({slot, key, _lock_slot}), do: SessionProblemError.raise!(409, :not_a_location, value: key, slot: slot)

  # A key hint: one of the keys to the slot's world, at a location neither checked nor hinted (any key opens it; a
  # SyncLock's key hinted once names every world it opens)
  defp hint(source, live, {slot, _key, _lock_slot} = lock, :slot, by) do
    {hint, line, at} = by_slot(source, live, lock)
    cheat = %{command: line, action: :key_hint, slot: slot, shown: "in #{at.finder}", by: by, about: slot}
    Carrying.carry_out(source, live, Map.put(cheat, :slot_hint, hint))
  end

  defp hint(source, live, lock, :location, by) do
    {_placed, named} = named(source, live, lock, :location)
    location_hint(source, live, lock, named, by)
  end

  # The placements of the lock slot's keys (`nil`: the spoiler log has none), and the one a hint names
  defp named(source, live, {_slot, _key, lock_slot} = lock, detail) do
    placed = Source.placed(source, live, lock_slot)

    state = %{
      open: Source.locations(source, live, :open),
      hinted: Source.locations(source, live, :hinted),
      slot_hinted: Source.locations(source, live, :slot_hinted)
    }

    {placed, Hints.key_placement(detail, or_none(placed), {lock_slot, keys(source, live, lock)}, state)}
  end

  # The keys to the slot's world, else the one its lock names
  defp keys(source, live, {slot, key, _lock_slot}) do
    case Source.read(source, live, &Queries.keys_to(&1, slot)) do
      [] -> [key]
      keys -> keys
    end
  end

  # With its location: Archipelago's hint of that location, a key hinted by its slot alone first, else the key the lock
  # names
  defp location_hint(source, live, {slot, _key, _lock_slot} = lock, named, by) do
    case hinted_key(source, live, lock, named) do
      nil ->
        not_known!(lock)

      at ->
        command = Commands.command(:key_hint, at.finder, at.location)
        cheat = %{command: command, action: :key_hint, slot: slot, shown: where(at), by: by, about: slot}
        Carrying.carry_out(source, live, cheat)
    end
  end

  defp hinted_key(source, live, {slot, _key, _lock_slot} = lock, nil), do: key_placements(source, live, [lock])[slot]
  defp hinted_key(_source, _live, _lock, %Placement{} = named), do: named

  @doc """
  A key to the locked slot `slot` as a hint of only the slot that holds it, and the server message for every client's
  chat; refused without the spoiler log's placements, and when it is hinted already.
  """
  @spec key_by_slot(Source.t(), LiveSession.t(), String.t()) :: {SlotHint.t(), String.t()}
  def key_by_slot(source, live, slot) do
    lock = source |> Source.read(live, &Queries.locked_slots/1) |> List.keyfind(slot, 0)
    {hint, line, _at} = by_slot(source, live, lock || SessionProblemError.raise!(409, :no_slot, slot: slot))
    {hint, line}
  end

  # Only the slot: a server message for every client's chat naming the world that holds the key, and a hint row without
  # its location
  defp by_slot(source, live, {slot, key, lock_slot} = lock) do
    {placed, named} = named(source, live, lock, :slot)
    # Without the placements: refused as a hint with its location is
    if placed == nil, do: not_known!(lock)

    with %Placement{} = at <- named,
         {hint, line} <- said(source, live, at) do
      {hint, line, at}
    else
      nil ->
        shown_key = Source.read(source, live, &Queries.key_display_name(&1, key, lock_slot))
        SessionProblemError.raise!(409, :no_unhinted_copy, value: shown_key, slot: slot)
    end
  end

  @doc """
  The copy at `at` as a hint of only its slot, and the server message for every client's chat; `nil`: the tracker
  doesn't know the copy.
  """
  @spec said(Source.t(), LiveSession.t(), Placement.t()) :: {SlotHint.t(), String.t()} | nil
  def said(source, live, %Placement{receiver: receiver, finder: finder, item: item, location: location}) do
    Source.read(source, live, fn state ->
      case Queries.slot_hint_of(state, receiver, finder, item, location) do
        nil -> nil
        hint -> {hint, Feed.chat_line_of(state, hint)}
      end
    end)
  end
end
