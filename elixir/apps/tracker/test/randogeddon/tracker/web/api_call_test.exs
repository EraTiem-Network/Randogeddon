defmodule Randogeddon.Tracker.Web.ApiCallTest do
  # ApiCallTest.kt's parts of 0.26.17: an account's, a session's and the gateway's problems are answered, not failed;
  # what the gateway's client said goes only to those who run the session. In a router of the test's own with the
  # login guards and a login check of the test's (as LoginGuardsTest)
  use ExUnit.Case, async: true

  import Plug.Conn, only: [put_req_header: 3, put_private: 3]
  import Plug.Test

  alias Randogeddon.Core.Models.ApiError
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Sessions.Directory
  alias Randogeddon.Tracker.Sessions.KnownSession
  alias Randogeddon.Tracker.Web.Cookies
  alias Randogeddon.Tracker.Web.LoginCheck
  alias Randogeddon.Tracker.Web.Site

  # What the gateway's client says when it can't reach it: the internal host and port
  @unreachable "The gateway can't be reached: Connection refused: gateway:8001"

  defmodule Handler do
    @moduledoc false
    @behaviour Plug

    alias Randogeddon.Tracker.Accounts.AccountProblemError
    alias Randogeddon.Tracker.Sessions.Directory
    alias Randogeddon.Tracker.Sessions.GameServerUnavailableError
    alias Randogeddon.Tracker.Sessions.SessionProblemError
    alias Randogeddon.Tracker.Web.Refusals
    alias Randogeddon.Tracker.Web.Site

    @unreachable "The gateway can't be reached: Connection refused: gateway:8001"

    @impl Plug
    @spec init(atom()) :: atom()
    def init(action), do: action

    @impl Plug
    @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
    def call(conn, action), do: Refusals.api_call(conn, fn -> answer(action, conn) end)

    # As the people and watchers routes: an ID that can't be a session's
    defp answer(:people, conn) do
      session = Directory.require!(Site.sessions(conn), conn.path_params["id"])
      Plug.Conn.send_resp(conn, 200, "people of #{session.id}")
    end

    defp answer(:account, _conn), do: AccountProblemError.raise!(404, :no_account)
    defp answer(:session, _conn), do: SessionProblemError.raise!(409, :reopen_to_start)
    # As the files, the spoiler and the panel's game server: the gateway is away
    defp answer(:gateway, _conn), do: raise(GameServerUnavailableError, status: 502, message: @unreachable)
  end

  defmodule Router do
    @moduledoc false
    use Phoenix.Router, helpers: false

    alias Randogeddon.Tracker.Web.ApiCallTest.Handler
    alias Randogeddon.Tracker.Web.LoginGuards

    pipeline :login do
      plug LoginGuards, :require_login
    end

    pipeline :member do
      plug LoginGuards, :session_member
    end

    pipeline :managers do
      plug LoginGuards, {:session_role, ["manager"]}
    end

    scope "/api" do
      pipe_through :login

      # Outside a session (a new one's routes): only an Administrator reads it
      get "/sessions/new", Handler, :gateway

      scope "/sessions/:id" do
        pipe_through :member

        get "/people", Handler, :people
        get "/account", Handler, :account
        get "/session", Handler, :session
        get "/files", Handler, :gateway

        scope "/manage" do
          pipe_through :managers
          get "/server", Handler, :gateway
        end
      end
    end
  end

  defp user(name, more), do: struct!(%User{id: "id-#{name}", name: name, password_hash: "hash"}, more)

  # Alice plays in brave-otter, Sam manages it, Stu supports it, Grace (no two-factor login) plays in it too; Ada is
  # an Administrator
  @users %{
    "a" => {"alice", []},
    "s" => {"Sam", []},
    "stu" => {"Stu", []},
    "ada" => {"Ada", [administrator: true, two_factor: true]},
    "g" => {"Grace", [administrator: true]}
  }

  @roles %{"id-alice" => "player", "id-Sam" => "manager", "id-Stu" => "support", "id-Grace" => "player"}

  # By the account, as the sessions know it (an Administrator's login that may not act as one is the same person)
  defp role_in(%User{id: id}, "brave-otter"), do: @roles[id]
  defp role_in(_user, _session), do: nil

  defp check do
    %LoginCheck{
      user_of: fn token ->
        case @users[token] do
          {name, more} -> user(name, more)
          nil -> nil
        end
      end,
      administrator_problem: &LoginService.admin_login_problem(&1, nil, true),
      may_see: fn user, id -> user.administrator or role_in(user, id) != nil end,
      role_in: &role_in/2
    }
  end

  # The sessions: brave-otter alone (Directory.require!/2 asks them)
  defp sessions do
    session = %KnownSession{id: "brave-otter", record: nil}
    %Directory{get: fn id -> if id == "brave-otter", do: session end, all: fn -> [session] end}
  end

  defp get_as(path, who) do
    {:ok, config} = Config.from_env(%{"COOKIE_SECURE" => "false"})
    site = %{Site.new(config, nil, sessions()) | logins: check()}
    conn = :get |> conn(path) |> put_private(:tracker_site, site)
    conn = put_req_header(conn, "cookie", "#{Cookies.session()}=#{who}")
    Router.call(conn, Router.init([]))
  end

  defp error(conn) do
    {:ok, error} = ApiError.from_json(conn.resp_body)
    error
  end

  test "an account's, a session's and the gateway's problems are answered, not failed" do
    # Ada passes the session's guard for any ID; one that can't be a session's is 404, not 500
    nosuch = get_as("/api/sessions/No_Such!/people", "ada")
    assert nosuch.status == 404
    assert error(nosuch).code == "NO_SESSION"
    assert get_as("/api/sessions/brave-otter/people", "ada").resp_body == "people of brave-otter"
    assert get_as("/api/sessions/brave-otter/account", "ada").status == 404
    assert error(get_as("/api/sessions/brave-otter/account", "ada")).code == "NO_ACCOUNT"
    assert get_as("/api/sessions/brave-otter/session", "a").status == 409
    away = get_as("/api/sessions/brave-otter/files", "a")
    assert away.status == 502
    assert error(away).code == "GATEWAY_UNREACHABLE"
    assert error(away).message == "The gateway can't be reached"
  end

  test "what the gateway said goes only to those who run the session" do
    # Its Session-Manager and an Administrator read it, on the session's routes and on its management's
    for {path, who} <- [{"files", "s"}, {"files", "ada"}, {"manage/server", "s"}, {"manage/server", "ada"}] do
      assert error(get_as("/api/sessions/brave-otter/#{path}", who)).detail == @unreachable, "#{path} #{who}"
    end

    # A player, support, an Administrator whose login may not act as one: the problem without the internal address
    for who <- ["a", "stu", "g"] do
      away = get_as("/api/sessions/brave-otter/files", who)
      assert away.status == 502, who
      assert error(away).detail == nil, who
      refute away.resp_body =~ "gateway:8001", who
    end

    # Outside a session only an Administrator
    assert error(get_as("/api/sessions/new", "ada")).detail == @unreachable
    assert error(get_as("/api/sessions/new", "s")).detail == nil
  end
end
