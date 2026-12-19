defmodule Randogeddon.Core.Database do
  @moduledoc """
  The database as the programs use it (Database.kt's `RandogeddonDatabase`): the Repo's options with the programs'
  time limits, one transaction per query, a failed one tried again, errors without PostgreSQL's details, and the
  start's wait for a database the tracker is still making.
  """

  alias DBConnection.ConnectionError
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.DatabaseError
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
  """
  @spec await_ready(non_neg_integer()) :: :ok | {:error, String.t()}
  def await_ready(wait_ms) do
    with :ok <- retried_until(wait_ms, "log in", fn -> Repo.query!("SELECT 1") end) do
      retried_until(wait_ms, "read its tables", &read_tables/0)
    end
  end

  defp read_tables, do: transaction(fn -> Enum.each(@tables, &Repo.query!/1) end)

  defp attempt(fun, attempt) do
    {:ok, value} = Repo.transact(fn -> {:ok, fun.()} end)
    value
  rescue
    error in [Postgrex.Error, ConnectionError] ->
      if attempt >= @attempts, do: reraise(DatabaseError.from(error), __STACKTRACE__), else: attempt(fun, attempt + 1)
  end

  defp retried_until(wait_ms, what, check) do
    retried_until(System.monotonic_time(:millisecond) + wait_ms, wait_ms, what, check)
  end

  defp retried_until(deadline, wait_ms, what, check) do
    case checked(check) do
      :ok ->
        :ok

      {:error, reason} ->
        if System.monotonic_time(:millisecond) >= deadline do
          {:error, "The database isn't ready after #{div(wait_ms, 1000)} s (could not #{what}): #{reason}"}
        else
          Process.sleep(1000)
          retried_until(deadline, wait_ms, what, check)
        end
    end
  end

  defp checked(check) do
    _ = check.()
    :ok
  rescue
    error in [Postgrex.Error, ConnectionError, DatabaseError] ->
      {:error, DatabaseError.from(error).message}
  end
end
