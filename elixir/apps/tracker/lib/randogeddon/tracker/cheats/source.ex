defmodule Randogeddon.Tracker.Cheats.Source do
  @moduledoc """
  What the cheats work with: the gateway's client (the game servers' consoles), the live sessions, the spoiler logs,
  and the chance that picks a hint's copy (`chance`: a number below the one given); and what they read of a session:
  its tracker's state, and its placements from its spoiler log (none where the log can't be read: the cheats go on
  without them, as Kotlin's).
  """

  alias Randogeddon.Tracker.Accounts.SecureRandom
  alias Randogeddon.Tracker.Cheats.Hints
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.LiveViews
  alias Randogeddon.Tracker.Spoiler.Log
  alias Randogeddon.Tracker.Spoiler.Logs
  alias Randogeddon.Tracker.Spoiler.Placements
  alias Randogeddon.Tracker.Spoiler.Placements.Placement
  alias Randogeddon.Tracker.State.IdSet
  alias Randogeddon.Tracker.State.Queries
  alias Randogeddon.Tracker.State.SessionState

  @enforce_keys [:client]
  defstruct [:client, sessions: LiveSessions, spoilers: Logs, chance: &SecureRandom.int/1]

  @type t :: %__MODULE__{
          client: GameServerClient.t(),
          sessions: atom(),
          spoilers: atom(),
          chance: (pos_integer() -> non_neg_integer())
        }

  @doc "What `fun` makes of the session's state (`LiveViews.read/3`: in its tracker's process)."
  @spec read(t(), LiveSession.t(), (SessionState.t() -> result)) :: result when result: term()
  def read(%__MODULE__{} = source, live, fun), do: LiveViews.read(source.sessions, live.id, fun)

  @typedoc "Which locations: not checked yet, checked, hinted by Archipelago, hinted by their slot alone."
  @type locations :: :open | :checked | :hinted | :slot_hinted

  @doc "Each world's locations that are `which`, by its name."
  @spec locations(t(), LiveSession.t(), locations()) :: Hints.by_world()
  def locations(source, live, which) do
    source |> read(live, listed(which)) |> Map.new(fn {world, names} -> {world, IdSet.new(names)} end)
  end

  defp listed(:open), do: &Queries.open_locations/1
  defp listed(:checked), do: &Queries.checked_locations/1
  defp listed(:hinted), do: &Queries.hinted_locations/1
  defp listed(:slot_hinted), do: &Queries.slot_hinted_locations/1

  @doc """
  The seed's placements of the items for the slot `receiver`, told apart by the slots the tracker knows (the lock slot
  too, so that every question here has the same ones, worked out once); `nil`: the spoiler log has no placements, or
  can't be read.
  """
  @spec placed(t(), LiveSession.t(), String.t()) :: [Placement.t()] | nil
  def placed(source, live, receiver) do
    case part(source, live, {:placements, read(source, live, &slot_names/1)}) do
      %Placements{} = placements -> received(placements, receiver)
      nil -> nil
    end
  end

  defp slot_names(state), do: state |> SessionState.players() |> Enum.map(& &1.name) |> Enum.uniq() |> Enum.sort()

  defp received(placements, receiver) do
    if Placements.count(placements) > 0, do: Placements.received_by(placements, receiver)
  end

  @doc "A part of the session's spoiler log (`Logs.part/4`); `nil`: it has none, or it can't be read."
  @spec part(t(), LiveSession.t(), Log.part()) :: Log.worked_out() | nil
  def part(source, live, part) do
    case Logs.of(source.spoilers, source.client, live) do
      nil -> nil
      log -> Logs.part(source.spoilers, live.id, log, part)
    end
  rescue
    _unreadable -> nil
  end
end
