defmodule Randogeddon.Tracker.Web.CheatRoutes do
  @moduledoc """
  The cheats, twice: for a session's Session-Managers and Administrators (AdminRoutes.kt's `manageRoutes`,
  `/api/sessions/{id}/manage/cheat`), and as its support's help (WatchRoutes.kt's `supportRoutes`,
  `/api/sessions/{id}/support`, for its support and Administrators; no release or collect,
  `Randogeddon.Tracker.Cheats.Support`), with how its spoiler log is completed, as Session-Managers see it (started
  again only by them). What there is to cheat (`GET`), what one slot can be given (`GET …/names?slot=`; 400 without
  one) and a cheat (`POST`, 204), logged with the name of who runs it and shown in the live feed.

  A plug per action, as `Randogeddon.Tracker.Health`: `:cheats`, `:cheat_names` and `:cheat` for the management, the
  others for the support.
  """

  @behaviour Plug

  alias Randogeddon.Core.Models.LogLines
  alias Randogeddon.Core.SessionIds
  alias Randogeddon.Tracker.Cheats.Cheating
  alias Randogeddon.Tracker.Cheats.CheatRequest
  alias Randogeddon.Tracker.Cheats.Offers
  alias Randogeddon.Tracker.Cheats.Source
  alias Randogeddon.Tracker.Cheats.Support
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Sessions.SessionRuns
  alias Randogeddon.Tracker.Web.AdminJson
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.CheatJson
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.NewSessionRoutes
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Site

  @type action :: :cheats | :cheat_names | :cheat | :help | :help_names | :help_with | :spoiler_run | :spoiler_run_log

  @impl Plug
  @spec init(action()) :: action()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), action()) :: Plug.Conn.t()
  def call(conn, action), do: Refusals.api_call(conn, fn -> answer(action, conn, source(conn)) end)

  defp source(conn) do
    site = Site.of(conn)
    %Source{client: site.game_server, sessions: site.live_sessions, spoilers: site.spoilers}
  end

  defp answer(:cheats, conn, source), do: Answers.json(conn, CheatJson.view(Offers.view(source, id!(conn))))
  defp answer(:help, conn, source), do: Answers.json(conn, CheatJson.view(Support.view(source, id!(conn))))

  defp answer(action, conn, source) when action in [:cheat_names, :help_names] do
    case Plug.Conn.fetch_query_params(conn).query_params["slot"] do
      slot when is_binary(slot) -> Answers.json(conn, CheatJson.names(Offers.names(source, id!(conn), slot)))
      _none -> Answers.bad_request(conn)
    end
  end

  # The log and the feed say in which part someone does it: a Session-Manager of this session, else an Administrator
  defp answer(:cheat, conn, source) do
    role = if LoginGuards.session_role(conn) == "manager", do: "manager", else: "administrator"
    ran(conn, &Cheating.run(source, id!(conn), &1, %{name: name(conn), role: role}))
  end

  defp answer(:help_with, conn, source), do: ran(conn, &Support.run(source, id!(conn), &1, name(conn)))

  # How its spoiler log is completed after the seed, and that run's log
  defp answer(:spoiler_run, conn, _source),
    do: Answers.json(conn, AdminJson.spoiler_run(SessionRuns.spoiler(Site.admin(conn), id!(conn))))

  defp answer(:spoiler_run_log, conn, _source) do
    lines = SessionRuns.spoiler_log(Site.admin(conn), id!(conn), NewSessionRoutes.since(conn))
    Answers.raw_json(conn, 200, LogLines.to_json(lines))
  end

  # The cheat the request asks for, run by `run`
  defp ran(conn, run) do
    Answers.with_body(conn, &CheatRequest.from_object/1, fn conn, request ->
      :ok = run.(request)
      Answers.no_content(conn)
    end)
  end

  defp name(conn), do: LoginGuards.logged_in(conn).user.name

  # The path's `{id}`, if it can be a session's
  defp id!(conn) do
    id = conn.path_params["id"]
    if is_binary(id) and SessionIds.valid?(id), do: id, else: SessionProblemError.no_session!(id)
  end
end
