defmodule Randogeddon.Gateway.Starter do
  @moduledoc """
  The gateway's start after its settings (Application.kt's `main`): waits for the database (up to 2 minutes for the
  login and as long again for the tables: the tracker makes both, on a new database a moment after both started), says
  whether its login is a superuser, then starts everything else beside itself (`Randogeddon.Gateway.Running`), which
  logs what runs once its ports listen (`log_started/2`). A database that isn't ready in time ends the gateway with an
  error, as the Kotlin gateway's start fails then (the container is started again).

  It waits in its own process, not in the application's start: a stop (SIGTERM) while it waits ends it at once.
  """

  use GenServer, restart: :transient

  require Logger

  alias Randogeddon.Core.Database
  alias Randogeddon.Gateway.Archipelago
  alias Randogeddon.Gateway.Config
  alias Randogeddon.Gateway.InternalApi
  alias Randogeddon.Gateway.Running
  alias Randogeddon.Gateway.Settings

  # How long the start waits for its database login, and as long again for the tables (Application.kt's DATABASE_WAIT)
  @database_wait 120_000
  # How long the internal API's open calls may take to finish at a stop (the game servers are stopped before it)
  @api_shutdown 5_000

  @doc "The start, with the settings read."
  @spec start_link(Config.t()) :: GenServer.on_start()
  def start_link(%Config{} = config), do: GenServer.start_link(__MODULE__, config, name: __MODULE__)

  @doc """
  The options of the internal API's Bandit, for `config` and this build's `version`, with the plug's `options` beyond
  the token and the versions (the gateway's parts: `Randogeddon.Gateway.InternalApi`).
  """
  @spec api_options(Config.t(), String.t(), keyword()) :: keyword()
  def api_options(%Config{} = config, version, options \\ []) do
    token = config.internal_token
    ap_root = config.game_server.ap_root
    plug = [token: fn -> token end, version: fn -> version end, versions: fn -> Archipelago.versions(ap_root) end]

    [
      plug: {InternalApi, Keyword.merge(options, plug)},
      port: config.internal_port,
      startup_log: false,
      thousand_island_options: [shutdown_timeout: @api_shutdown]
    ]
  end

  @doc "What runs, once the relay and the internal API listen (Application.kt's line)."
  @spec log_started(Config.t(), String.t()) :: :ok
  def log_started(%Config{} = config, version) do
    relay_port = config.port
    api_port = config.internal_port

    clients =
      if config.base_domain != "",
        do: "<session>.#{config.base_domain}",
        else: "ws://<host>:#{relay_port}/<session>"

    Logger.info(
      "Gateway #{version} on port #{relay_port} (#{clients}), internal API on port #{api_port}, " <>
        "Archipelago #{Enum.join(Archipelago.versions(config.game_server.ap_root), ", ")}, " <>
        "up to #{Settings.game_servers()} game servers at once (0: no limit), " <>
        "asleep after #{Settings.idle_minutes()} min without players (0: never), " <>
        "#{config.game_server.generations_at_once} generations at once"
    )
  end

  @impl GenServer
  @spec init(Config.t()) :: {:ok, Config.t(), {:continue, :start}}
  def init(config), do: {:ok, config, {:continue, :start}}

  @impl GenServer
  @spec handle_continue(:start, Config.t()) :: {:noreply, Config.t()}
  def handle_continue(:start, config) do
    case Database.await_ready(@database_wait) do
      :ok ->
        start_running(config)

      {:error, reason} ->
        Logger.error("Not started: #{reason}")
        System.stop(1)
    end

    {:noreply, config}
  end

  # Everything else, beside this process (a start that fails ends the gateway: the container is started again)
  defp start_running(config) do
    _ = warn_if_superuser(config)
    version = Randogeddon.Gateway.version()
    running = %{id: Running, start: {Running, :start_link, [{config, version}]}, type: :supervisor}

    case Supervisor.start_child(Randogeddon.Gateway.Supervisor, running) do
      {:ok, _pid} ->
        :ok

      {:error, {:already_started, _pid}} ->
        :ok

      {:error, reason} ->
        Logger.error("Not started: #{inspect(reason)}")
        System.stop(1)
    end
  end

  # Only a warning depends on it (runCatching in Application.kt)
  defp warn_if_superuser(config) do
    if Database.superuser?() do
      Logger.warning(
        "The gateway logs in as a superuser of the database (#{config.database.user}): give it its own role " <>
          "(GATEWAY_DB_USER)"
      )
    end
  rescue
    error -> Logger.debug("Could not ask whether the login is a superuser: #{Exception.message(error)}")
  end
end
