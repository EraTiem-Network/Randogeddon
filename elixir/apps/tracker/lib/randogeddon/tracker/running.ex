defmodule Randogeddon.Tracker.Running do
  @moduledoc """
  Everything the tracker runs once its database answers and its schema is migrated (Installs.kt after the database,
  then Routings.kt and the server's start), under one supervisor (rest for one: a part that fails is started again
  with everything after it), in Kotlin's order. So far only its last part:

    * the HTTP endpoint (`Randogeddon.Tracker.Endpoint`, Bandit at `PORT`): the health route and the web app's files,
      every answer with the security headers.

  Kotlin's parts before it, which come with the later steps (each before the endpoint, in this order): the stores;
  the live sessions followed (LiveSessions.watch, the live state, with the PubSub of their streams); the slot
  passwords watched, the logins' and the password resets' clean-ups, the accounts' clean-up (accounts and login); the
  sessions' lifecycle and the past sessions' clean-up (admin and sessions); at a stop the live sessions closed before
  the pool.
  """

  use Supervisor

  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Endpoint

  @doc "Everything, for `config`."
  @spec start_link(Config.t()) :: Supervisor.on_start()
  def start_link(%Config{} = config), do: Supervisor.start_link(__MODULE__, config, name: __MODULE__)

  @doc """
  The endpoint's configuration at the start, for `config`: Bandit at `PORT` on every address (as Ktor's Netty), its
  answers gzipped where a client takes it (Installs.kt's Compression: gzip only), the server started; the web app's
  folder and whether the login cookie is secure (HTTPS only), for its plugs.
  """
  @spec endpoint_options(Config.t()) :: keyword()
  def endpoint_options(%Config{} = config) do
    [
      http: [port: config.port, http_options: [response_encodings: ["gzip"]]],
      server: true,
      web_dir: config.web_dir,
      cookie_secure: config.cookie_secure
    ]
  end

  @doc """
  Puts `options` (`endpoint_options/1`, or a test's) into the endpoint's configuration, over what config/config.exs
  says (its adapter, its error pages): Phoenix reads it when the endpoint starts.
  """
  @spec configure_endpoint(keyword()) :: :ok
  def configure_endpoint(options) do
    base = Application.get_env(:tracker, Endpoint, [])
    Application.put_env(:tracker, Endpoint, Keyword.merge(base, options))
  end

  @impl Supervisor
  @spec init(Config.t()) :: {:ok, {Supervisor.sup_flags(), [Supervisor.child_spec()]}}
  def init(config) do
    :ok = configure_endpoint(endpoint_options(config))
    Supervisor.init([Endpoint], strategy: :rest_for_one, max_restarts: 3, max_seconds: 10)
  end
end
