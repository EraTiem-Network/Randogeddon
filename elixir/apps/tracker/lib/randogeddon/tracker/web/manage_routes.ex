defmodule Randogeddon.Tracker.Web.ManageRoutes do
  @moduledoc """
  A session's management (under `/api/sessions/{id}/manage`, for its Session-Managers and Administrators): its page and
  its deletion; finishing it, its countdown, reopening it, keeping it; how many own hints its players have; its spoiler log's completion, its logic (its log
  only for Administrators); its slots' players, someone new invited; its hosted Minecraft servers (hosted here, and
  their log: only Administrators); its game server: state, start, stop and restart, its console, and its stream. Every
  action is logged with the name of who did it. A path's `{id}` that can't be a session's, or of none, is `NO_SESSION`
  (404). A plug per action, as `Randogeddon.Tracker.Health`.

  Not here: the cheats (`Randogeddon.Tracker.Web.CheatRoutes`) and what blocks a check
  (`Randogeddon.Tracker.Web.BlockedRoutes`, for its support too).
  """

  @behaviour Plug

  import Plug.Conn, only: [send_resp: 3]

  require Logger

  alias Randogeddon.Core.Models.ApiError
  alias Randogeddon.Core.Models.CommandRequest
  alias Randogeddon.Core.Models.LogLines
  alias Randogeddon.Core.Models.MinecraftLogs
  alias Randogeddon.Core.Models.MinecraftServers
  alias Randogeddon.Core.Models.SessionServers
  alias Randogeddon.Core.SessionIds
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.GameServerLimit
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.SessionAdmin
  alias Randogeddon.Tracker.Sessions.SessionLifecycle
  alias Randogeddon.Tracker.Sessions.SessionPeople
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Sessions.SessionRequests
  alias Randogeddon.Tracker.Sessions.SessionRuns
  alias Randogeddon.Tracker.Sessions.SlotChanges
  alias Randogeddon.Tracker.Web.AdminJson
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.CrossSite
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.NewSessionRoutes
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Requests
  alias Randogeddon.Tracker.Web.ServerStream
  alias Randogeddon.Tracker.Web.Site
  alias Randogeddon.Tracker.Web.Streams
  alias Randogeddon.Tracker.Web.StreamSender
  alias Randogeddon.Tracker.Web.ViewJson

  @server_actions ["start", "stop", "restart"]

  @impl Plug
  @spec init(atom()) :: atom()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
  def call(conn, :stream), do: stream(conn)

  def call(conn, action) do
    Refusals.api_call(conn, fn -> answer(action, conn, Site.admin(conn), LoginGuards.logged_in(conn).user.name) end)
  end

  defp answer(:view, conn, admin, _by),
    do: Answers.json(conn, AdminJson.session_view(SessionAdmin.view(admin, id!(conn), LoginGuards.actor(conn))))

  defp answer(:delete, conn, admin, by) do
    :ok = SessionAdmin.delete(admin, id!(conn), by)
    Answers.no_content(conn)
  end

  # Finishing it now, or stopping its countdown; reopening it; keeping it for good (or not)
  defp answer(:finish, conn, _admin, by) do
    :ok = SessionLifecycle.finish_now(Site.of(conn).lifecycle, id!(conn), by)
    Answers.no_content(conn)
  end

  defp answer(:cancel_finish, conn, _admin, by) do
    :ok = SessionLifecycle.cancel(Site.of(conn).lifecycle, id!(conn), by)
    Answers.no_content(conn)
  end

  defp answer(:reopen, conn, _admin, _by) do
    :ok = SessionLifecycle.reopen(Site.of(conn).lifecycle, id!(conn), LoginGuards.actor(conn))
    Answers.no_content(conn)
  end

  defp answer(:keep, conn, admin, by) do
    Answers.with_body(conn, &SessionRequests.switch(&1, "keep"), fn conn, keep ->
      :ok = SessionAdmin.set_keep(admin, id!(conn), keep, by)
      Answers.no_content(conn)
    end)
  end

  # How many own hints each player has open at a time
  defp answer(:hint_picks, conn, admin, by) do
    Answers.with_body(conn, &Requests.hint_picks/1, fn conn, request ->
      :ok = SessionAdmin.set_hint_picks(admin, id!(conn), request.count, by)
      Answers.no_content(conn)
    end)
  end

  # How its spoiler log is completed after the seed, and that run's log
  defp answer(:spoiler_run, conn, admin, _by),
    do: Answers.json(conn, AdminJson.spoiler_run(SessionRuns.spoiler(admin, id!(conn))))

  defp answer(:retry_spoiler_run, conn, admin, _by) do
    :ok = SessionRuns.retry_spoiler(admin, id!(conn))
    Answers.no_content(conn)
  end

  defp answer(:spoiler_run_log, conn, admin, _by),
    do: log(conn, SessionRuns.spoiler_log(admin, id!(conn), NewSessionRoutes.since(conn)))

  # Its logic (the available checks): its state, built again; its log only for Administrators
  defp answer(:logic, conn, admin, _by), do: Answers.json(conn, AdminJson.logic(SessionRuns.logic(admin, id!(conn))))

  defp answer(:rebuild_logic, conn, admin, by) do
    id = id!(conn)
    done(conn, SessionRuns.rebuild_logic(admin, id), "#{id}'s logic is built again by #{by}")
  end

  defp answer(:logic_log, conn, admin, _by) do
    :ok = NewSessionRoutes.only_administrators!(conn)
    log(conn, SessionRuns.logic_log(admin, id!(conn), NewSessionRoutes.since(conn)))
  end

  # Who plays a slot now; someone taken off it loses its connection (a new password)
  defp answer(:slot, conn, admin, by) do
    Answers.with_body(conn, &SessionRequests.slot_players/1, fn conn, request ->
      :ok = SlotChanges.set_players(admin, id!(conn), slot(conn), request, by)
      Answers.no_content(conn)
    end)
  end

  # Someone without an account, invited to play in it (a slot of theirs follows): only an address no account has
  defp answer(:invite, conn, _admin, _by) do
    by = LoginGuards.logged_in(conn).user
    language = Refusals.language(conn)

    Answers.with_body(conn, &Requests.invite/1, fn conn, request ->
      invited = SessionPeople.invite_new(Site.context(conn), request.email, request.suggested_name, by, language)
      Answers.json(conn, ViewJson.user_ref(invited))
    end)
  end

  # Its Minecraft Dig slots' servers: their state, started and stopped by hand; their logs only for Administrators
  defp answer(:minecraft, conn, admin, _by),
    do: Answers.raw_json(conn, 200, MinecraftServers.to_json(SessionRuns.minecraft(admin, id!(conn))))

  defp answer(:start_minecraft, conn, admin, by) do
    id = id!(conn)

    case SessionRuns.start_minecraft(admin, id, slot(conn)) do
      nil -> done(conn, true, "#{id}'s Minecraft server of #{slot(conn)} started by #{by}")
      why -> Answers.raw_json(conn, 409, ApiError.to_json(%ApiError{message: why}))
    end
  end

  defp answer(:stop_minecraft, conn, admin, by) do
    id = id!(conn)
    stopped = SessionRuns.stop_minecraft(admin, id, slot(conn))
    done(conn, stopped, "#{id}'s Minecraft server of #{slot(conn)} stopped by #{by}")
  end

  # Randogeddon runs a hosted slot's Minecraft server, or no longer: on only for Administrators
  defp answer(:direct_minecraft, conn, admin, by) do
    who = %{administrator: LoginGuards.actor(conn).administrator, name: by}

    Answers.with_body(conn, &SessionRequests.switch(&1, "direct"), fn conn, direct ->
      :ok = SlotChanges.set_direct(admin, id!(conn), slot(conn), direct, who)
      Answers.no_content(conn)
    end)
  end

  defp answer(:minecraft_log, conn, admin, _by) do
    :ok = NewSessionRoutes.only_administrators!(conn)
    logs = SessionRuns.minecraft_log(admin, id!(conn), NewSessionRoutes.since(conn))
    Answers.raw_json(conn, 200, MinecraftLogs.to_json(logs))
  end

  defp answer(:server, conn, admin, _by), do: state(conn, GameServerClient.state(admin.client, id!(conn)))

  defp answer(:control, conn, admin, by) do
    case conn.path_params["action"] do
      action when action in @server_actions -> control(conn, admin, id!(conn), action, by)
      _none -> send_resp(conn, 404, "")
    end
  end

  defp answer(:command, conn, admin, by) do
    Answers.with_model(conn, &CommandRequest.from_json/1, fn conn, request ->
      line = line!(String.trim(request.line))
      id = id!(conn)
      Logger.info("#{by} ran on the game server of #{id}: #{line}")

      if GameServerClient.command(admin.client, id, line),
        do: Answers.no_content(conn),
        else: Refusals.refuse(conn, 409, :server_not_running, [])
    end)
  end

  # ---------------------------------------------------------------------------------------------------- its parts

  # The path's `{id}`, if it can be a session's
  defp id!(conn) do
    id = conn.path_params["id"]
    if is_binary(id) and SessionIds.valid?(id), do: id, else: SessionProblemError.no_session!(id)
  end

  defp slot(conn), do: conn.path_params["slot"] || ""
  defp log(conn, lines), do: Answers.raw_json(conn, 200, LogLines.to_json(lines))
  defp state(conn, state), do: Answers.raw_json(conn, 200, SessionServers.state_to_json(state))

  # Done (and logged as `what`), or nothing there to do it with
  defp done(conn, false, _what), do: send_resp(conn, 404, "")

  defp done(conn, true, what) do
    Logger.info(what)
    Answers.no_content(conn)
  end

  defp control(conn, admin, id, action, by) do
    :ok = if action == "stop", do: :ok, else: may_start!(admin, id)
    Logger.info("#{by} asked to #{action} the game server of #{id}")
    state = GameServerClient.control(admin.client, id, action)
    :ok = LiveSessions.refresh(admin.sessions)
    state(conn, state)
  end

  # Not a finished one; and only so many run at once (its own may be one of them already, as at a restart)
  defp may_start!(admin, id) do
    live = LiveSessions.get(admin.sessions, id)
    if live != nil and LiveSession.finished?(live), do: SessionProblemError.raise!(409, :reopen_to_start)
    GameServerLimit.check(admin.client, id)
  end

  # One line: a line break would forge lines in the log and send more commands to the game server
  defp line!(""), do: SessionProblemError.raise!(400, :empty_command)

  defp line!(line) do
    if GameServerClient.control_characters?(line), do: SessionProblemError.raise!(400, :command_control), else: line
  end

  # The game server's state (whenever it changes) and its new log lines, polled from the gateway. Ends once the login
  # does, or the right to manage the session (as the guard asks it for a call)
  defp stream(conn) do
    id = conn.path_params["id"] || ""
    logins = Site.of(conn).logins
    token = CrossSite.session_token(conn)
    still_allowed = fn -> still_managing?(logins, token, id) end
    follow = fn -> ServerStream.follow(conn, Site.admin(conn).client, id, still_allowed) end

    if SessionIds.valid?(id),
      do: Streams.counted(LoginGuards.logged_in(conn).user.id, follow) || StreamSender.refused(conn),
      else: StreamSender.refused(conn)
  end

  defp still_managing?(_logins, nil, _id), do: false

  defp still_managing?(logins, token, id) do
    case logins.user_of.(token) do
      %User{} = user -> logins.role_in.(user, id) == "manager" or logins.administrator_problem.(user) == nil
      nil -> false
    end
  end
end
