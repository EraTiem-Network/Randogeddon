defmodule Randogeddon.Gateway.Application do
  @moduledoc """
  The gateway's application: its settings read and checked (a setting that can't be used stops it, named in the log),
  what the start notices about them logged, then a supervisor of the database's pool and the start
  (`Randogeddon.Gateway.Starter`), which waits for the database and starts the rest beside itself
  (`Randogeddon.Gateway.Running`). A stop (SIGTERM) first saves and stops every game server (all at once), writes the
  last events and counts, then ends the ports (5 s each at most) and the pool: within the compose file's 30 s.

  In the tests (config `:gateway, :start` false) nothing of it starts: they start their parts themselves.
  """

  use Application

  require Logger

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.DatabaseWait
  alias Randogeddon.Core.Repo
  alias Randogeddon.Gateway.Config
  alias Randogeddon.Gateway.Logs
  alias Randogeddon.Gateway.ProcessUser
  alias Randogeddon.Gateway.Starter

  # The gateway's pool: 3 connections, as the Kotlin gateway's (its role allows 6: room for a restart's, GatewayRole.kt)
  @pool_size 3

  @impl Application
  @spec start(Application.start_type(), term()) :: {:ok, pid()} | {:error, term()}
  def start(_type, _args) do
    if Application.get_env(:gateway, :start, true) do
      start_gateway(System.get_env())
    else
      Supervisor.start_link([], strategy: :one_for_one, name: Randogeddon.Gateway.Supervisor)
    end
  end

  @impl Application
  @spec prep_stop(term()) :: term()
  def prep_stop(state) do
    Logger.info("Stopping")
    state
  end

  defp start_gateway(env) do
    Logs.setup()

    case Config.from_env(env) do
      {:ok, config} ->
        Enum.each(Config.start_notes(config, env), fn {level, message} -> Logger.log(level, message) end)
        # Archipelago's Python (APWorld code, third-party) as a user of its own, in the image
        :ok = Application.put_env(:gateway, :process_user, ProcessUser.from(config.game_server.run_as))
        {:ok, connect} = DatabaseConfig.connect(config.database)
        Repo.put_connect_options(Database.repo_options(connect, @pool_size))
        # The pool's first connections fail as expected until the tracker has given the role its password: not logged
        # as errors from its start on, until the start's wait is over (Database.await_ready/1)
        :ok = DatabaseWait.quiet()
        children = [Repo, {Starter, config}]
        Supervisor.start_link(children, strategy: :rest_for_one, name: Randogeddon.Gateway.Supervisor)

      {:error, message} ->
        Logger.error("Not started: #{message}")
        {:error, {:settings, message}}
    end
  end
end
