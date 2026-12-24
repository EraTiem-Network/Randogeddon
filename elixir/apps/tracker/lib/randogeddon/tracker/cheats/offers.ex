defmodule Randogeddon.Tracker.Cheats.Offers do
  @moduledoc """
  What the cheats' page shows (Cheats.kt's `view` and `names`): the slots to cheat for with the session's cheats so far
  and its locked slots, and what one slot can be given: its items, its open locations, those of other worlds that hold
  an item for it, what a hint can name still, what is available now.
  """

  alias Randogeddon.Core.Models.LogicProgress
  alias Randogeddon.Core.Stores.CheatLog
  alias Randogeddon.Tracker.Cheats.Hints
  alias Randogeddon.Tracker.Cheats.LockCheats
  alias Randogeddon.Tracker.Cheats.Source
  alias Randogeddon.Tracker.Cheats.Texts
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.SessionOptions
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.State.IdSet
  alias Randogeddon.Tracker.State.Queries
  alias Randogeddon.Tracker.State.Views.AvailableNow
  alias Randogeddon.Tracker.State.Views.CheatNames

  @typedoc "One cheat as logged (shared's `CheatLogEntry`); `action` by its serial name."
  @type entry :: %{
          ts: integer(),
          admin: String.t(),
          action: String.t(),
          slot: String.t(),
          value: String.t() | nil,
          count: integer(),
          values: [String.t()]
        }

  @typedoc "What the cheats' page shows (shared's `CheatView`)."
  @type view :: %{
          slots: [String.t()],
          done: boolean(),
          cheat_hints: boolean(),
          available: boolean(),
          log: [entry()],
          locked: [LockCheats.locked()]
        }

  @doc "The slots of session `id` to cheat for, whether hints are allowed, its cheats so far, its locked slots."
  @spec view(Source.t(), String.t()) :: view()
  def view(%Source{} = source, id) do
    live = LiveSessions.require!(source.sessions, id)
    {slots, done} = Source.read(source, live, &{Queries.cheat_slots(&1), Queries.every_check_done?(&1)})

    %{
      slots: slots,
      done: done,
      cheat_hints: cheat_hints?(live),
      available: running?(source, live) and not LiveSession.finished?(live),
      log: Enum.map(CheatLog.of(live.record.seed_name), &entry/1),
      locked: LockCheats.locked(source, live)
    }
  end

  @doc "Whether the session was made with the cheats' free hints."
  @spec cheat_hints?(LiveSession.t()) :: boolean()
  def cheat_hints?(%LiveSession{setup: nil}), do: false
  def cheat_hints?(%LiveSession{setup: setup}), do: SessionOptions.kept(setup.options).cheat_hints

  # Whether its game server runs; not, where the gateway can't say
  defp running?(source, live) do
    GameServerClient.state(source.client, live.id).status == :running
  rescue
    _away -> false
  end

  # The log has the action by its enum's name (`HINT_LOCATION`), whose small letters are its serial name
  defp entry(entry) do
    %{
      ts: DateTime.to_unix(entry.at, :millisecond),
      admin: Texts.who(entry.admin, entry.by_role),
      action: String.downcase(entry.action),
      slot: entry.slot_name,
      value: entry.value,
      count: entry.count,
      values: entry.values
    }
  end

  @doc """
  The items and open locations of session `id`'s slot named `slot` (404, `NO_SLOT`, for none), and the open locations
  of other worlds holding one of its items (from the spoiler log's placements, if it has them; checking one of those
  sends the item to the slot). With the placements, also what a hint can name and how many copies of each item the
  seed places for the slot. Which of its open locations are available now is read from what the tracker keeps of both
  logics' last answers, so the names come as fast without it.
  """
  @spec names(Source.t(), String.t(), String.t()) :: CheatNames.t()
  def names(%Source{} = source, id, slot) do
    live = LiveSessions.require!(source.sessions, id)

    case Source.read(source, live, &Queries.cheat_names(&1, slot)) do
      nil -> SessionProblemError.raise!(404, :no_slot, slot: slot)
      %CheatNames{} = found -> source |> with_available(live, slot, found) |> with_placed(source, live, slot)
    end
  end

  defp with_available(source, live, slot, found) do
    hinted = source |> Source.locations(live, :hinted) |> Map.get(slot, %{})
    {available, unknown} = available_of(source, live, slot)

    # A hinted location isn't hinted again
    %{
      found
      | hint_locations: Enum.reject(found.locations, &IdSet.member?(hinted, &1)),
        hint_items: found.items,
        available_locations: available,
        available_unknown: unknown
    }
  end

  # Its game server running as the gateway last said, and the tracker connected to it
  defp available_of(source, live, slot) do
    {connected, now} = Source.read(source, live, &{&1.connected, Queries.available_now(&1, slot)})
    available_locations(connected and match?(%{state: %{status: :running}}, live.server), LiveSession.logic(live), now)
  end

  defp with_placed(names, source, live, slot) do
    case Source.placed(source, live, slot) do
      nil ->
        names

      placed ->
        known = %{
          open: Source.locations(source, live, :open),
          checked: Source.locations(source, live, :checked),
          hinted: Source.locations(source, live, :hinted),
          slot_hinted: Source.locations(source, live, :slot_hinted)
        }

        offered(names, placed, slot, known)
    end
  end

  # An item is hinted while a copy of it is neither checked nor hinted; by its slot alone while one isn't that either.
  # Only the slot's items at real locations (`Hints.hintable/4`): the log's events aren't offered
  defp offered(names, placed, slot, known) do
    mine = Hints.hintable(placed, slot, names.items, Hints.both(known.open, known.checked))

    %{
      names
      | incoming: incoming(placed, slot, known.open),
        placements_known: true,
        hint_items: hint_items(mine, slot, known.checked, known.hinted),
        slot_hint_items: hint_items(mine, slot, known.checked, Hints.both(known.hinted, known.slot_hinted)),
        item_copies: Hints.item_copies(mine, slot)
    }
  end

  defp incoming(placed, slot, open) do
    placed
    |> Enum.filter(&(&1.finder != slot and Hints.at?(open, &1)))
    |> Enum.map(&%{location: &1.location, world: &1.finder, item: &1.item})
    |> Enum.sort_by(&{String.downcase(&1.item), String.downcase(&1.world), String.downcase(&1.location)})
  end

  defp hint_items(mine, slot, checked, hinted) do
    mine
    |> Hints.unhinted(slot, checked, hinted)
    |> Enum.map(& &1.item)
    |> Enum.uniq()
    |> Enum.sort_by(&String.downcase/1)
  end

  @doc """
  The slot's locations available now for the cheats' list, or why the logic can't say, from what its count of
  available checks on the dashboard is made of (`now`; `nil`: no such slot). Only while its game server runs and the
  tracker is connected to it (`running`). Then its pack's list where that is its count, else the session's logic's
  (`logic`) while that runs and has counted the slot.
  """
  @spec available_locations(boolean(), LogicProgress.t() | nil, AvailableNow.t() | nil) ::
          {[String.t()] | nil, CheatNames.unknown() | nil}
  def available_locations(_running, _logic, nil), do: {nil, :no_logic}
  def available_locations(false, _logic, %AvailableNow{}), do: {nil, :not_running}
  def available_locations(true, _logic, %AvailableNow{pack: pack}) when pack != nil, do: {pack, nil}
  def available_locations(true, nil, %AvailableNow{}), do: {nil, :no_logic}
  def available_locations(true, %{status: :starting}, %AvailableNow{}), do: {nil, :logic_starting}
  def available_locations(true, %{status: :failed}, %AvailableNow{}), do: {nil, :logic_failed}
  def available_locations(true, %{status: :running}, %AvailableNow{} = now), do: counted(now)
  def available_locations(true, _logic, %AvailableNow{}), do: {nil, :logic_stopped}

  # Asked, without a count: no answer for its game
  defp counted(%AvailableNow{ours: nil, asked: true}), do: {nil, :no_logic}
  defp counted(%AvailableNow{ours: nil}), do: {nil, :not_yet}
  defp counted(%AvailableNow{ours: ours}), do: {ours, nil}
end
