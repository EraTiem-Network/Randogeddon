defmodule Randogeddon.Tracker.Web.BridgeTest do
  # BridgeTest.kt's parts of this step: a bridge key reaches the bridge's routes and nothing else (in a router of the
  # test's, as the Kotlin test's routes); the downloads, their checksums and which build is served for a name. The
  # palettes' part comes with `/bridge/info`
  use ExUnit.Case, async: true

  import Plug.Conn, only: [put_req_header: 3, put_private: 3]
  import Plug.Test

  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Web.BridgeRoutes
  alias Randogeddon.Tracker.Web.LoginCheck
  alias Randogeddon.Tracker.Web.Site

  @moduletag :tmp_dir

  defmodule Handler do
    @moduledoc false
    @behaviour Plug

    alias Randogeddon.Tracker.Web.LoginGuards

    @impl Plug
    @spec init(atom()) :: atom()
    def init(action), do: action

    @impl Plug
    @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
    def call(conn, :account), do: text(conn, "settings of #{LoginGuards.logged_in(conn).user.name}")
    def call(conn, :sessions), do: text(conn, "sessions of #{LoginGuards.logged_in(conn).user.name}")
    def call(conn, :connection), do: text(conn, "connection to #{conn.path_params["id"]}")

    defp text(conn, text), do: Plug.Conn.send_resp(conn, 200, text)
  end

  defmodule Router do
    @moduledoc false
    use Phoenix.Router, helpers: false

    alias Randogeddon.Tracker.Web.BridgeTest.Handler
    alias Randogeddon.Tracker.Web.LoginGuards

    pipeline :login do
      plug LoginGuards, :require_login
    end

    pipeline :bridge_key do
      plug LoginGuards, :bridge_key
    end

    pipeline :member do
      plug LoginGuards, :session_member
    end

    scope "/api" do
      pipe_through :login
      get "/account", Handler, :account
    end

    scope "/bridge" do
      pipe_through :bridge_key

      get "/sessions", Handler, :sessions

      scope "/sessions/:id" do
        pipe_through :member
        get "/connection", Handler, :connection
      end
    end
  end

  @alice %User{id: "id-alice", name: "alice", password_hash: "hash"}

  # Alice's cookie `a`, her bridge key `rgb_alice`; the store would answer the key for the cookie too
  defp request(path, header) do
    {:ok, config} = Config.from_env(%{"COOKIE_SECURE" => "false"})
    key_user = %{@alice | login_method: LoginService.method(:bridge)}

    logins = %LoginCheck{
      user_of: fn token -> %{"a" => @alice, "rgb_alice" => key_user}[token] end,
      administrator_problem: &LoginService.admin_login_problem(&1, nil, true),
      may_see: fn _user, id -> id == "brave-otter" end,
      role_in: fn _user, id -> if id == "brave-otter", do: "player" end
    }

    site = %{Site.new(config) | logins: logins, bridge_user_of: fn key -> if key == "rgb_alice", do: key_user end}
    conn = :get |> conn(path) |> put_private(:tracker_site, site)
    conn = if header, do: put_req_header(conn, elem(header, 0), elem(header, 1)), else: conn
    Router.call(conn, Router.init([]))
  end

  defp bearer(key), do: {"authorization", "Bearer #{key}"}
  defp cookie(token), do: {"cookie", "randogeddon_session=#{token}"}

  test "a bridge key reaches the bridge's routes" do
    assert request("/bridge/sessions", bearer("rgb_alice")).resp_body == "sessions of alice"
    connection = request("/bridge/sessions/brave-otter/connection", bearer("rgb_alice"))
    assert connection.resp_body == "connection to brave-otter"
    # Still only the sessions the user is part of
    assert request("/bridge/sessions/quiet-fox/connection", bearer("rgb_alice")).status == 403
  end

  test "without a valid key the bridge's routes answer 401, and a cookie doesn't count" do
    assert request("/bridge/sessions", nil).status == 401
    assert request("/bridge/sessions", bearer("rgb_ended")).status == 401
    with_cookie = request("/bridge/sessions", cookie("a"))
    assert with_cookie.status == 401
    assert with_cookie.resp_body =~ "BRIDGE_KEY_GONE"
  end

  test "a bridge key reaches nothing else, not as a bearer and not as the cookie" do
    assert request("/api/account", bearer("rgb_alice")).status == 401
    assert request("/api/account", cookie("rgb_alice")).status == 401
    assert request("/api/account", cookie("a")).resp_body == "settings of alice"
  end

  test "the downloads are the builds in the directory, with their version", %{tmp_dir: dir} do
    assert BridgeRoutes.downloads(dir).version == nil
    File.write!(Path.join(dir, "VERSION"), "0.12.2\n")
    File.write!(Path.join(dir, "randogeddon-bridge-0.12.2-windows-amd64.exe"), "exe")
    # One from before 0.19.7, without its version in the name
    File.write!(Path.join(dir, "randogeddon-bridge-linux-arm64"), "elf")
    File.write!(Path.join(dir, "notes.txt"), "not a build")
    File.write!(Path.join(dir, "randogeddon-bridge-notaversion-linux-amd64"), "not a build either")
    offered = BridgeRoutes.downloads(dir)
    assert offered.version == "0.12.2"
    assert Enum.map(offered.downloads, &{&1.os, &1.arch}) == [{"linux", "arm64"}, {"windows", "amd64"}]
    assert List.last(offered.downloads).bytes == 3
    refute offered.signed
    # Their checksums as sha256sum writes them (of "elf" and "exe"); nothing else of the directory
    lines = dir |> BridgeRoutes.checksums() |> String.trim() |> String.split("\n")
    assert lines |> hd() |> String.split("  ") |> hd() |> String.length() == 64

    assert Enum.map(lines, &(&1 |> String.split("  ") |> List.last())) ==
             ["randogeddon-bridge-linux-arm64", "randogeddon-bridge-0.12.2-windows-amd64.exe"]

    exe = :sha256 |> :crypto.hash("exe") |> Base.encode16(case: :lower)
    assert List.last(lines) == "#{exe}  randogeddon-bridge-0.12.2-windows-amd64.exe"
    assert List.last(offered.downloads).file == "randogeddon-bridge-0.12.2-windows-amd64.exe"

    assert BridgeRoutes.downloads_json(offered) == %{
             "version" => "0.12.2",
             "downloads" => [
               %{"os" => "linux", "arch" => "arm64", "file" => "randogeddon-bridge-linux-arm64", "bytes" => 3},
               %{
                 "os" => "windows",
                 "arch" => "amd64",
                 "file" => "randogeddon-bridge-0.12.2-windows-amd64.exe",
                 "bytes" => 3
               }
             ],
             "signed" => false
           }
  end

  test "a build is served by its name, and for another version's name or none the build for that system" do
    offered = %{
      version: "0.12.2",
      downloads: [
        %{os: "linux", arch: "arm64", file: "randogeddon-bridge-0.12.2-linux-arm64", bytes: 3},
        %{os: "windows", arch: "amd64", file: "randogeddon-bridge-0.12.2-windows-amd64.exe", bytes: 3}
      ],
      signed: false
    }

    exe = "randogeddon-bridge-0.12.2-windows-amd64.exe"
    assert BridgeRoutes.build_for(offered, exe).file == exe
    # A bridge from before asks by the name without the version, or by its own version's
    assert BridgeRoutes.build_for(offered, "randogeddon-bridge-windows-amd64.exe").file == exe
    assert BridgeRoutes.build_for(offered, "randogeddon-bridge-0.11.0-windows-amd64.exe").file == exe
    linux = "randogeddon-bridge-0.12.2-linux-arm64"
    assert BridgeRoutes.build_for(offered, "randogeddon-bridge-dev-linux-arm64").file == linux
    # No build for that system, or not a build's name at all
    assert BridgeRoutes.build_for(offered, "randogeddon-bridge-macos-arm64") == nil
    assert BridgeRoutes.build_for(offered, "SHA256SUMS") == nil
    assert BridgeRoutes.build_for(offered, "../randogeddon-bridge-0.12.2-linux-arm64") == nil
  end
end
