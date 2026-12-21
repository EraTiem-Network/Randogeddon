defmodule Randogeddon.Tracker.Migrations do
  @moduledoc """
  The database's schema, owned by the tracker with Ecto migrations (the user's choice of 2026-12-21, in place of the
  Kotlin tracker's Flyway): `priv/repo/migrations/<n>_<name>.exs`, numbered as Flyway's
  (database/src/main/resources/db/migration/V<n>__<name>.sql), each doing exactly what its SQL file does. Run at the
  tracker's start (`run/2`, before anything else uses the database):

    * a new, empty database gets all of them;
    * a database Flyway made (its `flyway_schema_history`, no `schema_migrations`) is handed over once: Ecto's table
      made and the migrations 1 to Flyway's highest successful version marked as run, nothing of them executed, then
      what is newer run. Flyway's table is left as it is (`scripts/deploy.sh` reads it until the switch). A failed
      row in Flyway's history (a schema in between) or a version past the tracker's own migrations stops the start;
    * a database already on Ecto gets what's new.

  As Database.kt's `migrate`: on connections of their own, without the programs' time limits (a migration may take
  longer than a query, and waits for the locks it needs), closed again when done; their session in UTC (the JVM's
  zone there). Concurrent starts wait for each other: an advisory lock of PostgreSQL's, held on one connection while
  the migrations run on two more (Ecto's migrator takes its own lock on `schema_migrations` besides).

  What Flyway did that isn't done here: its placeholders (`${...}`, none of the files uses one), the checksums of the
  migrations that ran (Ecto keeps none: a migration is never changed once released, as the Flyway files weren't).
  """

  require Logger

  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.DatabaseError
  alias Randogeddon.Core.Parsing
  alias Randogeddon.Core.Repo

  # The advisory lock every tracker's migrations take (any number, the same in every tracker)
  @lock_key 7_243_118_502_631_400
  # Ecto's migrator holds one for its lock on schema_migrations while a migration runs on another
  @pool_size 2
  # Ecto's own table, as its migrator makes it (Ecto.Migration.SchemaMigration on PostgreSQL)
  @ecto_table """
  CREATE TABLE IF NOT EXISTS "schema_migrations"
  ("version" bigint, "inserted_at" timestamp(0), PRIMARY KEY ("version"))
  """
  # A migration marked as run, as the migrator marks one
  @ecto_row ~s{INSERT INTO "schema_migrations" ("version", "inserted_at") VALUES ($1, $2)}
  # The rows of Flyway's history that aren't a migration: the schema it made, a row deleted by its repair
  @not_migrations ["SCHEMA", "DELETE"]

  defmodule Result do
    @moduledoc """
    What a run did: the Flyway version it took over (`nil`: none), the migrations it ran, and the schema's version
    after it (the highest migration that has run).
    """

    defstruct handed_over: nil, applied: [], version: 0

    @type t :: %__MODULE__{
            handed_over: pos_integer() | nil,
            applied: [non_neg_integer()],
            version: non_neg_integer()
          }
  end

  @doc "Where the migrations are: the tracker app's priv/repo/migrations (in a release too)."
  @spec path() :: Path.t()
  def path, do: Application.app_dir(:tracker, "priv/repo/migrations")

  @doc "The migrations' versions in `path`, in their order (from their files' names, `<n>_<name>.exs`)."
  @spec known_versions(Path.t()) :: [pos_integer()]
  def known_versions(path) do
    path
    |> Path.join("*.exs")
    |> Path.wildcard()
    |> Enum.flat_map(fn file ->
      case Integer.parse(Path.basename(file)) do
        {version, "_" <> _name} when version > 0 -> [version]
        _other -> []
      end
    end)
    |> Enum.sort()
  end

  @doc """
  The options the migrations connect with, for `connect` (DB_URL read): the login's, the session in UTC; no time
  limit on a statement or a lock (Database.kt migrates without them).
  """
  @spec connect_options(DatabaseConfig.Connect.t()) :: keyword()
  def connect_options(connect) do
    options = DatabaseConfig.postgrex_options(connect)
    Keyword.put(options, :parameters, [TimeZone: "UTC"] ++ Keyword.get(options, :parameters, []))
  end

  @doc """
  The schema brought up to date with the migrations in `path`, connected with `options` (Postgrex's options:
  `connect_options/1`, or a test's); what was done, or why it couldn't be (without PostgreSQL's details).
  """
  @spec run(keyword(), Path.t()) :: {:ok, Result.t()} | {:error, String.t()}
  def run(options, path \\ path()) do
    case Postgrex.start_link(Keyword.put(options, :pool_size, 1)) do
      {:ok, lock} -> locked(lock, options, path)
      {:error, _reason} -> {:error, "Could not connect for the schema's migrations"}
    end
  end

  @doc "What a run did, in the log at info level (as Flyway says it)."
  @spec log(Result.t()) :: :ok
  def log(%Result{} = result) do
    if result.handed_over do
      Logger.info(
        "The database's schema was Flyway's (version #{result.handed_over}): handed over to the tracker's " <>
          "migrations, 1 to #{result.handed_over} marked as run (flyway_schema_history is left as it is)"
      )
    end

    version = result.version

    case length(result.applied) do
      0 -> Logger.info("The database's schema is up to date (version #{version}): no migration necessary")
      count -> Logger.info("Applied #{count} migrations to the database's schema, now at version #{version}")
    end
  end

  # One start at a time: the lock is held on its own connection until the migrations are done (and goes with it)
  defp locked(lock, options, path) do
    _ = Postgrex.query!(lock, "SELECT pg_advisory_lock($1)", [@lock_key], timeout: :infinity)

    try do
      with_pool(options, path)
    after
      _ = Postgrex.query(lock, "SELECT pg_advisory_unlock($1)", [@lock_key])
    end
  rescue
    error in [Postgrex.Error, DBConnection.ConnectionError, DatabaseError] ->
      {:error, "The schema couldn't be migrated: #{DatabaseError.from(error).message}"}

    error in [Ecto.MigrationError] ->
      {:error, "The schema couldn't be migrated: #{Exception.message(error)}"}
  after
    GenServer.stop(lock)
  end

  # The migrations' pool, as the Repo's dynamic one in this process (and in the migrator's, by `dynamic_repo`)
  defp with_pool(options, path) do
    pool_options = Keyword.merge(options, pool_size: @pool_size, timeout: :infinity, log: false)

    case Repo.start_link(name: nil, connect: pool_options) do
      {:ok, pool} -> on_pool(pool, path)
      {:error, _reason} -> {:error, "Could not connect for the schema's migrations"}
    end
  end

  defp on_pool(pool, path) do
    previous = Repo.put_dynamic_repo(pool)

    try do
      migrate(pool, path)
    after
      _ = Repo.put_dynamic_repo(previous)
      Supervisor.stop(pool)
    end
  end

  defp migrate(pool, path) do
    with {:ok, handed_over} <- hand_over(known_versions(path)) do
      applied = Ecto.Migrator.run(Repo, path, :up, all: true, log: false, dynamic_repo: pool)
      {:ok, %Result{handed_over: handed_over, applied: applied, version: version()}}
    end
  end

  # Flyway's schema to Ecto, once: only without Ecto's table (a database on Ecto already, or a new one, has nothing to
  # hand over)
  defp hand_over(known) do
    cond do
      table?("schema_migrations") -> {:ok, nil}
      table?("flyway_schema_history") -> from_flyway(known)
      true -> {:ok, nil}
    end
  end

  defp table?(name), do: Repo.query!("SELECT to_regclass($1) IS NOT NULL", [name]).rows == [[true]]

  defp from_flyway(known) do
    %{rows: rows} = Repo.query!("SELECT version, type, success FROM flyway_schema_history ORDER BY installed_rank")
    rows = Enum.map(rows, fn [version, type, success] -> {version, type, success} end)

    with :ok <- none_failed(rows),
         {:ok, versions} <- flyway_versions(rows),
         :ok <- not_past(versions, known) do
      mark(versions, known)
    end
  end

  defp none_failed(rows) do
    case Enum.find(rows, fn {_version, _type, success} -> success != true end) do
      nil ->
        :ok

      {version, _type, _success} ->
        {:error,
         "Flyway's history of the database has a failed migration (#{version || "without a version"}): the schema " <>
           "is in between, mend it before the tracker takes it over"}
    end
  end

  defp flyway_versions(rows) do
    rows
    |> Enum.reject(fn {version, type, _success} -> is_nil(version) or type in @not_migrations end)
    |> Enum.reduce_while({:ok, []}, &add_flyway_version/2)
  end

  defp add_flyway_version({version, _type, _success}, {:ok, versions}) do
    case Parsing.int_or_nil(version) do
      number when is_integer(number) and number > 0 -> {:cont, {:ok, [number | versions]}}
      _other -> {:halt, {:error, "Flyway's history of the database has a version that is no number: #{version}"}}
    end
  end

  defp not_past(versions, known) do
    highest = Enum.max(versions, fn -> 0 end)
    newest = List.last(known) || 0

    if highest > newest do
      {:error,
       "Flyway's history of the database is at version #{highest}, past the tracker's migrations (up to " <>
         "#{newest}): a newer tracker made it"}
    else
      :ok
    end
  end

  # No migration ran under Flyway: nothing to take over, every migration runs
  defp mark([], _known), do: {:ok, nil}

  defp mark(versions, known) do
    highest = Enum.max(versions)
    now = NaiveDateTime.truncate(NaiveDateTime.utc_now(), :second)

    {:ok, highest} =
      Repo.transact(fn ->
        _ = Repo.query!(@ecto_table)

        known
        |> Enum.filter(&(&1 <= highest))
        |> Enum.each(fn version -> _ = Repo.query!(@ecto_row, [version, now]) end)

        {:ok, highest}
      end)

    {:ok, highest}
  end

  defp version do
    %{rows: [[version]]} = Repo.query!("SELECT coalesce(max(version), 0) FROM schema_migrations")
    version
  end
end
