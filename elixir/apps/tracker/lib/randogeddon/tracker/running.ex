defmodule Randogeddon.Tracker.Running do
  @moduledoc """
  Everything the tracker runs once its database answers and its schema is migrated (Installs.kt after the database,
  then Routings.kt and the server's start), under one supervisor (rest for one: a part that fails is started again
  with everything after it), in Kotlin's order:

    * the accounts' memory (`Randogeddon.Tracker.Accounts.Context`'s processes): the wrong login attempts, the mails
      per user, the pending two-factor logins, the password resets' counts, the bridge keys' last use, the provider
      logins under way, and the provider's client (only with single sign-on);
    * the rate limits per client address (`Randogeddon.Tracker.Web.RateLimits`);
    * the expired logins' and password reset links' clean-up every 6 hours
      (`Randogeddon.Tracker.Accounts.ExpiredLogins`);
    * the sessions' trackers (`Randogeddon.Tracker.Live.Trackers`): each session's connection to its game server and
      its state, one process each; the live sessions start and stop them;
    * the live sessions followed (LiveSessions.watch), with the PubSub of their streams: the PubSub
      (`Randogeddon.Tracker.PubSub`), the streams' pollers and counts (`Randogeddon.Tracker.Web.Streams`), the
      finished sessions' archives (`Randogeddon.Tracker.Sessions.Archives`, read at their start), the files of the data
      directory served to everyone (`Randogeddon.Tracker.Sessions.SharedFiles`: the tracker packs, the games' icons),
      the packs' own logic (`Randogeddon.Tracker.Sessions.PackLogics`), the full Blocked lookups
      (`Randogeddon.Tracker.Sessions.FullBlocked`) and the live sessions
      (`Randogeddon.Tracker.Sessions.LiveSessions`: at their start they list the gateway and start the trackers of the
      running sessions; every 10 s again, with their background rounds; at a stop every dashboard kept first);
    * the sessions' administration (`admin_children/2`): the slots' passwords and locks watched, the accounts' clean-up
      every 6 hours, the sessions' lifecycle (their countdown), the new sessions' creations (at a stop they end), the
      past sessions' clean-up every hour, the new session form's pace, and the spoiler logs with their searches' pace;
    * the HTTP endpoint (`Randogeddon.Tracker.Endpoint`, Bandit at `PORT`): the health route, the login, the accounts,
      the bridge's keys and downloads, the admin panel, the sessions: new ones, their management, people, watchers and
      share link, their live state and streams; the web app's files.

  The sessions the login and the routes ask are the live sessions' (`LiveSessions.directory/1`); the accounts'
  context asks them what it needs (`sessions_context/2`).
  """

  use Supervisor

  alias Randogeddon.Core.Stores.SessionEvents
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.SessionSnapshots
  alias Randogeddon.Tracker.Accounts.AccountCleanup
  alias Randogeddon.Tracker.Accounts.BridgeKeys
  alias Randogeddon.Tracker.Accounts.Context
  alias Randogeddon.Tracker.Accounts.ExpiredLogins
  alias Randogeddon.Tracker.Accounts.LoginAttempts
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Accounts.MailLimits
  alias Randogeddon.Tracker.Accounts.OidcClient
  alias Randogeddon.Tracker.Accounts.PasswordResets
  alias Randogeddon.Tracker.Accounts.PendingLogins
  alias Randogeddon.Tracker.Accounts.SingleSignOn
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Endpoint
  alias Randogeddon.Tracker.Live.Trackers
  alias Randogeddon.Tracker.Sessions.Archives
  alias Randogeddon.Tracker.Sessions.Creations
  alias Randogeddon.Tracker.Sessions.Directory
  alias Randogeddon.Tracker.Sessions.FullBlocked
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.LiveRounds
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.PackLogics
  alias Randogeddon.Tracker.Sessions.PastCleanUp
  alias Randogeddon.Tracker.Sessions.SessionAdmin
  alias Randogeddon.Tracker.Sessions.SessionLifecycle
  alias Randogeddon.Tracker.Sessions.SharedFiles
  alias Randogeddon.Tracker.Sessions.SlotPasswordsWatch
  alias Randogeddon.Tracker.Sessions.SlotRenewals
  alias Randogeddon.Tracker.Spoiler.Logs
  alias Randogeddon.Tracker.Spoiler.Searches
  alias Randogeddon.Tracker.Web.Pace
  alias Randogeddon.Tracker.Web.RateLimits
  alias Randogeddon.Tracker.Web.Site
  alias Randogeddon.Tracker.Web.Streams
  alias Randogeddon.Tracker.Web.StreamsEnd

  @doc "Everything, for `config`."
  @spec start_link(Config.t()) :: Supervisor.on_start()
  def start_link(%Config{} = config), do: Supervisor.start_link(__MODULE__, config, name: __MODULE__)

  @doc """
  The endpoint's configuration at the start, for `config`: Bandit at `PORT` on every address (as Ktor's Netty), its
  answers gzipped where a client takes it (Installs.kt's Compression: gzip only), the server started; the web app's
  folder and whether the login cookie is secure (HTTPS only), for its plugs; at the stop 5 s for the open answers; the site (`Randogeddon.Tracker.Web.Site`)
  with `context`, the accounts' (`nil`: none, the routes that need it aren't asked; a test).
  """
  @spec endpoint_options(Config.t(), Context.t() | nil, Directory.t()) :: keyword()
  def endpoint_options(%Config{} = config, context \\ nil, sessions \\ Directory.stored()) do
    [
      http: [
        port: config.port,
        http_options: [response_encodings: ["gzip"]],
        thousand_island_options: [shutdown_timeout: 5_000]
      ],
      server: true,
      web_dir: config.web_dir,
      cookie_secure: config.cookie_secure,
      site: Site.new(config, context, sessions)
    ]
  end

  @doc """
  The live sessions' processes for `config`, in Kotlin's order: the streams' PubSub and pollers, the archives, what
  the live sessions' rounds and the routes ask for everyone (the tracker packs' and the icons' files, the gateway's
  PopTrackers, the full Blocked lookups), the live sessions themselves (with the database's stores, the session events
  and snapshots for their trackers).
  """
  @spec live_children(Config.t()) :: [Supervisor.child_spec() | module() | {module(), keyword()}]
  def live_children(%Config{} = config) do
    [
      {Phoenix.PubSub, name: Streams.pubsub()},
      Streams,
      {Archives, state_dir: config.state_dir, snapshots: SessionSnapshots},
      SharedFiles,
      {
        PackLogics,
        # The viewers' reports as well as the background's
        game_server: GameServerClient.of(config), on_report: &LiveRounds.keep_items(LiveSessions, &1, &2, &3)
      },
      FullBlocked,
      {LiveSessions,
       config: config,
       snapshots: SessionSnapshots,
       tracker_options: [events: SessionEvents, snapshots: SessionSnapshots]}
    ]
  end

  @doc """
  The sessions' administration for `config`, with the accounts' `context`: what looks after the sessions in Kotlin's
  order (the slots' passwords, the accounts' clean-up, the sessions' lifecycle, the past sessions' clean-up), and what
  the routes ask: the creations of new sessions, whose IDs the clean-up's deletions look at too, the spoiler logs
  (forgotten at a deletion) and their searches' pace, and the form's pace.
  """
  @spec admin_children(Config.t(), Context.t()) :: [module() | {module(), keyword()}]
  def admin_children(%Config{} = config, %Context{} = context) do
    client = GameServerClient.of(config)
    of_sessions = [config: config, game_server: client]

    [
      {SlotPasswordsWatch, of_sessions},
      {AccountCleanup, context: context},
      {SessionLifecycle, of_sessions},
      {Creations, of_sessions},
      Logs,
      Searches,
      {PastCleanUp, admin: %SessionAdmin{config: config, client: client}},
      Pace
    ]
  end

  @doc """
  Puts `options` (`endpoint_options/2`, or a test's) into the endpoint's configuration, over what config/config.exs
  says (its adapter, its error pages): Phoenix reads it when the endpoint starts.
  """
  @spec configure_endpoint(keyword()) :: :ok
  def configure_endpoint(options) do
    base = Application.get_env(:tracker, Endpoint, [])
    Application.put_env(:tracker, Endpoint, Keyword.merge(base, options))
  end

  @doc "The accounts' processes for `config`, in their order (the provider's client only with single sign-on)."
  @spec accounts_children(Config.t()) :: [Supervisor.child_spec() | module() | {module(), keyword()}]
  def accounts_children(%Config{} = config) do
    oidc =
      if config.oidc,
        do: [{OidcClient, config: config.oidc, redirect_uri: SingleSignOn.callback_url(config)}],
        else: []

    [LoginAttempts, MailLimits, PendingLogins, PasswordResets, BridgeKeys, SingleSignOn] ++ oidc
  end

  @doc """
  What the accounts' context asks of the sessions (`Randogeddon.Tracker.Accounts.Context`'s seams), from `sessions`:
  they are read again (nothing to do for the database's), the sessions each account plays in, the running sessions
  each account created, the sessions an account manages; and an account that ends has the slots only it played get new
  passwords (`SlotRenewals.renew_only_theirs/3`, the live sessions' slots, told to the gateway of `client`).
  """
  @spec sessions_context(Directory.t(), GameServerClient.t()) :: keyword()
  def sessions_context(%Directory{} = sessions, %GameServerClient{} = client) do
    [
      renew_only_theirs: &SlotRenewals.renew_only_theirs(LiveSessions, client, &1),
      refresh_sessions: fn -> Directory.refresh(sessions) end,
      sessions_of: fn -> Directory.sessions_of(sessions) end,
      running_created: &SessionSetup.running_created/0,
      running_created_by: &SessionSetup.running_created_by/1,
      managed_by: &Directory.managed_by(sessions, &1)
    ]
  end

  @impl Supervisor
  @spec init(Config.t()) :: {:ok, {Supervisor.sup_flags(), [Supervisor.child_spec()]}}
  def init(config) do
    :ok = LoginService.log_settings(config)
    sessions = LiveSessions.directory()
    context = Context.new(config, sessions_context(sessions, GameServerClient.of(config)))
    :ok = configure_endpoint(endpoint_options(config, context, sessions))
    accounts = accounts_children(config) ++ [RateLimits, ExpiredLogins]
    sessions = [Trackers | live_children(config)] ++ admin_children(config, context)

    Supervisor.init(accounts ++ sessions ++ [Endpoint, StreamsEnd],
      strategy: :rest_for_one,
      max_restarts: 3,
      max_seconds: 10
    )
  end
end
