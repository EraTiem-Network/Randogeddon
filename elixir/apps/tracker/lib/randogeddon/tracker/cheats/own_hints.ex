defmodule Randogeddon.Tracker.Cheats.OwnHints do
  @moduledoc """
  A player's own hints, in a session made with them (`hintPicks`): who plays picks an item of one of their slots, and
  everyone learns which slot holds a copy of it, never where. For a slot still locked it is its key. Each person has
  so many open at a time over all their slots; one is open until its copy is found, or nobody needs it any more (its
  slot is at its goal, the key's slots are open).

  The copy is one by chance, as the cheats' hint of only the slot picks it. Kept with the session's events under the
  account's ID before the chat is told, so a pick counts also while the game server sleeps.
  """

  require Logger

  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Cheats.Cheating
  alias Randogeddon.Tracker.Cheats.LockCheats
  alias Randogeddon.Tracker.Cheats.Offers
  alias Randogeddon.Tracker.Cheats.Source
  alias Randogeddon.Tracker.Live.TrackerService
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.State.Lines.CheatLine
  alias Randogeddon.Tracker.State.Queries

  @typedoc "Someone's hints: how many at a time, the open ones, and the slots they pick for (`locked`: its key)."
  @type view :: %{
          max: non_neg_integer(),
          open: [Queries.open_pick()],
          slots: [%{name: String.t(), locked: boolean()}]
        }

  @typedoc "What a slot's hint can name; `known`: its session knows where its items are."
  @type items :: %{known: boolean(), locked: boolean(), items: [String.t()]}

  @doc "`user`'s hints in session `id`; no slots for who plays none (or none that still needs something)."
  @spec view(Source.t(), String.t(), User.t()) :: view()
  def view(source, id, user) do
    live = LiveSessions.require!(source.sessions, id)
    names = slots(live, user)

    {open, slots} =
      Source.read(source, live, fn state ->
        locked = locked(state)
        needing = for name <- Queries.unfinished_slots(state), name in names, do: %{name: name, locked: name in locked}
        {Queries.open_picks(state, user.id), needing}
      end)

    %{max: max_open(live), open: open, slots: slots}
  end

  @doc "What a hint for `slot` of `user`'s can name."
  @spec items(Source.t(), String.t(), User.t(), String.t()) :: items()
  def items(source, id, user, slot) do
    live = picking!(source, id, user, slot)
    locked = slot in Source.read(source, live, &locked/1)
    names = Offers.names(source, id, slot)
    # Without the slot's item names the tracker hasn't been connected to its game server yet
    known = names.placements_known and names.items != []
    %{known: known, locked: locked, items: if(locked, do: [], else: names.slot_hint_items)}
  end

  @doc "`user` picks `item` of their `slot` (`nil`: the key of one still locked)."
  @spec pick(Source.t(), String.t(), User.t(), %{slot: String.t(), item: String.t() | nil}) :: :ok
  def pick(source, id, user, %{slot: slot, item: item}) do
    live = picking!(source, id, user, slot)
    # One at a time in a session: two at once would count the same open ones, or name the same copy
    :global.trans({{__MODULE__, id}, self()}, fn -> pick(source, live, user, slot, item) end, [node()])
  end

  defp pick(source, live, user, slot, item) do
    max = max_open(live)
    {open, locked} = Source.read(source, live, &{length(Queries.open_picks(&1, user.id)), slot in locked(&1)})
    if open >= max, do: SessionProblemError.raise!(409, :own_hints_used, max: max)

    {hint, line} =
      case {locked, item} do
        {true, nil} -> LockCheats.key_by_slot(source, live, slot)
        {false, item} when is_binary(item) -> Cheating.copy_by_slot(source, live, slot, item)
        # The slot was opened, or wasn't known to be locked, when they picked
        _other -> SessionProblemError.raise!(409, :own_hints_changed, slot: slot)
      end

    tracker = LiveSessions.settings(source.sessions).trackers.whereis(live.id)
    if tracker == nil, do: SessionProblemError.raise!(409, :own_hints_unknown, slot: slot)
    :ok = TrackerService.cheat(tracker, %CheatLine{message: "", slot_hint: %{hint | asked_by: user.id}})
    Logger.info("#{user.name} picked a hint in #{live.id} (#{open + 1} of #{max} open)")
    say(source, live, line)
  end

  # In every client's chat, while the game server runs; on the website either way
  defp say(source, live, line) do
    _said = GameServerClient.command(source.client, live.id, line)
    :ok
  rescue
    problem -> Logger.warning("Could not say a hint in #{live.id}'s chat: #{Exception.message(problem)}")
  end

  defp picking!(source, id, user, slot) do
    live = LiveSessions.require!(source.sessions, id)
    if LiveSession.finished?(live), do: SessionProblemError.raise!(409, :session_finished)
    if max_open(live) == 0, do: SessionProblemError.raise!(409, :no_own_hints)
    if slot not in slots(live, user), do: SessionProblemError.raise!(403, :not_possible)
    live
  end

  defp max_open(live), do: LiveSession.options(live).hint_picks
  defp slots(live, user), do: LiveSession.played_by(live, LiveSession.person_of(live, user))
  defp locked(state), do: for({name, _key, _lock_slot} <- Queries.locked_slots(state), do: name)
end
