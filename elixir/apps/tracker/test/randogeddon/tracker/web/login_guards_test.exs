defmodule Randogeddon.Tracker.Web.LoginGuardsTest do
  # RequireLoginTest.kt: the login guards in a router of their own (as the Kotlin test's routes), with a login check of
  # the test's (`LoginCheck`'s functions); the handlers say who got through
  use ExUnit.Case, async: true

  import Plug.Conn, only: [put_req_header: 3, put_private: 3]
  import Plug.Test

  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Web.Cookies
  alias Randogeddon.Tracker.Web.LoginCheck
  alias Randogeddon.Tracker.Web.Site

  defmodule Handler do
    @moduledoc false
    @behaviour Plug

    alias Randogeddon.Tracker.Web.LoginGuards
    alias Randogeddon.Tracker.Web.Refusals

    @impl Plug
    @spec init(atom()) :: atom()
    def init(action), do: action

    @impl Plug
    @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
    def call(conn, :sessions), do: text(conn, "sessions of #{name(conn)}")
    def call(conn, :state), do: text(conn, "state of #{conn.path_params["id"]} for #{name(conn)}")
    def call(conn, :manage), do: text(conn, "managing #{conn.path_params["id"]}")
    def call(conn, :support), do: text(conn, "helping")
    def call(conn, :watchers), do: text(conn, "watchers")
    def call(conn, :all_sessions), do: text(conn, "all sessions")
    def call(conn, :healthz), do: text(conn, "ok")

    # As manageRoutes' logs: for Administrators only, by the login, not the account
    def call(conn, :logic_log), do: only_administrators(conn, :only_administrators, "logic log")

    # As newSessionRoutes' seed upload: refused before its body is read
    def call(conn, :seed), do: only_administrators(conn, :only_administrators_seed, "seed")

    defp name(conn), do: LoginGuards.logged_in(conn).user.name

    defp only_administrators(conn, problem, answer) do
      if LoginGuards.actor(conn).administrator,
        do: text(conn, answer),
        else: Refusals.refuse(conn, 403, problem, [])
    end

    defp text(conn, text) do
      send(self(), :handled)
      Plug.Conn.send_resp(conn, 200, text)
    end
  end

  defmodule Router do
    @moduledoc false
    use Phoenix.Router, helpers: false

    alias Randogeddon.Tracker.Web.LoginGuards
    alias Randogeddon.Tracker.Web.LoginGuardsTest.Handler

    pipeline :login do
      plug LoginGuards, :require_login
    end

    pipeline :member do
      plug LoginGuards, :session_member
    end

    pipeline :managers do
      plug LoginGuards, {:session_role, ["manager"]}
    end

    pipeline :support do
      plug LoginGuards, {:session_role, ["support"]}
    end

    pipeline :watchers do
      plug LoginGuards, {:session_role, ["player", "support", "manager"]}
    end

    pipeline :administrators do
      plug LoginGuards, :administrator
    end

    scope "/api" do
      pipe_through :login

      get "/sessions", Handler, :sessions
      post "/sessions/new/seed", Handler, :seed

      scope "/sessions/:id" do
        pipe_through :member

        get "/state", Handler, :state

        scope "/manage" do
          pipe_through :managers

          get "/", Handler, :manage
          get "/logic/log", Handler, :logic_log
        end

        scope "/support" do
          pipe_through :support
          get "/", Handler, :support
        end

        scope "/watchers" do
          pipe_through :watchers
          get "/", Handler, :watchers
        end
      end

      scope "/admin" do
        pipe_through :administrators
        get "/sessions", Handler, :all_sessions
      end
    end

    get "/healthz", Handler, :healthz
  end

  defp user(name, more), do: struct!(%User{id: "id-#{name}", name: name, password_hash: "hash"}, more)

  # Alice plays in brave-otter, Pete only in quiet-fox, Sam manages brave-otter, Stu supports it, Wanda watches it;
  # Mallory has a login but is in none; Ada is an Administrator, Grace one without two-factor login, Gail too, who also
  # manages brave-otter. Administrators by the rule without single sign-on and with ADMIN_PASSWORD_LOGIN
  @users %{
    "a" => {"alice", []},
    "m" => {"Mallory", []},
    "ada" => {"Ada", [administrator: true, two_factor: true]},
    "g" => {"Grace", [administrator: true]},
    "p" => {"Pete", []},
    "s" => {"Sam", []},
    "stu" => {"Stu", []},
    "w" => {"Wanda", []},
    "gail" => {"Gail", [administrator: true]}
  }

  @roles %{
    "brave-otter" => %{
      "id-alice" => "player",
      "id-Sam" => "manager",
      "id-Stu" => "support",
      "id-Wanda" => "watcher",
      "id-Gail" => "manager"
    },
    "quiet-fox" => %{"id-Pete" => "player"}
  }

  # By the account, as the sessions know it (an Administrator's login that may not act as one is the same person)
  defp role_in(%User{id: id}, session), do: get_in(@roles, [session, id])

  defp check(password_login \\ true) do
    %LoginCheck{
      user_of: fn token ->
        case @users[token] do
          {name, more} -> user(name, more)
          nil -> nil
        end
      end,
      administrator_problem: &LoginService.admin_login_problem(&1, nil, password_login),
      may_see: fn user, id -> user.administrator or role_in(user, id) != nil end,
      role_in: &role_in/2
    }
  end

  defp get(path, who \\ nil, logins \\ check()), do: request(:get, path, who, logins, nil)

  defp request(method, path, who, logins, body) do
    {:ok, config} = Config.from_env(%{"COOKIE_SECURE" => "false"})
    site = %{Site.new(config) | logins: logins}
    conn = method |> conn(path, body) |> put_private(:tracker_site, site)
    conn = if who, do: put_req_header(conn, "cookie", "#{Cookies.session()}=#{who}"), else: conn
    Router.call(conn, Router.init([]))
  end

  defp handled? do
    receive do
      :handled -> true
    after
      0 -> false
    end
  end

  test "without a login the session data is refused and the handler never runs" do
    response = get("/api/sessions/brave-otter/state")
    assert response.status == 401
    refute response.resp_body =~ "state"
    refute handled?()
    assert get("/api/sessions/brave-otter/state", "unknown").status == 401
    refute handled?()
  end

  test "without a login the guards under the login's say nothing more" do
    for path <- ~w(/api/sessions/brave-otter/state /api/sessions/brave-otter/manage /api/sessions/brave-otter/support
                   /api/admin/sessions) do
      response = get(path)
      assert response.status == 401, path
      assert response.resp_body =~ "NOT_LOGGED_IN", path
    end

    refute handled?()
  end

  test "someone in no session gets in, but sees no session" do
    assert get("/api/sessions/brave-otter/state", "m").status == 403
    refute handled?()
    # Their (empty) list of sessions, their settings: an account belongs to a person, not to a session
    assert get("/api/sessions", "m").resp_body == "sessions of Mallory"
  end

  test "a player sees their own sessions, not the others" do
    assert get("/api/sessions/brave-otter/state", "p").status == 403
    assert get("/api/sessions/no-such-one/state", "p").status == 403
    refute handled?()
    assert get("/api/sessions/quiet-fox/state", "p").resp_body == "state of quiet-fox for Pete"
    assert get("/api/sessions", "p").resp_body == "sessions of Pete"
  end

  test "an admin sees every session" do
    assert get("/api/sessions/brave-otter/state", "ada").resp_body == "state of brave-otter for Ada"
    assert get("/api/sessions/quiet-fox/state", "ada").resp_body == "state of quiet-fox for Ada"
  end

  test "a player of the session gets through" do
    response = get("/api/sessions/brave-otter/state", "a")
    assert {response.status, response.resp_body} == {200, "state of brave-otter for alice"}
    assert handled?()
  end

  test "the admin routes are for admins only" do
    assert get("/api/admin/sessions").status == 401
    assert get("/api/admin/sessions", "a").status == 403
    # An admin without two-factor login sets it up first
    grace = get("/api/admin/sessions", "g")
    assert grace.status == 403
    assert grace.resp_body =~ "two-factor"
    refute handled?()
    assert get("/api/admin/sessions", "ada").resp_body == "all sessions"
    assert handled?()
  end

  test "without single sign-on and ADMIN_PASSWORD_LOGIN no login acts as an Administrator, two-factor or not" do
    none = check(false)

    for who <- ["ada", "g"] do
      panel = get("/api/admin/sessions", who, none)
      assert panel.status == 403, who
      assert panel.resp_body =~ "ONLY_ADMINISTRATORS", panel.resp_body
      # Another session, its management: as for any user
      assert get("/api/sessions/quiet-fox/state", who, none).status == 403, who
      assert get("/api/sessions/quiet-fox/manage", who, none).status == 403, who
    end

    refute handled?()
    assert get("/api/sessions/brave-otter/manage/logic/log", "gail", none).status == 403
    # What they have a part in stays theirs: Gail manages brave-otter
    assert get("/api/sessions/brave-otter/manage", "gail", none).resp_body == "managing brave-otter"
    assert get("/api/sessions", "ada", none).resp_body == "sessions of Ada"
  end

  test "routes outside the branch stay open" do
    assert get("/healthz").resp_body == "ok"
  end

  test "a bridge key set as the cookie is no login" do
    bridge = %{check() | user_of: fn _token -> user("alice", login_method: "bridge") end}
    assert get("/api/sessions", "a", bridge).status == 401
  end

  test "a session is managed by its Session-Managers and Administrators" do
    assert get("/api/sessions/brave-otter/manage", "s").resp_body == "managing brave-otter"
    assert get("/api/sessions/quiet-fox/manage", "ada").resp_body == "managing quiet-fox"
    # A player of it, a Session-Manager of another one, an Administrator without two-factor login
    assert get("/api/sessions/brave-otter/manage", "a").status == 403
    assert get("/api/sessions/quiet-fox/manage", "s").status == 403
    grace = get("/api/sessions/quiet-fox/manage", "g")
    assert grace.status == 403
    assert grace.resp_body =~ "two-factor"
    # Managing doesn't make Sam an Administrator
    assert get("/api/admin/sessions", "s").status == 403
  end

  test "a session's logs are for Administrators whose login may act as one, not for every manager" do
    assert get("/api/sessions/brave-otter/manage/logic/log", "ada").resp_body == "logic log"
    # Sam manages it; Gail too, and her account is an Administrator's, but not her login (no two-factor login)
    for who <- ["s", "gail"] do
      refused = get("/api/sessions/brave-otter/manage/logic/log", who)
      assert refused.status == 403, who
      assert refused.resp_body =~ "ONLY_ADMINISTRATORS", refused.resp_body
    end

    assert get("/api/sessions/brave-otter/manage", "gail").resp_body == "managing brave-otter"
  end

  test "a seed from elsewhere is refused before its body is read, unless from an Administrator" do
    body = String.duplicate("x", 100_000)

    for who <- ["w", "m", "s", "g"] do
      refused = request(:post, "/api/sessions/new/seed", who, check(), body)
      assert refused.status == 403, who
      assert refused.resp_body =~ "ONLY_ADMINISTRATORS_SEED", refused.resp_body
    end

    assert request(:post, "/api/sessions/new/seed", "ada", check(), body).resp_body == "seed"
  end

  test "an Administrator reads other sessions only with a login that may act as one" do
    # Grace's login (no two-factor) reads no more than any user's, and she is told why
    grace = get("/api/sessions/quiet-fox/state", "g")
    assert grace.status == 403
    assert grace.resp_body =~ "two-factor", grace.resp_body
    refute handled?()
    # Ada (two-factor login) sees a session she has no part in
    assert get("/api/sessions/quiet-fox/state", "ada").resp_body == "state of quiet-fox for Ada"
  end

  test "support helps, watchers only watch, players, support and Session-Managers add watchers" do
    status = fn path, who -> get(path, who).status end
    # Watchers and support see the session
    assert status.("/api/sessions/brave-otter/state", "w") == 200
    assert status.("/api/sessions/brave-otter/state", "stu") == 200
    # Support: their own routes, not the management
    assert get("/api/sessions/brave-otter/support", "stu").resp_body == "helping"
    assert status.("/api/sessions/brave-otter/manage", "stu") == 403
    for who <- ["a", "s", "w", "p"], do: assert(status.("/api/sessions/brave-otter/support", who) == 403, who)
    assert status.("/api/sessions/quiet-fox/support", "ada") == 200
    # Watchers: added by players, support and Session-Managers (and Administrators), not by watchers
    for who <- ["a", "s", "ada", "stu"], do: assert(status.("/api/sessions/brave-otter/watchers", who) == 200, who)
    for who <- ["w", "p", "m"], do: assert(status.("/api/sessions/brave-otter/watchers", who) == 403, who)
  end
end
