defmodule Randogeddon.Tracker.Web.WatchRoutes do
  @moduledoc """
  A session's watchers and share link (WatchRoutes.kt's `watcherRoutes`, under `/api/sessions/{id}`, for its players,
  support and Session-Managers, and Administrators): who watches it, who can still watch, adding (201) and taking
  (204) a watcher (`/watchers`); whether a share link is on, by whom and since when, a new one (201, with its token:
  the only time it is shown) and turning it off (204) (`/share`). As `Randogeddon.Tracker.Web.SessionRoleRoutes`, a
  path's `{id}` of no session is `NO_SESSION` (404), a `{user}` that isn't an account's ID `NO_ACCOUNT` (404).

  Not here: a session's support routes (`supportRoutes`) are `Randogeddon.Tracker.Web.CheatRoutes`', the pages a share
  link opens (`publicWatchRoutes`) `Randogeddon.Tracker.Web.LiveRoutes`'.
  """

  @behaviour Plug

  alias Randogeddon.Tracker.Sessions.SessionPeople
  alias Randogeddon.Tracker.Sessions.ShareLinks
  alias Randogeddon.Tracker.Web.AdminUserRoutes
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Requests
  alias Randogeddon.Tracker.Web.SessionRoleRoutes
  alias Randogeddon.Tracker.Web.Site
  alias Randogeddon.Tracker.Web.ViewJson

  @impl Plug
  @spec init(atom()) :: atom()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
  def call(conn, action) do
    Refusals.api_call(conn, fn ->
      answer(action, conn, Site.sessions(conn), SessionRoleRoutes.id(conn), LoginGuards.logged_in(conn).user)
    end)
  end

  defp answer(:watchers, conn, sessions, id, _user) do
    Answers.json(conn, ViewJson.session_people(SessionPeople.watchers(sessions, id)))
  end

  defp answer(:watcher_choices, conn, sessions, id, _user) do
    Answers.json(conn, Enum.map(SessionPeople.choices(sessions, id), &ViewJson.user_ref/1))
  end

  defp answer(:add_watcher, conn, sessions, id, user) do
    language = Refusals.language(conn)

    Answers.with_body(conn, &Requests.watcher/1, fn conn, request ->
      person = SessionPeople.add_watcher(Site.context(conn), sessions, id, request, user, language)
      Answers.json(conn, 201, ViewJson.session_person(person))
    end)
  end

  defp answer(:remove_watcher, conn, sessions, id, user) do
    :ok = SessionPeople.remove_watcher(sessions, id, AdminUserRoutes.user_id(conn), user)
    Answers.no_content(conn)
  end

  defp answer(:share, conn, sessions, id, _user) do
    Answers.json(conn, ViewJson.share_link_view(ShareLinks.view(sessions, id)))
  end

  defp answer(:make_share, conn, sessions, id, user) do
    Answers.json(conn, 201, ViewJson.share_link_view(ShareLinks.create(sessions, id, user.name)))
  end

  defp answer(:end_share, conn, sessions, id, user) do
    :ok = ShareLinks.remove(sessions, id, user.name)
    Answers.no_content(conn)
  end
end
