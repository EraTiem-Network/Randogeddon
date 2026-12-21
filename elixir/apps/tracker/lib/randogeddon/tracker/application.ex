defmodule Randogeddon.Tracker.Application do
  @moduledoc """
  The tracker's application (Application.kt's `main`): its settings read and checked (a setting that can't be used
  stops it, named in the log), the start line logged, then a supervisor of the database's pool and the start
  (`Randogeddon.Tracker.Starter`), which waits for the database, migrates its schema and starts the rest beside itself
  (`Randogeddon.Tracker.Running`).

  In the tests (config `:tracker, :start` false) nothing of it starts: they start their parts themselves.
  """

  use Application

  require Logger

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.DatabaseWait
  alias Randogeddon.Core.Repo
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Logs
  alias Randogeddon.Tracker.Starter

  # The tracker's pool: 5 connections, as the Kotlin tracker's (Database.kt's `connect`, its default poolSize). Its
  # migrations have a pool of their own (Randogeddon.Tracker.Migrations)
  @pool_size 5

  @impl Application
  @spec start(Application.start_type(), term()) :: {:ok, pid()} | {:error, term()}
  def start(_type, _args) do
    if Application.get_env(:tracker, :start, true) do
      start_tracker(System.get_env())
    else
      Supervisor.start_link([], strategy: :one_for_one, name: Randogeddon.Tracker.Supervisor)
    end
  end

  defp start_tracker(env) do
    Logs.setup()

    case Config.from_env(env) do
      {:ok, config} ->
        Logger.info("Dashboard on port #{config.port}, the game servers on #{config.gateway_host}")
        {:ok, connect} = DatabaseConfig.connect(config.database)
        Repo.put_connect_options(Database.repo_options(connect, @pool_size))
        # The pool's first connections may fail as expected while the database is still starting: not logged as
        # errors from its start on, until the start's wait is over (Database.await_login/1)
        :ok = DatabaseWait.quiet()
        children = [Repo, {Starter, config}]
        Supervisor.start_link(children, strategy: :rest_for_one, name: Randogeddon.Tracker.Supervisor)

      {:error, message} ->
        Logger.error("Not started: #{message}")
        {:error, {:settings, message}}
    end
  end
end
