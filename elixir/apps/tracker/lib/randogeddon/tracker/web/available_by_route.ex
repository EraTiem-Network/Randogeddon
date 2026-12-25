defmodule Randogeddon.Tracker.Web.AvailableByRoute do
  @moduledoc """
  Under a session's routes (its members', never a share link's): `PUT …/player/{slot}/available-by` with shared's
  `AvailableByChoice`, which logic counts the slot's available checks from now on, for everyone who sees it
  (AvailableByRoutes.kt). Only for who may choose (`LiveSession.chooses_available_by?/3`: an Administrator, its
  Session-Managers, who plays the slot; 403 for anyone else), while the session runs (409 once finished), for a slot
  whose count both logics know (409 otherwise); 204 when it is set.

  The choice is the tracker's state's: the dashboards and open panels hear of it as of any change of the state, only
  where it changed; and the dashboard is kept at once then (`LiveRounds.keep/4`), so it stays through a restart also
  while the game server sleeps.
  """

  @behaviour Plug

  require Logger

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Parsing
  alias Randogeddon.Tracker.Live.TrackerService
  alias Randogeddon.Tracker.Sessions.LiveRounds
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.LiveViews
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.State.Logic
  alias Randogeddon.Tracker.State.ViewJson
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Requests
  alias Randogeddon.Tracker.Web.Site

  @impl Plug
  @spec init(:choose) :: :choose
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), :choose) :: Plug.Conn.t()
  def call(conn, :choose), do: Refusals.api_call(conn, fn -> choose(conn, Site.of(conn).live_sessions) end)

  defp choose(conn, sessions) do
    live = LiveSessions.require!(sessions, conn.path_params["id"])
    slot = slot!(conn)
    if LiveSession.finished?(live), do: SessionProblemError.raise!(409, :session_finished)
    user = LoginGuards.actor(conn)
    name = name!(sessions, live, slot)
    if not LiveSession.chooses_available_by?(live, user, name), do: SessionProblemError.raise!(403, :not_possible)

    # Read only for who may choose
    {by, conn} = asked!(conn)

    :ok = set!(sessions, live, user, slot, by)
    Answers.no_content(conn)
  end

  defp set!(sessions, live, user, slot, by) do
    if chosen!(sessions, live, slot, by) do
      Logger.info("#{user.name} has slot #{slot} of #{live.id} counted by #{ViewJson.available_by_name(by)}")
      keep(sessions, live)
    else
      :ok
    end
  end

  defp slot!(conn) do
    case Parsing.int_or_nil(conn.path_params["slot"]) do
      nil -> SessionProblemError.raise!(400, :not_possible)
      slot -> slot
    end
  end

  defp name!(sessions, live, slot) do
    case LiveViews.read(sessions, live.id, &Logic.slot_name(&1, slot)) do
      nil -> SessionProblemError.raise!(404, :no_slot, slot: slot)
      name -> name
    end
  end

  defp asked!(conn) do
    with {:ok, body, conn} <- Answers.read_all(conn, ""),
         {:ok, object} <- ApiJson.decode_object(body),
         {:ok, %{by: name}} <- Requests.available_by(object),
         {:ok, by} <- ViewJson.available_by(name) do
      {by, conn}
    else
      _unreadable -> SessionProblemError.raise!(400, :not_possible)
    end
  end

  # Whether it changed; 409 for a slot that hasn't both counts (nothing to choose), and without a tracker
  defp chosen!(sessions, live, slot, by) do
    case tracker(sessions, live) && TrackerService.get_and_update(tracker(sessions, live), &choice(&1, slot, by)) do
      nil -> SessionProblemError.raise!(409, :not_possible)
      changed -> changed
    end
  end

  defp choice(state, slot, by) do
    {state, changed} = Logic.choose_available_by(state, slot, by)
    {changed, state}
  end

  # That it can't be kept now is no reason to refuse: it is set
  defp keep(sessions, live) do
    pid = tracker(sessions, live)
    _kept = if pid, do: LiveRounds.keep(sessions, live, pid, System.system_time(:millisecond))
    :ok
  rescue
    problem -> Logger.warning("Could not keep #{live.id}'s dashboard: #{Exception.message(problem)}")
  end

  defp tracker(sessions, live), do: LiveSessions.settings(sessions).trackers.whereis(live.id)
end
