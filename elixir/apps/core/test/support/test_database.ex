defmodule Randogeddon.Core.TestDatabase do
  @moduledoc """
  The stores' tests' database. For a run, a fresh database gets the migrations in the order of
  database/src/main/resources/db/migration/index.txt (as the tracker's Flyway applies them, each in a transaction of
  its own), and the gateway's role with exactly the rights GatewayRole.kt gives it; the stores are tested connected AS
  that role, so a missing grant fails, and one too many shows. Both are dropped after the run.

  TEST_DATABASE_URL: a superuser's URL (`postgresql://<user>:<password>@<host>:<port>/postgres`).
  """

  alias Postgrex.SimpleConnection
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.TestDatabase.Script

  @migrations Path.expand("../../../../../database/src/main/resources/db/migration", __DIR__)

  @enforce_keys [:name, :role, :password]
  defstruct [:name, :role, :password]

  @type t :: %__MODULE__{name: String.t(), role: String.t(), password: String.t()}

  @doc "TEST_DATABASE_URL, trimmed; empty without one."
  @spec url() :: String.t()
  def url, do: "TEST_DATABASE_URL" |> System.get_env("") |> String.trim()

  @doc "A new database and role for this run, made."
  @spec create() :: t()
  def create do
    tag = 4 |> :crypto.strong_rand_bytes() |> Base.encode16(case: :lower)
    password = 16 |> :crypto.strong_rand_bytes() |> Base.encode16(case: :lower)
    database = %__MODULE__{name: "rg_gateway_test_#{tag}", role: "rg_gateway_test_#{tag}", password: password}
    _ = admin(fn conn -> Postgrex.query!(conn, ~s(CREATE DATABASE "#{database.name}"), []) end)
    {:ok, script} = SimpleConnection.start_link(Script, [], superuser_options(database.name))

    try do
      Enum.each(migrations(), fn file -> run!(script, File.read!(file)) end)
      run!(script, Enum.join(gateway_role_statements(database.role, database.password), ";\n"))
    after
      GenServer.stop(script)
    end

    database
  end

  @doc "The run's database and role, gone."
  @spec drop(t()) :: :ok
  def drop(%__MODULE__{} = database) do
    _ =
      admin(fn conn ->
        _ = Postgrex.query!(conn, ~s(DROP DATABASE IF EXISTS "#{database.name}" WITH (FORCE)), [])
        Postgrex.query!(conn, "DROP ROLE IF EXISTS #{database.role}", [])
      end)

    :ok
  end

  @doc "The superuser's connection options to `database` (the tables' owner, as the tracker is)."
  @spec superuser_options(String.t()) :: keyword()
  def superuser_options(database) do
    uri = URI.parse(url())
    [user, password] = (uri.userinfo || "") |> String.split(":", parts: 2) |> Enum.map(&URI.decode/1) |> pad()
    [hostname: uri.host || "localhost", port: uri.port || 5432, username: user, password: password, database: database]
  end

  @doc "The gateway's login to the run's database, as DB_URL, DB_USER and DB_PASSWORD give it."
  @spec gateway_config(t()) :: DatabaseConfig.t()
  def gateway_config(%__MODULE__{} = database) do
    uri = URI.parse(url())
    url = "postgresql://#{host(uri.host)}:#{uri.port || 5432}/#{database.name}"
    %DatabaseConfig{url: url, user: database.role, password: database.password}
  end

  @doc "The migrations in the order of index.txt (MigrationIndex.kt: one file name per line, `#` a comment)."
  @spec migrations() :: [Path.t()]
  def migrations do
    @migrations
    |> Path.join("index.txt")
    |> File.read!()
    |> String.split(["\r\n", "\n"])
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == "" or String.starts_with?(&1, "#")))
    |> Enum.map(&Path.join(@migrations, &1))
  end

  @doc """
  GatewayRole.kt's `statements` for a role that isn't there yet: a login with at most 6 connections, reading the four
  tables, updating sessions' two time columns, adding session_events' four columns of its own kinds (the policy). The
  password is given as it is here (the Kotlin code gives its SCRAM verifier: PostgreSQL stores that).
  """
  @spec gateway_role_statements(String.t(), String.t()) :: [String.t()]
  def gateway_role_statements(role, password) do
    [
      "CREATE ROLE #{role}",
      "ALTER ROLE #{role} LOGIN CONNECTION LIMIT 6 PASSWORD '#{password}'",
      "GRANT USAGE ON SCHEMA public TO #{role}",
      "REVOKE ALL ON ALL TABLES IN SCHEMA public FROM #{role}",
      "REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM #{role}",
      "GRANT SELECT ON sessions, session_hosted_slots, slot_passwords, app_settings TO #{role}",
      "GRANT UPDATE (run_time_ms, counted_until) ON sessions TO #{role}",
      "GRANT INSERT (session, at_ms, kind, packet) ON session_events TO #{role}",
      "DROP POLICY IF EXISTS gateway_event_kinds ON session_events",
      "CREATE POLICY gateway_event_kinds ON session_events FOR INSERT TO #{role} " <>
        "WITH CHECK (kind IN ('packet', 'start', 'stop'))",
      "COMMENT ON POLICY gateway_event_kinds ON session_events IS '#{role} may add packet, start, stop'"
    ]
  end

  defp admin(fun) do
    database = (URI.parse(url()).path || "") |> String.trim_leading("/") |> default_database()
    {:ok, conn} = Postgrex.start_link(superuser_options(database))

    try do
      fun.(conn)
    after
      GenServer.stop(conn)
    end
  end

  # One script in one simple query: several statements (and DO blocks) at once, in one transaction, as Flyway runs a
  # migration
  defp run!(script, sql) do
    case SimpleConnection.call(script, {:query, sql}, 60_000) do
      %Postgrex.Error{} = error -> raise error
      results when is_list(results) -> :ok
    end
  end

  defp default_database(""), do: "postgres"
  defp default_database(name), do: name

  defp host(host) when is_binary(host), do: if(String.contains?(host, ":"), do: "[#{host}]", else: host)
  defp host(nil), do: "localhost"

  defp pad([user]), do: [user, ""]
  defp pad([user, password]), do: [user, password]

  defmodule Script do
    @moduledoc "A connection that runs SQL scripts by PostgreSQL's simple query protocol (Postgrex.SimpleConnection)."

    @behaviour Postgrex.SimpleConnection

    alias Postgrex.SimpleConnection

    @impl true
    @spec init(term()) :: {:ok, map()}
    def init(_args), do: {:ok, %{from: nil}}

    @impl true
    @spec handle_call({:query, String.t()}, term(), map()) :: {:query, String.t(), map()}
    def handle_call({:query, sql}, from, state), do: {:query, sql, %{state | from: from}}

    @impl true
    @spec handle_result([Postgrex.Result.t()] | Postgrex.Error.t(), map()) :: {:noreply, map()}
    def handle_result(results, state) do
      SimpleConnection.reply(state.from, results)
      {:noreply, state}
    end

    @impl true
    @spec notify(binary(), binary(), map()) :: :ok
    def notify(_channel, _payload, _state), do: :ok
  end
end
