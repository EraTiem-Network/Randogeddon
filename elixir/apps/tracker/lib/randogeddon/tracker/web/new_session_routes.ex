defmodule Randogeddon.Tracker.Web.NewSessionRoutes do
  @moduledoc """
  A new session (SessionRoleRoutes.kt's `newSessionRoutes`, for everyone logged in): the sessions they manage
  (`GET /api/manage`), what a new one can use, its ID and its YAMLs checked, an Administrator's seed generated
  elsewhere, its creation (`POST /api/sessions`: checked now, 202, and made in the background), how far that is, its
  log, and cancelling it; its creator becomes its Session-Manager. Each user goes at the pace of the form for what is
  the gateway's work (`Randogeddon.Tracker.Web.Pace`; 429 `TOO_FAST`). Someone new invited to it is
  `Randogeddon.Tracker.Web.SessionRoleRoutes`' `:invite`. A plug per action, as `Randogeddon.Tracker.Health`.
  """

  @behaviour Plug

  import Plug.Conn, only: [fetch_query_params: 1, send_resp: 3]

  alias Randogeddon.Core.Models.LogLines
  alias Randogeddon.Core.Models.SeedInfo
  alias Randogeddon.Core.Models.SeedUpload
  alias Randogeddon.Core.Parsing
  alias Randogeddon.Tracker.Sessions.Creations
  alias Randogeddon.Tracker.Sessions.NewSession
  alias Randogeddon.Tracker.Sessions.SessionAdmin
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Sessions.SessionRequests
  alias Randogeddon.Tracker.Web.AdminJson
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.Pace
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Site

  @doc "The query's `?since=` (the log lines after it); 0 without one."
  @spec since(Plug.Conn.t()) :: integer()
  def since(conn) do
    case conn |> query("since") |> Parsing.long_or_nil() do
      nil -> 0
      since -> since
    end
  end

  defp query(conn, name) do
    case fetch_query_params(conn).query_params[name] do
      value when is_binary(value) -> value
      _none -> ""
    end
  end

  @doc """
  Refuses (403, `problem`) a call that doesn't act as an Administrator; before its body is read, so nobody else gets a
  large upload taken in (LoginGuards.kt's `onlyAdministrators`).
  """
  @spec only_administrators!(Plug.Conn.t(), atom()) :: :ok
  def only_administrators!(conn, problem \\ :only_administrators) do
    if LoginGuards.actor(conn).administrator, do: :ok, else: SessionProblemError.raise!(403, problem)
  end

  @impl Plug
  @spec init(atom()) :: atom()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
  def call(conn, action) do
    Refusals.api_call(conn, fn -> answer(action, conn, Site.of(conn).creations, LoginGuards.actor(conn)) end)
  end

  # The panel: the sessions the user manages (an Administrator: every session), and what a new one can use
  defp answer(:manage, conn, _creations, user),
    do: Answers.json(conn, AdminJson.overview(SessionAdmin.overview(Site.admin(conn), user)))

  defp answer(:new, conn, _creations, user) do
    :ok = paced!(conn, "new")
    Answers.json(conn, AdminJson.new_session(SessionAdmin.new_session(Site.admin(conn), user)))
  end

  # Whether an ID can be a new session's (its form, unwanted words, taken): no content, or why not
  defp answer(:id, conn, creations, _user) do
    :ok = paced!(conn, "id")
    :ok = Creations.check_id!(creations, conn |> query("id") |> String.trim())
    Answers.no_content(conn)
  end

  # The slots of the uploaded YAMLs, before the players are assigned; games the release lacks are problems
  defp answer(:inspect, conn, _creations, _user) do
    :ok = paced!(conn, "inspect")

    Answers.with_body(conn, &SessionRequests.to_inspect/1, fn conn, request ->
      Answers.json(conn, AdminJson.inspected(NewSession.look_at_yamls(Site.admin(conn).client, request)))
    end)
  end

  # A seed generated elsewhere (Administrators): checked by the gateway and kept there for the session to come
  defp answer(:seed, conn, creations, user) do
    :ok = only_administrators!(conn, :only_administrators_seed)

    Answers.with_model(conn, &SeedUpload.from_json/1, fn conn, upload ->
      Answers.raw_json(conn, 200, SeedInfo.to_json(Creations.take_seed(creations, upload, user)))
    end)
  end

  defp answer(:drop_seed, conn, creations, user) do
    :ok = Creations.drop_seed(creations, conn.path_params["token"], user)
    Answers.no_content(conn)
  end

  # Checks it now; it generates and is set up in the background
  defp answer(:create, conn, creations, user) do
    Answers.with_body(conn, &SessionRequests.create/1, fn conn, request ->
      Answers.json(conn, 202, AdminJson.creation(Creations.create(creations, request, user)))
    end)
  end

  # A new session being created (its creator's, or for an Administrator anyone's): how far, how it ended, its log.
  # Without an ID: the caller's newest, for their page after a reload (no content: none)
  defp answer(:own_creation, conn, creations, user), do: creation(conn, Creations.own_creation(creations, user))
  defp answer(:creation, conn, creations, user), do: creation(conn, Creations.creation(creations, id(conn), user))

  # Cancels it while it generates; one that ended is forgotten
  defp answer(:cancel, conn, creations, user) do
    :ok = Creations.cancel(creations, id(conn), user)
    Answers.no_content(conn)
  end

  # Generate.py's output after ?since= (a part at a time), or all of it with the command that ran, as a file
  defp answer(:log, conn, creations, user) do
    case Creations.creation_log(creations, id(conn), since(conn), user) do
      nil -> send_resp(conn, 404, "")
      lines -> Answers.raw_json(conn, 200, LogLines.to_json(lines))
    end
  end

  defp answer(:log_text, conn, creations, user) do
    case Creations.creation_log_text(creations, id(conn), user) do
      nil -> send_resp(conn, 404, "")
      # The ID is a creation's: nothing in it a header couldn't carry
      text -> conn |> Answers.attachment("generation-#{id(conn)}.log") |> Answers.text(text)
    end
  end

  defp creation(conn, nil), do: Answers.no_content(conn)
  defp creation(conn, creation), do: Answers.json(conn, AdminJson.creation(creation))

  defp id(conn), do: conn.path_params["id"] || ""

  # Refuses (429) a call of the user's to `what` that comes faster than the pace lets it
  defp paced!(conn, what) do
    key = "#{what}:#{LoginGuards.logged_in(conn).user.id}"
    if Pace.take(Site.of(conn).pace, key), do: :ok, else: SessionProblemError.raise!(429, :too_fast)
  end
end
