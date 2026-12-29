defmodule Randogeddon.Tracker.GatewayRoleDatabaseTest do
  # The gateway's database role in a real PostgreSQL (without TEST_DATABASE_URL left out): made as the start makes it,
  # what it may and may not do logged in as it, a second start beside a dump, what is missing made again, the roles it
  # refuses, and one retired
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.Repo
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.TestDatabase
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.GatewayRole
  alias Randogeddon.Tracker.Starter

  @moduletag :database

  setup do
    name = TestDatabase.create_empty("gateway_role")
    role = String.replace_prefix(name, "rg_", "rg_r_")
    on_exit(fn -> gone(name, [role, "#{role}_super", "#{role}_owner"]) end)
    :ok = TestDatabase.apply_migrations(name)
    {:ok, connect} = DatabaseConfig.connect(TestDatabase.owner_config(name))
    Repo.put_connect_options(Database.repo_options(connect, 2))
    start_supervised!(Repo)
    assert SessionSetup.create("calm-otter", "seed-calm-otter", "0.6.8", "{}", %{})
    %{name: name, role: role}
  end

  # The roles are the whole server's: gone with the test, once the database that names them is
  defp gone(name, roles) do
    :ok = TestDatabase.drop_database(name)
    :ok = TestDatabase.run_script("postgres", Enum.map_join(roles, "\n", &"DROP ROLE IF EXISTS #{&1};"))
  end

  # `sql` as `role` with its password: its rows, or PostgreSQL's code of why not
  defp as(s, password, sql) do
    options = Keyword.merge(TestDatabase.superuser_options(s.name), username: s.role, password: password)
    {:ok, conn} = Postgrex.start_link(options ++ [backoff_type: :stop, max_restarts: 0, pool_size: 1])

    answer = Postgrex.query(conn, sql, [])
    :ok = GenServer.stop(conn)

    case answer do
      {:ok, %{rows: rows}} -> rows
      {:error, %Postgrex.Error{postgres: %{code: code}}} -> code
    end
  end

  defp event(kind),
    do: "INSERT INTO session_events (session, at_ms, kind, packet) VALUES ('calm-otter', 1, '#{kind}', '')"

  defp rights(role), do: Database.transaction(fn -> GatewayRole.current(role) end)

  test "logged in as it, the gateway does what it needs and nothing else", s do
    assert GatewayRole.ensure(s.role, "it's a pässword") == :ok
    assert as(s, "it's a pässword", "SELECT public_id FROM sessions") == [["calm-otter"]]
    assert as(s, "it's a pässword", "UPDATE sessions SET run_time_ms = 5 WHERE public_id = 'calm-otter'") == nil
    assert as(s, "it's a pässword", event("start")) == nil
    file = "INSERT INTO session_files (session, name, size, hash) VALUES ('calm-otter', 'room.json', 0, '')"
    assert as(s, "it's a pässword", file) == nil

    for sql <- [
          "SELECT name FROM users",
          "SELECT 1 FROM login_sessions",
          "SELECT packet FROM session_events",
          "UPDATE sessions SET public_id = 'mine'",
          "DELETE FROM sessions",
          event("cheat")
        ] do
      assert {sql, as(s, "it's a pässword", sql)} == {sql, :insufficient_privilege}
    end
  end

  test "a second start changes nothing, also while a dump reads the events, and makes again what is missing", s do
    :ok = GatewayRole.ensure(s.role, "pw")
    done = GatewayRole.done(s.role)
    assert %{rights(s.role) | caller_superuser: false} == done

    {:ok, dump} = Postgrex.start_link(TestDatabase.superuser_options(s.name))

    Postgrex.transaction(dump, fn conn ->
      Postgrex.query!(conn, "LOCK TABLE session_events IN ACCESS SHARE MODE", [])
      # The policy and the rights are as they should be: nothing waits for the dump's lock
      {time, answer} = :timer.tc(fn -> GatewayRole.ensure(s.role, "pw") end)
      assert answer == :ok and time < 4_000_000
    end)

    # A restore without the rights and the policy (pg_dump --no-privileges)
    :ok =
      TestDatabase.run_script(s.name, """
      REVOKE ALL ON ALL TABLES IN SCHEMA public FROM #{s.role};
      GRANT SELECT ON users TO #{s.role};
      DROP POLICY gateway_event_kinds ON session_events;
      """)

    assert as(s, "pw", "SELECT 1 FROM sessions") == :insufficient_privilege
    assert GatewayRole.ensure(s.role, "pw") == :ok
    assert %{rights(s.role) | caller_superuser: false} == done
    assert as(s, "pw", event("stop")) == nil
  end

  test "it is never the tracker's own login, a superuser or the tables' owner", s do
    own = TestDatabase.superuser_options(s.name)[:username]
    assert {:error, reason} = GatewayRole.ensure(own, "x")
    assert reason =~ "the tracker's own login"

    :ok =
      TestDatabase.run_script(s.name, """
      CREATE ROLE #{s.role}_super SUPERUSER;
      CREATE ROLE #{s.role}_owner;
      ALTER TABLE sessions OWNER TO #{s.role}_owner;
      """)

    assert {:error, reason} = GatewayRole.ensure("#{s.role}_super", "x")
    assert reason =~ "it is a superuser"
    assert {:error, reason} = GatewayRole.ensure("#{s.role}_owner", "x")
    assert reason =~ "it owns the tables"
    assert {:error, _reason} = GatewayRole.retire("#{s.role}_owner")
  end

  test "the start makes it by the settings, and takes it back without a password", s do
    config = fn password ->
      {:ok, config} = Config.from_env(%{"GATEWAY_DB_USER" => s.role, "GATEWAY_DB_PASSWORD" => password})
      config
    end

    assert Starter.gateway_role(config.("pw")) == :ok
    assert as(s, "pw", "SELECT 1 FROM sessions") == [[1]]
    log = capture_log(fn -> assert Starter.gateway_role(config.("")) == :ok end)
    assert log =~ "the gateway's database role #{s.role} can't log in any more"
    now = rights(s.role)
    assert {now.exists, now.tables, now.columns, now.policy} == {true, MapSet.new(), MapSet.new(), nil}

    assert Database.transaction(fn ->
             Database.rows("SELECT rolcanlogin FROM pg_roles WHERE rolname = $1", [s.role])
           end) ==
             [[false]]

    # No such role: nothing to take
    assert GatewayRole.retire("#{s.role}_none") == {:ok, false}
  end
end
