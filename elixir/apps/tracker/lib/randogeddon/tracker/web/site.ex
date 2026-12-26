defmodule Randogeddon.Tracker.Web.Site do
  @moduledoc """
  What the tracker's plugs and routes work with, in place of what Ktor's plugins and Koin give the Kotlin routes: the
  settings, the accounts' context (`Randogeddon.Tracker.Accounts.Context`: the services' processes, the mails), how a
  login is checked (`Randogeddon.Tracker.Web.LoginCheck`), whose a bridge key is (`BridgeKeys.user_of/3`), how the
  login of a cookie of before ends (CrossSite.kt's `endLogin`) and the rate limits' process; the sessions (a
  `Directory`: the live sessions' in the running tracker, `Randogeddon.Tracker.Sessions.LiveSessions.directory/1`),
  the live sessions' process (their summaries and streams), those of the new sessions' creations, of finishing and
  reopening them, of the new session form's pace, of the spoiler logs and of their searches' pace, of the data
  directory's files (the tracker packs, the games' icons), of the packs' own logic and of the full Blocked lookups; and
  how many share link streams an address may have open (the Administrators' setting).

  As a plug, the first of the endpoint's, it puts the site of the endpoint's configuration (`:site`,
  `Randogeddon.Tracker.Running`) into the request (`conn.private[:tracker_site]`), where the others take it
  (`of/1`). Tests put their own there.
  """

  @behaviour Plug

  alias Randogeddon.Core.Stores.AppSettings
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.BridgeKeys
  alias Randogeddon.Tracker.Accounts.Context
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Sessions.Creations
  alias Randogeddon.Tracker.Sessions.Directory
  alias Randogeddon.Tracker.Sessions.FullBlocked
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.PackLogics
  alias Randogeddon.Tracker.Sessions.SessionAdmin
  alias Randogeddon.Tracker.Sessions.SessionLifecycle
  alias Randogeddon.Tracker.Sessions.SharedFiles
  alias Randogeddon.Tracker.Spoiler.Logs
  alias Randogeddon.Tracker.Spoiler.Searches
  alias Randogeddon.Tracker.Web.LoginCheck
  alias Randogeddon.Tracker.Web.Pace
  alias Randogeddon.Tracker.Web.RateLimits

  @enforce_keys [:config, :logins]
  defstruct [
    :config,
    :logins,
    context: nil,
    bridge_user_of: &__MODULE__.nobody/1,
    end_login: &LoginService.logout_cookie/1,
    rate_limits: RateLimits,
    sessions: nil,
    game_server: nil,
    live_sessions: LiveSessions,
    creations: Creations,
    lifecycle: SessionLifecycle,
    pace: Pace,
    spoilers: Logs,
    searches: Searches,
    files: SharedFiles,
    pack_logics: PackLogics,
    full_blocked: FullBlocked,
    watch_streams: &AppSettings.watch_streams/0
  ]

  @type t :: %__MODULE__{
          config: Config.t(),
          logins: LoginCheck.t(),
          context: Context.t() | nil,
          bridge_user_of: (String.t() -> User.t() | nil),
          end_login: (String.t() -> any()),
          rate_limits: GenServer.server(),
          sessions: Directory.t() | nil,
          game_server: GameServerClient.t() | nil,
          live_sessions: atom(),
          creations: GenServer.server(),
          lifecycle: GenServer.server(),
          pace: GenServer.server(),
          spoilers: atom(),
          searches: GenServer.server(),
          files: atom(),
          pack_logics: atom(),
          full_blocked: atom(),
          watch_streams: (-> non_neg_integer())
        }

  @doc """
  The site of `config` with the accounts' `context` (`nil`: no route that needs it is asked; a test) and the sessions
  of `sessions` (the database's by default: `Directory.stored/0`); the gateway's client of `config`.
  """
  @spec new(Config.t(), Context.t() | nil, Directory.t()) :: t()
  def new(%Config{} = config, context \\ nil, sessions \\ Directory.stored()) do
    site = %__MODULE__{
      config: config,
      logins: LoginCheck.of(config, sessions),
      context: context,
      sessions: sessions,
      game_server: GameServerClient.of(config)
    }

    if context, do: %{site | bridge_user_of: &BridgeKeys.user_of(context, &1)}, else: site
  end

  @doc false
  @spec nobody(String.t()) :: nil
  def nobody(_key), do: nil

  @doc "The request's site (put there by this plug, or by a test)."
  @spec of(Plug.Conn.t()) :: t()
  def of(%Plug.Conn{private: %{tracker_site: %__MODULE__{} = site}}), do: site

  @doc "The sessions of the request's site (the database's, `Directory.stored/0`, where it names none: a test's)."
  @spec sessions(Plug.Conn.t()) :: Directory.t()
  def sessions(conn) do
    case of(conn).sessions do
      %Directory{} = directory -> directory
      nil -> Directory.stored()
    end
  end

  @doc "The accounts' context of the request's site."
  @spec context(Plug.Conn.t()) :: Context.t()
  def context(conn) do
    case of(conn) do
      %__MODULE__{context: %Context{} = context} -> context
    end
  end

  @doc "What the sessions' administration of the request's site works with (`SessionAdmin`)."
  @spec admin(Plug.Conn.t()) :: SessionAdmin.t()
  def admin(conn) do
    case of(conn) do
      %__MODULE__{game_server: %GameServerClient{} = client} = site ->
        %SessionAdmin{
          config: site.config,
          client: client,
          sessions: site.live_sessions,
          creations: site.creations,
          forget_spoiler: &Logs.forget(site.spoilers, &1)
        }
    end
  end

  @impl Plug
  @spec init(term()) :: term()
  def init(options), do: options

  @impl Plug
  @spec call(Plug.Conn.t(), term()) :: Plug.Conn.t()
  def call(%Plug.Conn{private: %{tracker_site: %__MODULE__{}}} = conn, _options), do: conn

  def call(conn, _options) do
    endpoint = conn.private[:phoenix_endpoint] || Randogeddon.Tracker.Endpoint
    Plug.Conn.put_private(conn, :tracker_site, endpoint.config(:site))
  end
end
