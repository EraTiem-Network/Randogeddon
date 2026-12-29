defmodule Randogeddon.Tracker.CliTest do
  # The host's commands: which command the arguments name, and against a real PostgreSQL (without TEST_DATABASE_URL left
  # out) what each does and says. The program around them (`main/1`) runs only in the release
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.Repo
  alias Randogeddon.Core.Stores.LoginSessions
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.SlotPasswords
  alias Randogeddon.Core.Stores.TwoFactor
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Core.TestDatabase
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Accounts.PasswordHasher
  alias Randogeddon.Tracker.Accounts.SingleSignOn
  alias Randogeddon.Tracker.Cli
  alias Randogeddon.Tracker.Config

  @moduletag :tmp_dir

  # What `args` print and say to stderr, and the code they end with
  defp cli(args, config) do
    parent = self()

    err =
      capture_io(:stderr, fn ->
        out = capture_io(fn -> send(parent, {:code, args |> Cli.command() |> Cli.run(config)}) end)
        send(parent, {:out, out})
      end)

    assert_received {:code, code}
    assert_received {:out, out}
    {code, out, err}
  end

  defp config(env \\ %{}) do
    {:ok, config} = Config.from_env(env)
    config
  end

  test "the arguments name the command" do
    assert Cli.command(["admins"]) == :admins
    assert Cli.command(["admins", "--reset-2fa", "Ada"]) == {:reset_two_factor, "Ada"}
    assert Cli.command(["slots", "--json", "brave-otter"]) == {:slots, "brave-otter", true}
    assert Cli.command(["slots", "brave-otter"]) == {:slots, "brave-otter", false}

    for args <- [
          ["admins", "--create"],
          ["admins", "Ada"],
          ["logins"],
          ["sessions", "x"],
          ["serve"],
          ["logins", "-x", "y"]
        ] do
      assert Cli.command(args) == :usage
    end
  end

  test "help says what there is; what isn't a command says it on stderr" do
    assert {0, "Usage: randogeddon [command]" <> _rest, ""} = cli(["help"], config())
    assert {2, "", "Usage: randogeddon [command]" <> _rest} = cli(["admin"], config())
  end

  test "Administrators are made here only where they log in with a password" do
    for action <- ["--create", "--grant", "--login"] do
      assert {1, "", err} = cli(["admins", action, "Ada"], config())
      assert err =~ "ADMIN_PASSWORD_LOGIN=true for local testing"
    end
  end

  describe "with a database" do
    @describetag :database

    setup do
      name = TestDatabase.create_empty("cli")
      on_exit(fn -> TestDatabase.drop_database(name) end)
      :ok = TestDatabase.apply_migrations(name)
      {:ok, connect} = DatabaseConfig.connect(TestDatabase.owner_config(name))
      Repo.put_connect_options(Database.repo_options(connect, 2))
      start_supervised!(Repo)
      :ok
    end

    setup s do
      %{config: config(%{"ADMIN_PASSWORD_LOGIN" => "true", "DATA_DIR" => s.tmp_dir})}
    end

    # The password a command printed for `name`
    defp printed(out, name) do
      line = out |> String.split("\n") |> Enum.find(&String.starts_with?(&1, name <> " "))
      line |> String.replace_prefix(name, "") |> String.trim()
    end

    defp logged_in(user, method) do
      token = "hash-#{method}-#{System.unique_integer([:positive])}"
      :ok = LoginSessions.create(token, user.id, DateTime.add(DateTime.utc_now(), 3600), method: method)
      fn -> LoginSessions.user_of(token, DateTime.utc_now()) != nil end
    end

    test "a login is made, reset, made an Administrator's and taken back", s do
      assert {0, "No Administrators yet: randogeddon admins --create <person>\n", ""} = cli(["admins"], s.config)
      assert {0, out, ""} = cli(["logins", "--create", "Bob"], s.config)
      assert out =~ "Username  Password\n"
      bob = Users.find_active_by_name("Bob")
      assert PasswordHasher.verify(printed(out, "Bob"), bob.password_hash)
      assert {1, "", "Bob has a login already.\n"} = cli(["logins", "--create", "bob"], s.config)

      login = logged_in(bob, LoginService.method(:password))
      assert {0, out, ""} = cli(["logins", "--reset", "bob"], s.config)
      assert out =~ "Bob's previous logins have ended."
      refute login.()
      assert PasswordHasher.verify(printed(out, "Bob"), Users.find_active_by_name("Bob").password_hash)

      login = logged_in(bob, LoginService.method(:password))
      key = logged_in(bob, LoginService.method(:bridge))

      assert {0, "Bob is an Administrator now; their logins have ended.\n", ""} =
               cli(["admins", "--grant", "Bob"], s.config)

      # The bridge's key stays: it never acts as an Administrator
      assert {login.(), key.()} == {false, true}
      assert {0, "Administrators: Bob\n", ""} = cli(["admins"], s.config)
      # Taken back wherever Administrators come from
      assert {0, "Bob is no Administrator any more.\n", ""} = cli(["admins", "--revoke", "Bob"], config())
      refute Users.find_active_by_name("Bob").administrator
    end

    test "the first Administrator, their login link and their second factor turned off", s do
      assert {0, out, ""} = cli(["admins", "--create", "Ada"], s.config)
      assert out =~ "Ada is an Administrator."
      assert {1, "", err} = cli(["admins", "--create", "Ada"], s.config)
      assert err =~ "An Administrator: randogeddon admins --grant Ada"

      assert {0, out, ""} = cli(["admins", "--login", "Ada"], s.config)
      [_whole, token] = Regex.run(~r{/#/login/(\S+)}, out)
      assert SingleSignOn.use_link(token).name == "Ada"

      ada = Users.find_active_by_name("Ada")
      :ok = TwoFactor.set_up(ada.id, "secret")
      :ok = TwoFactor.enable(ada.id, ["code"], DateTime.utc_now())
      login = logged_in(ada, LoginService.method(:password))
      assert {0, out, ""} = cli(["admins", "--reset-2fa", "Ada"], s.config)
      assert out =~ "they set it up again at their next login"
      assert TwoFactor.of(ada.id) == nil
      refute login.()
    end

    test "with single sign-on: a login link for who is an Administrator, nobody made one here", s do
      assert {0, _out, ""} = cli(["admins", "--create", "Ada"], s.config)
      assert {0, _out, ""} = cli(["logins", "--create", "Bob"], s.config)

      sso =
        config(%{
          "OIDC_ISSUER" => "https://auth.example.org/application/o/randogeddon/",
          "OIDC_CLIENT_ID" => "id",
          "OIDC_CLIENT_SECRET" => "secret"
        })

      assert {0, out, ""} = cli(["admins", "--login", "Ada"], sso)
      [_whole, token] = Regex.run(~r{/#/login/(\S+)}, out)
      assert SingleSignOn.use_link(token).name == "Ada"
      assert {1, "", "Bob is no Administrator" <> _rest} = cli(["admins", "--login", "Bob"], sso)
      assert {1, "", "Administrators come from Authentik alone" <> _rest} = cli(["admins", "--grant", "Bob"], sso)
    end

    test "who isn't there, and a name nobody can have", s do
      assert {1, "", "No login for 'Eve'. People are invited in the web app.\n"} =
               cli(["logins", "--reset", "Eve"], s.config)

      assert {1, "", err} = cli(["admins", "--grant", "Eve"], s.config)
      assert err =~ "A new Administrator: randogeddon admins --create Eve"
      assert {1, "", "No login for 'Eve'.\n"} = cli(["admins", "--login", "Eve"], s.config)
      assert {2, "", "Name: " <> _why} = cli(["logins", "--create", "x"], s.config)
      assert Users.active() == []
    end

    test "the sessions, and the slot passwords of a session's seed", s do
      assert {0, "No sessions yet" <> _rest, ""} = cli(["sessions"], s.config)
      assert SessionSetup.create("calm-otter", "4711", "0.6.8", "{}", %{})
      assert {0, out, ""} = cli(["sessions"], s.config)
      assert out == "Session     Seed                    Finished\ncalm-otter  4711                    no\n"

      assert {1, "", "No seed for calm-otter yet" <> _rest} = cli(["slots", "calm-otter"], s.config)
      folder = Path.join([s.tmp_dir, "sessions", "calm-otter"])
      :ok = File.mkdir_p(folder)

      room =
        ~s({"seed_name":"4711","slots":[{"slot":1,"name":"Bob-HK","game":"Hollow Knight","type":1},) <>
          ~s({"slot":2,"name":"Ada-SM64","game":"Super Mario 64","type":1}]})

      :ok = File.write(Path.join(folder, "room.json"), room)
      assert {0, out, ""} = cli(["slots", "--json", "calm-otter"], s.config)
      passwords = SlotPasswords.passwords("4711")
      assert Enum.sort(Map.keys(passwords)) == ["Ada-SM64", "Bob-HK"]
      assert JSON.decode!(out) == %{"session" => "calm-otter", "seed" => "4711", "slots" => passwords}

      assert {0, out, ""} = cli(["slots", "calm-otter"], s.config)

      assert out ==
               "Session calm-otter, seed 4711\nSlot      Password\n" <>
                 "Ada-SM64  #{passwords["Ada-SM64"]}\nBob-HK    #{passwords["Bob-HK"]}\n"
    end
  end
end
