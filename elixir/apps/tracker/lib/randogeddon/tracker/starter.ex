defmodule Randogeddon.Tracker.Starter do
  @moduledoc """
  The tracker's start after its settings (Installs.kt's database, made before anything else): waits for the database
  login (up to 2 minutes), migrates the schema (`Randogeddon.Tracker.Migrations`: a new database made, one of
  Flyway's handed over once, what's new added), says whether its login is a superuser, then starts everything else
  beside itself (`Randogeddon.Tracker.Running`). A database that isn't ready in time or a schema that can't be
  migrated ends the tracker with an error, as the Kotlin tracker's start fails then (the container is started again).

  The Kotlin tracker doesn't wait for the login (its Flyway fails at once when the database isn't there yet): here it
  waits as the gateway does (`Randogeddon.Core.Database.await_login/1`), quietly.

  After the migrations (the tables are there) the gateway's own database role is made or brought back to its rights
  (`Randogeddon.Tracker.GatewayRole`, with GATEWAY_DB_USER and GATEWAY_DB_PASSWORD); one that can't be ends the tracker
  too. Without a password for it (outside compose, which always sets one) a role made before can't log in any more.

  It waits in its own process, not in the application's start: a stop (SIGTERM) while it waits ends it at once.
  """

  use GenServer, restart: :transient

  require Logger

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.GatewayRole
  alias Randogeddon.Tracker.Migrations
  alias Randogeddon.Tracker.Running

  # How long the start waits for its database login (the gateway's DATABASE_WAIT)
  @database_wait 120_000

  @doc "The start, with the settings read."
  @spec start_link(Config.t()) :: GenServer.on_start()
  def start_link(%Config{} = config), do: GenServer.start_link(__MODULE__, config, name: __MODULE__)

  @impl GenServer
  @spec init(Config.t()) :: {:ok, Config.t(), {:continue, :start}}
  def init(config), do: {:ok, config, {:continue, :start}}

  @impl GenServer
  @spec handle_continue(:start, Config.t()) :: {:noreply, Config.t()}
  def handle_continue(:start, config) do
    with :ok <- Database.await_login(@database_wait),
         {:ok, schema} <- migrate(config) do
      :ok = Migrations.log(schema)
      _ = warn_if_superuser(config)
      :ok = running(config, gateway_role(config))
    else
      {:error, reason} ->
        Logger.error("Not started: #{reason}")
        System.stop(1)
    end

    {:noreply, config}
  end

  defp migrate(config) do
    {:ok, connect} = DatabaseConfig.connect(config.database)
    Migrations.run(Migrations.connect_options(connect))
  end

  defp running(config, :ok), do: start_running(config)

  defp running(_config, {:error, reason}) do
    Logger.error("Not started: #{reason}")
    System.stop(1)
  end

  @doc "The gateway's database role as the settings have it: made with its rights, or taken back; why it can't be made."
  @spec gateway_role(Config.t()) :: :ok | {:error, String.t()}
  def gateway_role(%Config{gateway_db_user: role, gateway_db_password: password}) do
    if String.trim(password) == "", do: without_role(role), else: with_role(role, password)
  end

  defp with_role(role, password) do
    with :ok <- GatewayRole.ensure(role, password),
         do: Logger.info("The gateway's database role #{role} has its rights")
  end

  defp without_role(role) do
    case GatewayRole.retire(role) do
      {:ok, true} ->
        Logger.warning("No GATEWAY_DB_PASSWORD: the gateway's database role #{role} can't log in any more")

      {:ok, false} ->
        :ok

      {:error, reason} ->
        Logger.warning("Could not take the rights of the gateway's database role #{role} away: #{reason}")
    end

    Logger.warning(
      "No GATEWAY_DB_PASSWORD: the tracker makes no database role for the gateway (it logs in as DB_USER says)"
    )
  end

  # Everything else, beside this process (a start that fails ends the tracker: the container is started again)
  defp start_running(config) do
    running = %{id: Running, start: {Running, :start_link, [config]}, type: :supervisor}

    case Supervisor.start_child(Randogeddon.Tracker.Supervisor, running) do
      {:ok, _pid} ->
        :ok

      {:error, {:already_started, _pid}} ->
        :ok

      {:error, reason} ->
        Logger.error("Not started: #{inspect(reason)}")
        System.stop(1)
    end
  end

  # Only a warning depends on it (runCatching in Installs.kt)
  defp warn_if_superuser(config) do
    if Database.superuser?() do
      Logger.warning(
        "The tracker logs in as a superuser of the database (#{config.database.user}): give it a role of its own " <>
          "(TRACKER_DB_USER)"
      )
    end
  rescue
    error -> Logger.debug("Could not ask whether the login is a superuser: #{Exception.message(error)}")
  end
end
