defmodule Randogeddon.Core.StoresTest do
  # The stores against a real PostgreSQL, connected as the gateway's role (Randogeddon.Core.TestDatabase; without
  # TEST_DATABASE_URL left out). Each behaviour the gateway relies on, and what the role may not do, so a grant too many
  # shows as well
  use ExUnit.Case, async: false

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.DatabaseError
  alias Randogeddon.Core.Repo
  alias Randogeddon.Core.Stores.AppSettings
  alias Randogeddon.Core.Stores.SessionEvents
  alias Randogeddon.Core.Stores.SessionFinish
  alias Randogeddon.Core.Stores.SessionFinish.FinishState
  alias Randogeddon.Core.Stores.Sessions
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.SessionSetup.IdleRules
  alias Randogeddon.Core.Stores.SessionTime
  alias Randogeddon.Core.Stores.SlotPasswords
  alias Randogeddon.Core.TestDatabase

  @moduletag :database

  # The tables' times: UTC without a zone
  @t0 ~N[2026-12-19 10:00:00.000000]

  setup_all do
    if TestDatabase.url() == "" do
      :ok
    else
      database = TestDatabase.create()
      on_exit(fn -> TestDatabase.drop(database) end)
      {:ok, connect} = DatabaseConfig.connect(TestDatabase.gateway_config(database))
      Repo.put_connect_options(Database.repo_options(connect, 2))
      start_supervised!(Repo)
      {:ok, owner} = Postgrex.start_link(TestDatabase.superuser_options(database.name))
      %{owner: owner}
    end
  end

  # A session as the tracker makes one (its row in `sessions`); its internal id
  defp add_session(owner, public_id, seed, options \\ []) do
    id = Ecto.UUID.bingenerate()

    Postgrex.query!(
      owner,
      "INSERT INTO sessions (id, public_id, seed_name, created_at, ap_version, options, keep_running) " <>
        "VALUES ($1, $2, $3, $4, $5, $6, $7)",
      [
        id,
        public_id,
        seed,
        Keyword.get(options, :created_at, @t0),
        options[:ap_version],
        options[:options],
        Keyword.get(options, :keep_running, false)
      ]
    )

    id
  end

  defp run_time(owner, seed) do
    %{rows: [[run_time_ms, counted_until]]} =
      Postgrex.query!(owner, "SELECT run_time_ms, counted_until FROM sessions WHERE seed_name = $1", [seed])

    {run_time_ms, counted_until}
  end

  defp events(owner, session) do
    %{rows: rows} =
      Postgrex.query!(owner, "SELECT at_ms, kind, packet FROM session_events WHERE session = $1 ORDER BY id", [session])

    Enum.map(rows, &List.to_tuple/1)
  end

  test "the slot passwords and the locked slots of a seed", %{owner: owner} do
    session = add_session(owner, "pass-otter", "seed-pass-otter")
    other = add_session(owner, "pass-heron", "seed-pass-heron")

    for {id, slot, password, locked} <- [
          {session, "Alice-HK", "pw-a", false},
          {session, "Bob-SM", "pw-b", true},
          {other, "Carol-OoT", "pw-c", true}
        ] do
      Postgrex.query!(
        owner,
        "INSERT INTO slot_passwords (session_id, slot_name, password, locked) VALUES ($1, $2, $3, $4)",
        [id, slot, password, locked]
      )
    end

    assert SlotPasswords.passwords("seed-pass-otter") == %{"Alice-HK" => "pw-a", "Bob-SM" => "pw-b"}
    assert SlotPasswords.locked("seed-pass-otter") == MapSet.new(["Bob-SM"])
    # An unknown seed: nothing, no failure
    assert SlotPasswords.passwords("seed-nope") == %{}
    assert SlotPasswords.locked("seed-nope") == MapSet.new()
    # The tracker writes the locks anew: read as they are now
    Postgrex.query!(owner, "UPDATE slot_passwords SET locked = false WHERE session_id = $1", [session])
    assert SlotPasswords.locked("seed-pass-otter") == MapSet.new()
  end

  test "the launch of a seed", %{owner: owner} do
    add_session(owner, "launch-otter", "seed-launch-otter", ap_version: "0.6.8", options: ~s({"hintCost":10}))
    # A seed of the host's CLI: no release, no options
    add_session(owner, "launch-heron", "seed-launch-heron")
    assert SessionSetup.launch_of("seed-launch-otter") == {"0.6.8", ~s({"hintCost":10})}
    assert SessionSetup.launch_of("seed-launch-heron") == {nil, nil}
    assert SessionSetup.launch_of("seed-nope") == nil
  end

  test "the idle rules: kept running, the hosted and the direct slots", %{owner: owner} do
    session = add_session(owner, "idle-otter", "seed-idle-otter")
    add_session(owner, "idle-heron", "seed-idle-heron", keep_running: true)

    for {slot, direct} <- [{"Hosted-Game", false}, {"Erin-Dig", true}] do
      Postgrex.query!(
        owner,
        "INSERT INTO session_hosted_slots (session_id, slot_name, direct) VALUES ($1, $2, $3)",
        [session, slot, direct]
      )
    end

    assert SessionSetup.idle_rules("seed-idle-otter") == %IdleRules{
             keep_running: false,
             hosted: MapSet.new(["Hosted-Game", "Erin-Dig"]),
             direct: MapSet.new(["Erin-Dig"])
           }

    assert SessionSetup.idle_rules("seed-idle-heron") == %IdleRules{keep_running: true, hosted: MapSet.new()}
    assert SessionSetup.idle_rules("seed-nope") == nil
  end

  test "the finish state of a seed", %{owner: owner} do
    add_session(owner, "finish-otter", "seed-finish-otter")
    add_session(owner, "finish-heron", "seed-finish-heron")
    finished = NaiveDateTime.add(@t0, 2, :hour)

    Postgrex.query!(
      owner,
      "UPDATE sessions SET finished_at = $2, finished_by = 'Ada', keep = true WHERE seed_name = $1",
      ["seed-finish-otter", finished]
    )

    assert SessionFinish.of("seed-finish-otter") ==
             %FinishState{finished_at: finished, finished_by: "Ada", due_at: nil, keep: true}

    assert SessionFinish.of("seed-finish-heron") ==
             %FinishState{finished_at: nil, finished_by: nil, due_at: nil, keep: false}

    assert SessionFinish.of("seed-nope") == nil
  end

  test "the session IDs, and every session newest first", %{owner: owner} do
    old = NaiveDateTime.add(@t0, -400, :day)
    add_session(owner, "list-old", "seed-list-old", created_at: old, ap_version: "0.6.2")
    add_session(owner, "list-new", "seed-list-new", created_at: NaiveDateTime.add(@t0, 400, :day))
    assert Sessions.id_of("seed-list-old") == "list-old"
    assert Sessions.id_of("seed-nope") == nil
    everything = Sessions.all()
    # Other tests' sessions lie between these two
    assert hd(everything).id == "list-new"
    last = List.last(everything)

    assert {last.id, last.seed_name, last.ap_version, last.created_at, last.finished_at} ==
             {"list-old", "seed-list-old", "0.6.2", old, nil}
  end

  test "the session time counts while its game server runs", %{owner: owner} do
    add_session(owner, "time-otter", "seed-time-otter")
    # Not started: a tick counts nothing
    SessionTime.tick("seed-time-otter", @t0)
    assert run_time(owner, "seed-time-otter") == {0, nil}
    SessionTime.started("seed-time-otter", @t0)
    assert run_time(owner, "seed-time-otter") == {0, @t0}
    # Cut to whole milliseconds, each time on its own
    tick = NaiveDateTime.add(@t0, 30_000_999, :microsecond)
    SessionTime.tick("seed-time-otter", tick)
    assert run_time(owner, "seed-time-otter") == {30_000, tick}
    SessionTime.stopped("seed-time-otter", NaiveDateTime.add(@t0, 45_001_500, :microsecond))
    assert run_time(owner, "seed-time-otter") == {45_001, nil}
    # Stopped: neither a tick nor a second stop counts
    SessionTime.tick("seed-time-otter", NaiveDateTime.add(@t0, 5, :minute))
    SessionTime.stopped("seed-time-otter", NaiveDateTime.add(@t0, 5, :minute))
    assert run_time(owner, "seed-time-otter") == {45_001, nil}
    # A clock that went back counts nothing, never less
    SessionTime.started("seed-time-otter", NaiveDateTime.add(@t0, 10, :minute))
    SessionTime.tick("seed-time-otter", NaiveDateTime.add(@t0, 9, :minute))
    assert run_time(owner, "seed-time-otter") == {45_001, NaiveDateTime.add(@t0, 9, :minute)}
    # An aware time is taken in UTC
    SessionTime.started("seed-time-otter", DateTime.from_naive!(@t0, "Etc/UTC"))
    assert run_time(owner, "seed-time-otter") == {45_001, @t0}
    # A seed that is no session: nothing, no failure
    assert SessionTime.started("seed-nope", @t0) == :ok
    assert SessionTime.tick("seed-nope", @t0) == :ok
  end

  test "the open counts are dropped after a killed gateway", %{owner: owner} do
    add_session(owner, "drop-otter", "seed-drop-otter")
    SessionTime.started("seed-drop-otter", @t0)
    SessionTime.tick("seed-drop-otter", NaiveDateTime.add(@t0, 30, :second))
    SessionTime.drop_open_counts()
    # What was counted stays, the open stretch is gone
    assert run_time(owner, "seed-drop-otter") == {30_000, nil}
  end

  test "the gateway adds its kinds of events, in order", %{owner: owner} do
    add_session(owner, "loud-otter", "seed-loud-otter")
    SessionEvents.append("loud-otter", 1000, :start)
    SessionEvents.append("loud-otter", 2000, :packet, ~s({"cmd":"PrintJSON","type":"Join"}))
    SessionEvents.append("loud-otter", 3000, "stop")

    assert events(owner, "loud-otter") == [
             {1000, "start", ""},
             {2000, "packet", ~s({"cmd":"PrintJSON","type":"Join"})},
             {3000, "stop", ""}
           ]
  end

  test "the gateway adds no other kinds, and none for a missing session", %{owner: owner} do
    add_session(owner, "quiet-otter", "seed-quiet-otter")
    # The tracker's kind, and one nobody writes: refused by the policy
    assert_raise DatabaseError, fn -> SessionEvents.append("quiet-otter", 1000, "cheat", ~s({"admin":"Mallory"})) end
    assert_raise DatabaseError, fn -> SessionEvents.append("quiet-otter", 1000, "seen") end
    # A session that isn't there (V29's foreign key)
    assert_raise DatabaseError, fn -> SessionEvents.append("no-such-session", 1000, :start) end
    assert events(owner, "quiet-otter") == []
  end

  test "the gateway neither reads the events nor changes what isn't its own", %{owner: owner} do
    add_session(owner, "kept-otter", "seed-kept-otter")

    for statement <- [
          "SELECT * FROM session_events",
          "UPDATE sessions SET keep_running = true WHERE seed_name = 'seed-kept-otter'",
          "INSERT INTO slot_passwords (session_id, slot_name, password) " <>
            "SELECT id, 'X', 'x' FROM sessions WHERE seed_name = 'seed-kept-otter'",
          "SELECT * FROM users"
        ] do
      error = assert_raise DatabaseError, fn -> Database.transaction(fn -> Database.rows(statement) end) end
      # Insufficient privilege, PostgreSQL's words without its details
      assert error.sqlstate == "42501", statement
    end
  end

  test "the Administrators' settings, with their defaults", %{owner: owner} do
    keys = [AppSettings.game_servers_key(), AppSettings.idle_minutes_key()]
    Postgrex.query!(owner, "DELETE FROM app_settings WHERE key = ANY($1)", [keys])
    assert AppSettings.game_servers() == AppSettings.default_game_servers()
    assert AppSettings.idle_minutes() == AppSettings.default_idle_minutes()
    set = fn key, value -> Postgrex.query!(owner, "UPDATE app_settings SET value = $2 WHERE key = $1", [key, value]) end

    Postgrex.query!(owner, "INSERT INTO app_settings (key, value) VALUES ($1, '0'), ($2, '45')", keys)
    assert AppSettings.game_servers() == 0
    assert AppSettings.idle_minutes() == 45
    assert AppSettings.get(AppSettings.idle_minutes_key()) == "45"
    assert AppSettings.get("nope") == nil

    # Out of range, or no number: the default
    for {game_servers, idle_minutes} <- [{"101", "1441"}, {"-1", "-1"}, {" 5", "4x"}, {"", "99999999999"}] do
      set.(AppSettings.game_servers_key(), game_servers)
      set.(AppSettings.idle_minutes_key(), idle_minutes)
      assert AppSettings.game_servers() == AppSettings.default_game_servers()
      assert AppSettings.idle_minutes() == AppSettings.default_idle_minutes()
    end

    set.(AppSettings.game_servers_key(), "100")
    set.(AppSettings.idle_minutes_key(), "1440")
    assert AppSettings.game_servers() == 100
    assert AppSettings.idle_minutes() == 1440

    assert AppSettings.minecraft_idle_minutes() == 5
    minecraft = AppSettings.minecraft_idle_minutes_key()
    Postgrex.query!(owner, "INSERT INTO app_settings (key, value) VALUES ($1, '0')", [minecraft])
    assert AppSettings.minecraft_idle_minutes() == 0
    Postgrex.query!(owner, "DELETE FROM app_settings WHERE key = ANY($1)", [[minecraft | keys]])
  end

  test "the role is no superuser, and has its connection limit" do
    refute Database.superuser?()

    limit = fn -> Database.rows("SELECT rolconnlimit FROM pg_roles WHERE rolname = current_user") end
    assert Database.transaction(limit) == [[6]]
  end

  @tag capture_log: true
  test "a login that never works ends the wait" do
    url = URI.parse(TestDatabase.url())
    # The URL's own login is left out: DB_USER and DB_PASSWORD count
    config = %DatabaseConfig{url: URI.to_string(url), user: "never_there", password: "x"}
    {:ok, connect} = DatabaseConfig.connect(config)
    options = Keyword.merge(Database.repo_options(connect, 1), queue_target: 200, queue_interval: 1000)
    {:ok, pool} = Repo.start_link(name: nil, connect: options)
    Repo.put_dynamic_repo(pool)

    try do
      assert {:error, message} = Database.await_ready(2000)
      assert message =~ "The database isn't ready after 2 s (could not log in)"
    after
      Repo.put_dynamic_repo(Repo)
      Supervisor.stop(pool)
    end
  end
end
