defmodule Randogeddon.Tracker.Web.SessionRoleRoutes do
  @moduledoc """
  A session's people (SessionRoleRoutes.kt's `peopleRoutes`, under `/api/sessions/{id}/people`, for its
  Session-Managers and Administrators): everyone with a part in it, who can still be given one, and giving (201),
  changing or taking (204) Session-Manager, support or watcher. And someone without an account invited to play in a
  new session (`newSessionRoutes`' `POST /api/sessions/new/invite`, for everyone logged in: only for an address that
  has no account). A path's `{id}` that can't be a session's, or of none, is `NO_SESSION` (404); a `{user}` that
  isn't an account's ID `NO_ACCOUNT` (404). A plug per action, as `Randogeddon.Tracker.Health`.

  The rest of `newSessionRoutes` (what a new session can use, its creation) comes with the sessions' administration,
  a later step.
  """

  @behaviour Plug

  alias Randogeddon.Tracker.Sessions.SessionPeople
  alias Randogeddon.Tracker.Web.AdminUserRoutes
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Requests
  alias Randogeddon.Tracker.Web.Site
  alias Randogeddon.Tracker.Web.ViewJson

  @impl Plug
  @spec init(atom()) :: atom()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
  def call(conn, action), do: Refusals.api_call(conn, fn -> answer(action, conn, Site.sessions(conn)) end)

  # Everyone with a part, with who asks and whether they may take their own Session-Manager part
  defp answer(:list, conn, sessions) do
    me = LoginGuards.actor(conn)
    people = SessionPeople.list(sessions, id(conn))
    Answers.json(conn, ViewJson.session_people(%{people | you: me.id, may_leave: me.administrator}))
  end

  defp answer(:choices, conn, sessions) do
    Answers.json(conn, Enum.map(SessionPeople.choices(sessions, id(conn)), &ViewJson.user_ref/1))
  end

  defp answer(:add, conn, sessions) do
    id = id(conn)
    language = Refusals.language(conn)

    Answers.with_body(conn, &Requests.add_person/1, fn conn, request ->
      person = SessionPeople.add(Site.context(conn), sessions, id, request, LoginGuards.actor(conn), language)
      Answers.json(conn, 201, ViewJson.session_person(person))
    end)
  end

  defp answer(:change, conn, sessions) do
    id = id(conn)
    user = AdminUserRoutes.user_id(conn)

    Answers.with_body(conn, &Requests.role/1, fn conn, request ->
      person = SessionPeople.change(sessions, id, user, request.role, LoginGuards.actor(conn))
      Answers.json(conn, ViewJson.session_person(person))
    end)
  end

  defp answer(:remove, conn, sessions) do
    :ok = SessionPeople.remove(sessions, id(conn), AdminUserRoutes.user_id(conn), LoginGuards.actor(conn))
    Answers.no_content(conn)
  end

  # Someone without an account, to play in a new session: an invitation (only for an address that has no account)
  defp answer(:invite, conn, _sessions) do
    language = Refusals.language(conn)
    by = LoginGuards.logged_in(conn).user

    Answers.with_body(conn, &Requests.invite/1, fn conn, request ->
      invited = SessionPeople.invite_new(Site.context(conn), request.email, request.suggested_name, by, language)
      Answers.json(conn, ViewJson.user_ref(invited))
    end)
  end

  @doc "The path's session ID, as it is (one that can't be a session's is refused where the session is looked up)."
  @spec id(Plug.Conn.t()) :: String.t()
  def id(conn), do: conn.path_params["id"] || ""
end
