defmodule Randogeddon.Core.Database do
  @moduledoc """
  The database as the programs use it (Database.kt's `RandogeddonDatabase`): the Repo's options with the programs'
  time limits, one transaction per query, a failed one tried again, errors without PostgreSQL's details, and the
  start's wait for a database the tracker is still making.
  """

  require Logger

  alias DBConnection.ConnectionError
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.DatabaseError
  alias Randogeddon.Core.DatabaseWait
  alias Randogeddon.Core.Repo

  # How long one statement may take, how long it waits for a lock, and how long a transaction may stay open without a
  # statement (Database.kt: STATEMENT_TIMEOUT, LOCK_TIMEOUT and the connection's init statement)
  @statement_timeout "20s"
  @lock_timeout "5s"
  @idle_in_transaction_timeout "60s"
  # Longer than the statement's limit: the server ends a statement first, this only a silent connection (Database.kt's
  # socketTimeout)
  @query_timeout 60_000
  # How often a transaction runs in all when it fails (Exposed's default, which Database.kt keeps)
  @attempts 3

  # What the start waits to read, column by column, as Database.kt's `awaitTables` does for the tables' columns
  # (Tables.kt): a schema older than the code keeps it waiting like a missing table
  @tables [
    "SELECT id, public_id, seed_name, created_at, run_time_ms, counted_until, ap_version, options, finished_at, " <>
      "finished_by, finish_due_at, keep, retained_since, keep_running FROM sessions LIMIT 0",
    "SELECT session_id, slot_name, direct FROM session_hosted_slots LIMIT 0",
    "SELECT session_id, slot_name, password, locked FROM slot_passwords LIMIT 0",
    "SELECT key, value FROM app_settings LIMIT 0"
  ]

  @doc """
  The Repo's options for `connect` (DB_URL read) and a pool of `pool_size`: the session's time limits, its zone UTC
  (the tables keep their times without one, as UTC: Tables.kt), never a query in the log. A free connection is waited
  for about 10 s (Hikari's connectionTimeout there); a connection that can't be made is tried again within 5 s.
  """
  @spec repo_options(DatabaseConfig.Connect.t(), pos_integer()) :: keyword()
  def repo_options(connect, pool_size) do
    options = DatabaseConfig.postgrex_options(connect)

    parameters =
      [
        statement_timeout: @statement_timeout,
        lock_timeout: @lock_timeout,
        idle_in_transaction_session_timeout: @idle_in_transaction_timeout,
        TimeZone: "UTC"
      ] ++ Keyword.get(options, :parameters, [])

    Keyword.merge(options,
      parameters: parameters,
      pool_size: pool_size,
      timeout: @query_timeout,
      queue_target: 5_000,
      queue_interval: 10_000,
      backoff_type: :rand_exp,
      backoff_min: 1000,
      backoff_max: 5000,
      log: false
    )
  end

  @doc """
  `fun` in one transaction. One that fails on PostgreSQL's error or a lost connection is run again, up to three times
  in all (as Exposed does for Database.kt): a connection lost in between is tried anew; a refused row is refused each
  time. What still fails is raised as a `Randogeddon.Core.DatabaseError`, without PostgreSQL's details.
  """
  @spec transaction((-> result)) :: result when result: var
  def transaction(fun) when is_function(fun, 0), do: attempt(fun, 1)

  @doc "A statement's rows, in the transaction `fun` runs in (`Repo.query!/2`)."
  @spec rows(String.t(), list()) :: [list()]
  def rows(statement, params \\ []) do
    case Repo.query!(statement, params) do
      %{rows: nil} -> []
      %{rows: rows} -> rows
    end
  end

  @doc """
  Whether this login is a superuser of the database: the gateway should have a role of its own, and says so at its
  start otherwise (Database.kt's `superuser`).
  """
  @spec superuser?() :: boolean()
  def superuser? do
    transaction(fn -> rows("SELECT rolsuper FROM pg_roles WHERE rolname = current_user") == [[true]] end)
  end

  @doc """
  Waits up to `wait_ms` for the login to work, and as long again for the tables to be readable (Database.kt: Hikari's
  initializationFailTimeout, then `awaitTables`): on a new database the tracker migrates and makes the gateway's role
  a moment after both started. Tried every second; then why it isn't ready.

  While it waits, the pool's failed connections for a database not ready yet aren't logged as errors
  (`Randogeddon.Core.DatabaseWait`, from here or from an earlier `DatabaseWait.quiet/0` before the pool started, to the
  end of the wait): the wait says once, at info level, what it waits for and why.
  """
  @spec await_ready(non_neg_integer()) :: :ok | {:error, String.t()}
  def await_ready(wait_ms) do
    :ok = DatabaseWait.quiet()

    with {:ok, announced} <- retried_until(wait_ms, "log in", &log_in/0, false),
         {:ok, _announced} <- retried_until(wait_ms, "read its tables", &read_tables/0, announced) do
      :ok
    end
  after
    DatabaseWait.loud()
  end

  @doc """
  As `await_ready/1`, for the login alone: for the tracker, which makes the tables itself (its migrations) once it
  is logged in. Up to `wait_ms`, tried every second, quiet as `await_ready/1` is; then why it isn't ready.
  """
  @spec await_login(non_neg_integer()) :: :ok | {:error, String.t()}
  def await_login(wait_ms) do
    :ok = DatabaseWait.quiet()

    case retried_until(wait_ms, "log in", &log_in/0, false) do
      {:ok, _announced} -> :ok
      error -> error
    end
  after
    DatabaseWait.loud()
  end

  defp log_in, do: Repo.query!("SELECT 1")

  defp read_tables, do: transaction(fn -> Enum.each(@tables, &Repo.query!/1) end)

  defp attempt(fun, attempt) do
    {:ok, value} = Repo.transact(fn -> {:ok, fun.()} end)
    value
  rescue
    error in [Postgrex.Error, ConnectionError] ->
      if attempt >= @attempts, do: reraise(DatabaseError.from(error), __STACKTRACE__), else: attempt(fun, attempt + 1)
  end

  # `check` tried every second for `wait_ms`; whether the wait has said what it waits for, after it
  defp retried_until(wait_ms, what, check, announced) do
    wait = %{deadline: System.monotonic_time(:millisecond) + wait_ms, wait_ms: wait_ms, what: what, check: check}
    retried(wait, announced)
  end

  defp retried(wait, announced) do
    case checked(wait.check) do
      :ok -> {:ok, announced}
      {:error, reason} -> not_yet(wait, announced, reason)
    end
  end

  defp not_yet(wait, announced, reason) do
    if System.monotonic_time(:millisecond) >= wait.deadline do
      {:error, "The database isn't ready after #{seconds(wait)} s (could not #{wait.what}): #{reason}"}
    else
      _ = if not announced, do: announce(wait, reason)
      Process.sleep(1000)
      retried(wait, true)
    end
  end

  # Once per wait, at its first failure (the Kotlin gateway's Hikari waits without a line above debug)
  defp announce(wait, reason) do
    Logger.info("Waiting up to #{seconds(wait)} s for the database (could not #{wait.what} yet): #{reason}")
  end

  defp seconds(wait), do: div(wait.wait_ms, 1000)

  defp checked(check) do
    _ = check.()
    :ok
  rescue
    error in [Postgrex.Error, ConnectionError, DatabaseError] -> {:error, reason(error)}
  end

  # The pool's own error ("connection not available") says only that it had no connection to give: why is what its
  # connections were refused for, which the wait keeps instead of DBConnection's error in the log
  defp reason(%ConnectionError{} = error), do: DatabaseWait.refusal() || DatabaseError.from(error).message
  defp reason(error), do: DatabaseError.from(error).message
end
