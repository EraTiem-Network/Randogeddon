defmodule Randogeddon.Core.DatabaseWaitTest do
  # The start's wait for the database without DBConnection's errors for what it waits for (DatabaseWait's filter):
  # the decision per reason, the filter only during the wait, and the wait's one line against a real PostgreSQL
  # (without TEST_DATABASE_URL left out). The filter is the logger's, for every process: not async
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  require Logger

  alias DBConnection.ConnectionError
  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.DatabaseWait
  alias Randogeddon.Core.Repo
  alias Randogeddon.Core.TestDatabase

  setup do
    on_exit(&DatabaseWait.loud/0)
  end

  defp refused(state, code, message) do
    %Postgrex.Error{postgres: %{severity: "FATAL", code: code, pg_code: state, message: message}}
  end

  # A report as DBConnection.Connection logs a failed connection
  defp report(error, level \\ :error) do
    %{level: level, msg: {:string, "Postgrex.Protocol failed to connect"}, meta: %{crash_reason: {error, []}}}
  end

  test "a database not ready yet is dropped, anything else kept" do
    not_ready = [
      refused("28P01", :invalid_password, "password authentication failed for user \"rg_test\""),
      refused("28000", :invalid_authorization_specification, "role \"rg_test\" does not exist"),
      refused("57P03", :cannot_connect_now, "the database system is starting up"),
      refused("3D000", :invalid_catalog_name, "database \"rg_test\" does not exist"),
      %ConnectionError{message: "tcp connect (localhost:5432): connection refused - :econnrefused"},
      %ConnectionError{message: "tcp connect (postgres:5432): non-existing domain - :nxdomain"}
    ]

    for error <- not_ready, do: assert(DatabaseWait.filter(report(error), nil) == :stop)

    kept = [
      refused("42501", :insufficient_privilege, "permission denied for table sessions"),
      refused("53300", :too_many_connections, "too many connections for role \"rg_test\""),
      %ConnectionError{message: "connection not available and request was dropped from queue after 200ms"},
      %RuntimeError{message: "something else"}
    ]

    for error <- kept, do: assert(DatabaseWait.filter(report(error), nil) == :ignore)

    password = refused("28P01", :invalid_password, "password authentication failed for user \"rg_test\"")
    assert DatabaseWait.filter(report(password, :warning), nil) == :ignore
    assert DatabaseWait.filter(%{level: :error, msg: {:string, "no reason"}, meta: %{}}, nil) == :ignore
  end

  test "dropped during the wait only, and its reason kept until then" do
    password = refused("28P01", :invalid_password, "password authentication failed for user \"rg_test\"")
    # DBConnection's own metadata key, as it logs a failed connection (not one of ours in the Logger config)
    # credo:disable-for-next-line Credo.Check.Warning.MissedMetadataKeyInLoggerConfig
    failed = fn -> capture_log(fn -> Logger.error("db_conn failed to connect", crash_reason: {password, []}) end) end

    other = fn ->
      # credo:disable-for-next-line Credo.Check.Warning.MissedMetadataKeyInLoggerConfig
      capture_log(fn -> Logger.error("something else failed", crash_reason: {%RuntimeError{message: "x"}, []}) end)
    end

    assert DatabaseWait.refusal() == nil
    :ok = DatabaseWait.quiet()
    # Twice is the same as once (the gateway's start and await_ready both say it)
    :ok = DatabaseWait.quiet()
    refute failed.() =~ "failed to connect"
    assert DatabaseWait.refusal() == "password authentication failed for user \"rg_test\""
    assert other.() =~ "something else failed"

    :ok = DatabaseWait.loud()
    assert failed.() =~ "failed to connect"
    assert DatabaseWait.refusal() == nil
  end

  @tag :database
  test "a login that never works: no errors while it waits, its one line, and the reason at the end" do
    url = URI.parse(TestDatabase.url())
    # The URL's own login is left out: DB_USER and DB_PASSWORD count
    config = %DatabaseConfig{url: URI.to_string(url), user: "never_there", password: "x"}
    {:ok, connect} = DatabaseConfig.connect(config)
    options = Keyword.merge(Database.repo_options(connect, 1), queue_target: 200, queue_interval: 200)
    level = Logger.level()
    Logger.configure(level: :info)
    # As the gateway's start does: before the pool's first connection
    :ok = DatabaseWait.quiet()
    {:ok, pool} = Repo.start_link(name: nil, connect: options)
    Repo.put_dynamic_repo(pool)

    try do
      {result, log} = with_log(fn -> Database.await_ready(2000) end)
      assert {:error, message} = result
      assert message =~ "The database isn't ready after 2 s (could not log in): "
      # The login's refusal (28P01, or 28000 where no password is asked), not the pool's "connection not available"
      refute message =~ "connection not available"
      refute log =~ "failed to connect"
      assert [_once] = Regex.scan(~r/Waiting up to 2 s for the database \(could not log in yet\): /, log)
    after
      Logger.configure(level: level)
      Repo.put_dynamic_repo(Repo)
      Supervisor.stop(pool)
    end
  end
end
