defmodule Randogeddon.Tracker.Web.LiveRoutes do
  @moduledoc """
  The sessions' list, and a session's live state, for its members and for its share link:

    * `/api/sessions` (for everyone logged in) and `/bridge/sessions` (with a key, which never acts as an
      Administrator): the sessions they have a part in (an Administrator: every one).
    * `/api/sessions/{id}` (for its players and those who see it, and Administrators: `LoginGuards`' `:session_member`):
      its summary (`/state`, with why a slot's logic doesn't fit only for its Session-Managers, its support and
      Administrators), one slot's details (`/player/{slot}`: 400 for a slot that isn't a number, 404 for none; whether
      the viewer may change which logic counts its available checks), its live stream (`/stream`: it ends once their
      login does, or their part in it; 20 at once per account) and a finished session as it was when it finished
      (`/archive`), and all of it from its start to play again (`/replay`: `Randogeddon.Tracker.Sessions.Replay`; both
      404 `NOT_FINISHED` before). A path's `{id}` of no session is `NO_SESSION` (404).
    * `/api/watch/{token}` (without a login, behind the watch rate limit): a session by its share link, read-only: its
      summary without the people's accounts, the connection's error and the logic's reasons (`/state`), one slot's
      details without them (`/player/{slot}`), its live stream (`/stream`: it ends once the link is switched off or
      replaced; as many at once per address as the Administrators set), its replay (`/replay`). A link that is off (or
      replaced) answers 404 `SHARE_LINK_GONE`.

  Beside them: the long lists by ranges (the feed's events, a slot's checks and items) are
  `Randogeddon.Tracker.Web.RangeRoutes`', which logic counts a slot's available checks
  `Randogeddon.Tracker.Web.AvailableByRoute`'s, the connection with the slots' passwords and the seed's files
  `Randogeddon.Tracker.Web.ConnectionRoutes`', the spoiler log `Randogeddon.Tracker.Web.SpoilerRoutes`', the
  tracker packs' maps `Randogeddon.Tracker.Web.PackRoutes`' and the Blocked check
  `Randogeddon.Tracker.Web.BlockedRoutes`'.
  """

  @behaviour Plug

  import Plug.Conn, only: [send_resp: 3]

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Sessions.Archives
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.LiveViews
  alias Randogeddon.Tracker.Sessions.PastSessions
  alias Randogeddon.Tracker.Sessions.Replay
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Sessions.ShareLinks
  alias Randogeddon.Tracker.Sessions.SummaryJson
  alias Randogeddon.Tracker.Web.AdminJson
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.ClientAddresses
  alias Randogeddon.Tracker.Web.CrossSite
  alias Randogeddon.Tracker.Web.LoginCheck
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Site
  alias Randogeddon.Tracker.Web.Streams
  alias Randogeddon.Tracker.Web.StreamSender

  @impl Plug
  @spec init(atom()) :: atom()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
  def call(conn, action) when action in [:stream, :watch_stream], do: answer(action, conn, Site.of(conn).live_sessions)

  def call(conn, action) do
    Refusals.api_call(conn, fn -> answer(action, conn, Site.of(conn).live_sessions) end)
  end

  # ------------------------------------------------------------------------------------------------- the members

  defp answer(:list, conn, sessions) do
    days = Site.of(conn).config.session_retention_days
    Answers.json(conn, Enum.map(PastSessions.visible_to(sessions, LoginGuards.actor(conn), days), &AdminJson.entry/1))
  end

  defp answer(:state, conn, sessions) do
    live = session!(sessions, conn)
    raw(conn, LiveViews.json(sessions, live, LiveSession.reads_logic_reasons?(live, LoginGuards.actor(conn))))
  end

  defp answer(:player, conn, sessions) do
    live = session!(sessions, conn)
    viewer = LoginGuards.actor(conn)
    player(conn, sessions, live, LiveSession.reads_logic_reasons?(live, viewer), viewer)
  end

  defp answer(:archive, conn, sessions) do
    live = session!(sessions, conn)

    case Archives.read(LiveSessions.settings(sessions).archives, live.id) do
      nil ->
        Refusals.refuse(conn, 404, :not_finished, id: live.id)

      archive ->
        shown =
          if LiveSession.reads_logic_reasons?(live, LoginGuards.actor(conn)),
            do: archive,
            else: SummaryJson.archive_without_logic_reasons(archive)

        raw(conn, ApiJson.encode(SummaryJson.archive_answer(shown)))
    end
  end

  defp answer(:replay, conn, sessions), do: replay(conn, sessions, session!(sessions, conn))

  defp answer(:stream, conn, sessions) do
    case LiveSessions.get(sessions, id(conn)) do
      nil -> Refusals.refuse(conn, 404, :no_session, id: id(conn))
      live -> member_stream(conn, sessions, live)
    end
  end

  # ------------------------------------------------------------------------------------------------ a share link

  defp answer(:watch_state, conn, sessions) do
    case shared(conn, sessions) do
      nil -> gone(conn)
      live -> raw(conn, LiveViews.public_json(sessions, live))
    end
  end

  defp answer(:watch_player, conn, sessions) do
    case shared(conn, sessions) do
      nil -> gone(conn)
      live -> player(conn, sessions, live, false, nil)
    end
  end

  defp answer(:watch_stream, conn, sessions) do
    case shared(conn, sessions) do
      nil -> gone(conn)
      live -> watch_stream(conn, sessions, live)
    end
  end

  defp answer(:watch_replay, conn, sessions) do
    case shared(conn, sessions) do
      nil -> gone(conn)
      live -> replay(conn, sessions, live)
    end
  end

  # --------------------------------------------------------------------------------------------------- the parts

  defp replay(conn, sessions, live) do
    case Archives.read(LiveSessions.settings(sessions).archives, live.id) do
      nil -> Refusals.refuse(conn, 404, :not_finished, id: live.id)
      archive -> raw(conn, Replay.json(live.id, archive))
    end
  end

  defp id(conn), do: conn.path_params["id"] || ""

  defp session!(sessions, conn) do
    case LiveSessions.get(sessions, id(conn)) do
      nil -> SessionProblemError.no_session!(id(conn))
      live -> live
    end
  end

  @doc "The session of the path's share link `{token}`, of the live sessions `sessions`; `nil`: the link is off."
  @spec shared(Plug.Conn.t(), atom()) :: LiveSession.t() | nil
  def shared(conn, sessions) do
    case ShareLinks.session_of(Site.sessions(conn), conn.path_params["token"] || "") do
      nil -> nil
      known -> LiveSessions.get(sessions, known.id)
    end
  end

  defp gone(conn), do: Refusals.refuse(conn, 404, :share_link_gone, [])

  defp raw(conn, json), do: Answers.raw_json(conn, 200, json)

  # The details of the path's `{slot}`: `reasons`, with why its logic doesn't fit; `viewer` (`nil`: a share link's)
  # told whether they may change which logic counts its available checks
  defp player(conn, sessions, live, reasons, viewer) do
    with {slot, ""} <- Integer.parse(conn.path_params["slot"] || ""),
         %{} = detail <- LiveViews.detail(sessions, live, slot) do
      shown = if reasons, do: detail, else: SummaryJson.without_logic_reason(detail)
      raw(conn, ApiJson.encode(changeable(shown, sessions, live, viewer, detail)))
    else
      nil -> send_resp(conn, 404, "")
      _not_a_number -> Answers.bad_request(conn)
    end
  end

  defp changeable(shown, _sessions, _live, nil, _detail), do: shown

  defp changeable(shown, sessions, live, %User{} = viewer, detail) do
    if LiveViews.may_change_available_by?(sessions, live, viewer, detail),
      do: Map.put(shown, "availableByChangeable", true),
      else: shown
  end

  # A member's stream: ends once their login does (the page's next request then finds it logged out), or their part
  # in the session (an Administrator's too, as the account is now); the logic's reasons as their part is at each
  # update
  defp member_stream(conn, sessions, %LiveSession{id: id}) do
    logins = Site.of(conn).logins
    token = CrossSite.session_token(conn)
    actor = LoginGuards.actor(conn)
    still_allowed = fn -> still_member?(logins, token, id) end
    json = fn -> json_of(sessions, id, &LiveViews.json(sessions, &1, LiveSession.reads_logic_reasons?(&1, actor))) end
    follow = fn -> Streams.follow(conn, id, version(sessions, id), json, still_allowed) end
    Streams.counted(LoginGuards.logged_in(conn).user.id, Streams.max_streams(), follow) || StreamSender.refused(conn)
  end

  defp still_member?(_logins, nil, _id), do: false

  defp still_member?(%LoginCheck{} = logins, token, id) do
    case logins.user_of.(token) do
      %User{} = user -> logins.may_see.(LoginGuards.actor_of(logins, user), id)
      nil -> false
    end
  end

  # A share link's stream: ends once the link is switched off or replaced
  defp watch_stream(conn, sessions, %LiveSession{id: id}) do
    site = Site.of(conn)
    token = conn.path_params["token"] || ""
    still_allowed = fn -> match?(%{id: ^id}, ShareLinks.session_of(Site.sessions(conn), token)) end
    json = fn -> json_of(sessions, id, &LiveViews.public_json(sessions, &1)) end
    follow = fn -> Streams.follow(conn, id, version(sessions, id), json, still_allowed) end
    key = "watch:" <> ClientAddresses.key(conn)
    Streams.counted(key, site.watch_streams.(), follow) || StreamSender.refused(conn)
  end

  defp version(sessions, id) do
    fn ->
      case LiveSessions.get(sessions, id) do
        nil -> :gone
        live -> LiveViews.version(sessions, live)
      end
    end
  end

  # The summary as it is now; the session gone meanwhile: none (`nil`: the stream ends)
  defp json_of(sessions, id, json) do
    case LiveSessions.get(sessions, id) do
      nil -> nil
      live -> json.(live)
    end
  end
end
