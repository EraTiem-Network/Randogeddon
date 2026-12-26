defmodule Randogeddon.Tracker.Test.SessionHarness do
  @moduledoc """
  What the session admin's tests run on: a database of their own (`start_database/1`, in `setup_all`; nothing without
  TEST_DATABASE_URL, whose tests are left out then), and in each test the live sessions with a fake gateway
  (`Randogeddon.Tracker.Test.FakeGateway`), what their routes ask for everyone (the files, the packs' logic, the full
  lookups), the lifecycle, the creations and the spoiler logs under their own names, no rounds of their own running
  (`start_sessions/1`). The tests aren't async: the names are the application's.
  """

  import ExUnit.Callbacks, only: [on_exit: 1, start_supervised!: 1]

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.Repo
  alias Randogeddon.Core.Stores.SessionRoles
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.SlotPasswords
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Core.TestDatabase
  alias Randogeddon.Tracker.Accounts.PasswordHasher
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Live.Trackers
  alias Randogeddon.Tracker.Sessions.Archives
  alias Randogeddon.Tracker.Sessions.Creations
  alias Randogeddon.Tracker.Sessions.FullBlocked
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.LiveRounds
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.PackLogics
  alias Randogeddon.Tracker.Sessions.SessionAdmin
  alias Randogeddon.Tracker.Sessions.SessionLifecycle
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Sessions.SharedFiles
  alias Randogeddon.Tracker.Spoiler.Logs
  alias Randogeddon.Tracker.Spoiler.Searches
  alias Randogeddon.Tracker.Test.FakeGateway
  alias Randogeddon.Tracker.Web.Streams

  @password "a long and quiet harbour at dawn"

  # The slots of `session/3`'s seed
  @room ~s({"seed_name":"1234","slots":[{"slot":1,"name":"Piet-HK","game":"Hollow Knight","type":1},) <>
          ~s({"slot":2,"name":"Couch","game":"Celeste","type":1}]})

  @typedoc "What a test works with; `n`: a number of its own, for the names in the shared database."
  @type parts :: %{
          n: pos_integer(),
          config: Config.t(),
          gateway: pid(),
          client: GameServerClient.t(),
          admin: SessionAdmin.t()
        }

  @doc "The accounts' password (`account/1`)."
  @spec password() :: String.t()
  def password, do: @password

  @doc "An empty database with the schema for the test module, dropped after it, and the Repo on it."
  @spec start_database(String.t()) :: :ok
  def start_database(prefix) do
    if TestDatabase.url() == "" do
      :ok
    else
      name = TestDatabase.create_empty(prefix)
      on_exit(fn -> TestDatabase.drop_database(name) end)
      :ok = TestDatabase.apply_migrations(name)
      {:ok, connect} = DatabaseConfig.connect(TestDatabase.owner_config(name))
      Repo.put_connect_options(Database.repo_options(connect, 4))
      _pid = start_supervised!(Repo)
      :ok
    end
  end

  @doc "The sessions' processes for one test, its files under `root`."
  @spec start_sessions(Path.t()) :: parts()
  def start_sessions(root) do
    {:ok, config} =
      Config.from_env(%{
        "PORT" => "0",
        "COOKIE_SECURE" => "false",
        "PUBLIC_URL" => "https://tracker.example",
        "STATE_DIR" => Path.join(root, "state"),
        "DATA_DIR" => Path.join(root, "data")
      })

    gateway = start_supervised!({FakeGateway, test: self()})
    client = FakeGateway.client(gateway)
    of_sessions = [config: config, game_server: client]

    Enum.each(
      [
        Trackers,
        {Phoenix.PubSub, name: Streams.pubsub()},
        Streams,
        {Archives, state_dir: config.state_dir},
        SharedFiles,
        {PackLogics, game_server: client, on_report: &LiveRounds.keep_items(LiveSessions, &1, &2, &3)},
        {FullBlocked, look_ms: 10},
        {LiveSessions, of_sessions ++ [refresh_ms: 0, logic_ms: 0, pack_ms: 0, keep_ms: 0]},
        {SessionLifecycle, of_sessions ++ [every_ms: 0]},
        {Creations, of_sessions ++ [tell_again_ms: 10]},
        Logs,
        {Searches, spacing_ms: 0}
      ],
      &start_supervised!/1
    )

    :ok = LiveSessions.refresh()
    admin = %SessionAdmin{config: config, client: client}
    %{n: System.unique_integer([:positive]), config: config, gateway: gateway, client: client, admin: admin}
  end

  @doc "A signed-up user with `password/0`."
  @spec account(String.t()) :: User.t()
  def account(name), do: Users.create(name, PasswordHasher.hash(@password))

  @doc """
  The session `id` of `manager`, its seed `seed-<id>`: `player` plays both slots (Piet-HK, Couch), the manager Couch
  too; its game server sleeps. Each slot's password is `<slot>-password`.
  """
  @spec session(parts(), String.t(), User.t(), User.t()) :: String.t()
  def session(parts, id, manager, player) do
    seed = "seed-#{id}"
    folder = Path.join([parts.config.data_dir, "sessions", id])
    :ok = File.mkdir_p!(folder)
    :ok = File.write!(Path.join(folder, "room.json"), @room)
    worlds = %{"Piet-HK" => [player.id], "Couch" => [player.id, manager.id]}
    true = SessionSetup.create(id, seed, "0.6.8", "{}", worlds, created_by: manager.id)
    true = SessionRoles.add(id, manager.id, "manager", manager.name, manager.name)
    _made = SlotPasswords.ensure(seed, ["Couch"], fn -> "Couch-password" end)
    _made = SlotPasswords.ensure(seed, ["Couch", "Piet-HK"], fn -> "Piet-HK-password" end)
    :ok = FakeGateway.add(parts.gateway, id)
    :ok = LiveSessions.refresh()
    id
  end

  @doc "What a refused step says (its status and problem); `:none`: it wasn't refused."
  @spec refused((-> any())) :: {pos_integer(), atom()} | :none
  def refused(step) do
    _ = step.()
    :none
  rescue
    problem in SessionProblemError -> {problem.status, problem.refusal.problem}
  end
end
