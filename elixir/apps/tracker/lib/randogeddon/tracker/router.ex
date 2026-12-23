defmodule Randogeddon.Tracker.Router do
  @moduledoc """
  The tracker's routes (Routings.kt): the health route, open for the container's healthcheck; the login, the sign-up
  and the password reset without a login (each behind its rate limit); under `/api` with a login
  (`LoginGuards`' `:require_login`) who is logged in, the own account and the admin panel's accounts (for
  Administrators whose login may act as one); a session's people (its Session-Managers), its watchers and share link
  (its players, support and Session-Managers), and someone invited for a new session; a session's live state for its
  members (`LoginGuards`' `:session_member`) and by its share link (behind the watch rate limit); Randogeddon Bridge's
  downloads and its routes with a key; and the web app at `/` (with `/next`, its address before 0.25.10, leading
  there): every path no other route answers. The rest of the sessions' routes and of the admin panel come with the
  later steps, before the web app.
  """

  use Phoenix.Router, helpers: false

  alias Randogeddon.Tracker.Health
  alias Randogeddon.Tracker.Web.AccountRoutes
  alias Randogeddon.Tracker.Web.AdminUserRoutes
  alias Randogeddon.Tracker.Web.BridgeRoutes
  alias Randogeddon.Tracker.Web.LiveRoutes
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.LoginRoutes
  alias Randogeddon.Tracker.Web.MeRoute
  alias Randogeddon.Tracker.Web.PasswordResetRoutes
  alias Randogeddon.Tracker.Web.RateLimit
  alias Randogeddon.Tracker.Web.SessionRoleRoutes
  alias Randogeddon.Tracker.Web.WatchRoutes
  alias Randogeddon.Tracker.WebApp

  pipeline :sso_limit do
    plug RateLimit, :sso
  end

  pipeline :login_limit do
    plug RateLimit, :login
  end

  pipeline :watch_limit do
    plug RateLimit, :watch
  end

  pipeline :login do
    plug LoginGuards, :require_login
  end

  pipeline :administrator do
    plug LoginGuards, :administrator
  end

  pipeline :bridge_key do
    plug LoginGuards, :bridge_key
  end

  # A session's people: its Session-Managers (and Administrators); its watchers and share link: its players, support
  # and Session-Managers (and Administrators)
  pipeline :session_managers do
    plug LoginGuards, {:session_role, ["manager"]}
  end

  pipeline :session_players do
    plug LoginGuards, {:session_role, ["player", "support", "manager"]}
  end

  # A session's live state: its players and those who see it (and Administrators)
  pipeline :session_member do
    plug LoginGuards, :session_member
  end

  get "/healthz", Health, :show

  # The provider's login: a rate limit of its own
  scope "/api/login" do
    pipe_through :sso_limit

    get "/options", LoginRoutes, :options
    get "/oidc", LoginRoutes, :oidc
    get "/oidc/callback", LoginRoutes, :oidc_callback
    post "/oidc/backchannel", LoginRoutes, :backchannel
    post "/oidc/deleted", LoginRoutes, :oidc_deleted
    post "/oidc/updated", LoginRoutes, :oidc_updated
  end

  # The login, the sign-up and a forgotten password: rate-limited, since a password, a code or a token could be
  # guessed there
  scope "/api" do
    pipe_through :login_limit

    post "/login/link", LoginRoutes, :link
    post "/login", LoginRoutes, :login
    post "/login/code", LoginRoutes, :code
    post "/login/setup", LoginRoutes, :setup
    post "/login/setup/confirm", LoginRoutes, :setup_confirm

    get "/invitations/:token", AccountRoutes, :invitation
    post "/signup", AccountRoutes, :signup
    post "/email/confirm", AccountRoutes, :confirm_email

    post "/login/forgot", PasswordResetRoutes, :forgot
    post "/login/forgot/send", PasswordResetRoutes, :send
    get "/login/reset/:token", PasswordResetRoutes, :view
    post "/login/reset", PasswordResetRoutes, :reset
  end

  post "/api/logout", LoginRoutes, :logout

  # With a login
  scope "/api" do
    pipe_through :login

    get "/me", MeRoute, :me

    get "/account/bridge-keys", AccountRoutes, :bridge_keys
    post "/account/bridge-keys", AccountRoutes, :make_bridge_key
    delete "/account/bridge-keys/:key", AccountRoutes, :end_bridge_key

    get "/account", AccountRoutes, :view
    put "/account/name", AccountRoutes, :name
    put "/account/password", AccountRoutes, :password
    post "/account/email", AccountRoutes, :email
    put "/account/language", AccountRoutes, :language
    put "/account/theme", AccountRoutes, :theme
    put "/account/time-zone", AccountRoutes, :time_zone
    put "/account/font", AccountRoutes, :font
    put "/account/auto-delete", AccountRoutes, :auto_delete

    # Someone without an account, to play in a new session: an invitation
    post "/sessions/new/invite", SessionRoleRoutes, :invite
  end

  # Two-factor login in the account: rate-limited, since each takes a code
  scope "/api/account/2fa" do
    pipe_through [:login, :login_limit]

    post "/setup", AccountRoutes, :two_factor_setup
    post "/enable", AccountRoutes, :two_factor_enable
    post "/disable", AccountRoutes, :two_factor_disable
    post "/codes", AccountRoutes, :recovery_codes
  end

  # The accounts in the admin panel
  scope "/api/admin/users" do
    pipe_through [:login, :administrator]

    get "/", AdminUserRoutes, :list
    post "/", AdminUserRoutes, :invite
    put "/:user/email", AdminUserRoutes, :email
    post "/:user/invite", AdminUserRoutes, :resend
    put "/:user/session-limit", AdminUserRoutes, :session_limit
    post "/:user/block", AdminUserRoutes, :block
    delete "/:user/block", AdminUserRoutes, :unblock
    post "/:user/delete", AdminUserRoutes, :delete
  end

  # A session's people, for its Session-Managers
  scope "/api/sessions/:id/people" do
    pipe_through [:login, :session_managers]

    get "/", SessionRoleRoutes, :list
    get "/choices", SessionRoleRoutes, :choices
    post "/", SessionRoleRoutes, :add
    put "/:user", SessionRoleRoutes, :change
    delete "/:user", SessionRoleRoutes, :remove
  end

  # A session's watchers and share link, for its players, support and Session-Managers
  scope "/api/sessions/:id" do
    pipe_through [:login, :session_players]

    get "/watchers", WatchRoutes, :watchers
    get "/watchers/choices", WatchRoutes, :watcher_choices
    post "/watchers", WatchRoutes, :add_watcher
    delete "/watchers/:user", WatchRoutes, :remove_watcher

    get "/share", WatchRoutes, :share
    post "/share", WatchRoutes, :make_share
    delete "/share", WatchRoutes, :end_share
  end

  # A session's live state, for its members: its summary (once and as a stream), a slot's details, its archive
  scope "/api/sessions/:id" do
    pipe_through [:login, :session_member]

    get "/state", LiveRoutes, :state
    get "/player/:slot", LiveRoutes, :player
    get "/stream", LiveRoutes, :stream
    get "/archive", LiveRoutes, :archive
  end

  # A session by its share link, without a login: rate-limited
  scope "/api/watch/:token" do
    pipe_through :watch_limit

    get "/state", LiveRoutes, :watch_state
    get "/player/:slot", LiveRoutes, :watch_player
    get "/stream", LiveRoutes, :watch_stream
  end

  # Randogeddon Bridge, outside /api (whose cookie login doesn't take a key)
  get "/downloads/bridge", BridgeRoutes, :downloads
  get "/downloads/bridge/SHA256SUMS", BridgeRoutes, :checksums
  get "/downloads/bridge/:file", BridgeRoutes, :file

  scope "/bridge" do
    pipe_through :bridge_key

    get "/me", MeRoute, :bridge_me
    delete "/key", BridgeRoutes, :logout_key
  end

  get "/next", WebApp, :old_next
  get "/next/*rest", WebApp, :old_next
  match :*, "/", WebApp, :serve
  match :*, "/*path", WebApp, :serve
end
