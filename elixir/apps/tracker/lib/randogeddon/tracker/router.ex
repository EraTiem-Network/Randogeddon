defmodule Randogeddon.Tracker.Router do
  @moduledoc """
  The tracker's routes: the health route, open for the container's healthcheck; the login, the sign-up and the password
  reset without a login (each behind its rate limit); under `/api` with a login (`LoginGuards`' `:require_login`) who is
  logged in, the own account and the admin panel's accounts (for Administrators whose login may act as one), with the
  panel's sessions, settings, apworlds, tracker packs and games' icons; the icons, the games' pages and the avatars; the
  sessions' list and a new session (its creator); the sessions being put together (who takes part); a session's
  management and its people (its Session-Managers), what blocks a check (its support too), its watchers and share link (its players, support and Session-Managers); a session's
  live state for its members (`LoginGuards`' `:session_member`), with its long lists by ranges, its slots' maps from the
  tracker packs, the connection with the slots' passwords, the slots' files and its spoiler log, and by its share link
  (behind the watch rate limits); its support's help (its support); Randogeddon Bridge's downloads and its routes with a
  key; and the web app at `/` (with `/next`, its address before 0.25.10, leading there): every path no other route
  answers.
  """

  use Phoenix.Router, helpers: false

  alias Randogeddon.Tracker.Health
  alias Randogeddon.Tracker.Web.AccountRoutes
  alias Randogeddon.Tracker.Web.AdminRoutes
  alias Randogeddon.Tracker.Web.AdminUserRoutes
  alias Randogeddon.Tracker.Web.AvailableByRoute
  alias Randogeddon.Tracker.Web.AvatarRoutes
  alias Randogeddon.Tracker.Web.BlockedRoutes
  alias Randogeddon.Tracker.Web.BridgeRoutes
  alias Randogeddon.Tracker.Web.CheatRoutes
  alias Randogeddon.Tracker.Web.ConnectionRoutes
  alias Randogeddon.Tracker.Web.DraftRoutes
  alias Randogeddon.Tracker.Web.GameIconRoutes
  alias Randogeddon.Tracker.Web.GamesRoutes
  alias Randogeddon.Tracker.Web.LiveRoutes
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.LoginRoutes
  alias Randogeddon.Tracker.Web.ManageRoutes
  alias Randogeddon.Tracker.Web.MeRoute
  alias Randogeddon.Tracker.Web.NewSessionRoutes
  alias Randogeddon.Tracker.Web.OwnHintRoutes
  alias Randogeddon.Tracker.Web.PackRoutes
  alias Randogeddon.Tracker.Web.PasswordResetRoutes
  alias Randogeddon.Tracker.Web.RangeRoutes
  alias Randogeddon.Tracker.Web.RateLimit
  alias Randogeddon.Tracker.Web.SessionRoleRoutes
  alias Randogeddon.Tracker.Web.SpoilerRoutes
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

  pipeline :watch_image_limit do
    plug RateLimit, :watch_image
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

  # A session's help: its support (and Administrators)
  pipeline :session_support do
    plug LoginGuards, {:session_role, ["support"]}
  end

  # What blocks a check: its Session-Managers and its support (and Administrators)
  pipeline :session_blocked do
    plug LoginGuards, {:session_role, ["manager", "support"]}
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
    delete "/invitations/:token", AccountRoutes, :decline_invitation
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

    # The avatars: one's own, and everyone's pictures
    post "/account/avatar", AvatarRoutes, :upload
    delete "/account/avatar", AvatarRoutes, :remove
    get "/avatars/:hash", AvatarRoutes, :image

    # The games' icons
    get "/gameicons", GameIconRoutes, :refs
    get "/gameicons/:hash", GameIconRoutes, :image

    get "/games", GamesRoutes, :index
    get "/games/guide", GamesRoutes, :guide
    get "/games/apworld", GamesRoutes, :apworld

    # The sessions one manages, and all one has a part in
    get "/manage", NewSessionRoutes, :manage
    get "/sessions", LiveRoutes, :list

    # A new session; someone without an account, to play in it: an invitation
    get "/sessions/new", NewSessionRoutes, :new
    get "/sessions/new/id", NewSessionRoutes, :id
    post "/sessions/new/inspect", NewSessionRoutes, :inspect
    post "/sessions/new/seed", NewSessionRoutes, :seed
    delete "/sessions/new/seed/:token", NewSessionRoutes, :drop_seed
    post "/sessions/new/invite", SessionRoleRoutes, :invite
    post "/sessions", NewSessionRoutes, :create

    # Its creation: how far, cancelled (or forgotten), its log
    get "/sessions/new/creation", NewSessionRoutes, :own_creation
    get "/sessions/new/creation/:id", NewSessionRoutes, :creation
    delete "/sessions/new/creation/:id", NewSessionRoutes, :cancel
    get "/sessions/new/creation/:id/log", NewSessionRoutes, :log
    get "/sessions/new/creation/:id/log.txt", NewSessionRoutes, :log_text
  end

  # The sessions being put together by their players
  scope "/api/drafts" do
    pipe_through :login

    get "/", DraftRoutes, :list
    post "/", DraftRoutes, :start
    get "/:id", DraftRoutes, :view
    put "/:id", DraftRoutes, :change
    delete "/:id", DraftRoutes, :delete
    put "/:id/settings", DraftRoutes, :settings
    get "/:id/choices", DraftRoutes, :choices
    post "/:id/people", DraftRoutes, :add_person
    put "/:id/people/:user", DraftRoutes, :change_person
    delete "/:id/people/:user", DraftRoutes, :remove_person
    post "/:id/slots", DraftRoutes, :add_slot
    put "/:id/slots/:slot", DraftRoutes, :change_slot
    delete "/:id/slots/:slot", DraftRoutes, :remove_slot
    post "/:id/generate", DraftRoutes, :generate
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
    delete "/:user/avatar", AdminUserRoutes, :remove_avatar
    post "/:user/avatar-block", AdminUserRoutes, :block_avatar
    delete "/:user/avatar-block", AdminUserRoutes, :unblock_avatar
    post "/:user/delete", AdminUserRoutes, :delete
  end

  # The rest of the admin panel: the sessions, what runs, the settings, the apworlds and the tracker packs
  scope "/api/admin" do
    pipe_through [:login, :administrator]

    get "/sessions", AdminRoutes, :sessions
    get "/versions", AdminRoutes, :versions
    get "/backup", AdminRoutes, :backup
    put "/sessions/:id/keep-running", AdminRoutes, :keep_running
    get "/settings", AdminRoutes, :settings
    put "/settings", AdminRoutes, :set_settings

    get "/apworlds", AdminRoutes, :apworlds
    post "/apworlds", AdminRoutes, :upload_apworlds
    post "/apworlds/try", AdminRoutes, :try_apworld
    post "/apworlds/remove", AdminRoutes, :remove_apworlds

    get "/trackerpacks", AdminRoutes, :packs
    post "/trackerpacks", AdminRoutes, :upload_pack
    put "/trackerpacks/:pack", AdminRoutes, :set_pack
    delete "/trackerpacks/:pack", AdminRoutes, :delete_pack

    put "/games/links", GamesRoutes, :set_links

    get "/gameicons", GameIconRoutes, :list
    post "/gameicons", GameIconRoutes, :upload
    post "/gameicons/remove", GameIconRoutes, :remove
  end

  # What blocks a check, or where an item still lies: under the management, for its support too
  scope "/api/sessions/:id/manage/blocked" do
    pipe_through [:login, :session_blocked]

    get "/", BlockedRoutes, :check
    get "/item", BlockedRoutes, :item
    get "/items", BlockedRoutes, :items
    delete "/", BlockedRoutes, :stop
  end

  # A session's management, for its Session-Managers
  scope "/api/sessions/:id/manage" do
    pipe_through [:login, :session_managers]

    get "/", ManageRoutes, :view
    delete "/", ManageRoutes, :delete
    post "/finish", ManageRoutes, :finish
    post "/finish/cancel", ManageRoutes, :cancel_finish
    post "/reopen", ManageRoutes, :reopen
    post "/keep", ManageRoutes, :keep
    put "/hint-picks", ManageRoutes, :hint_picks

    get "/spoiler-run", ManageRoutes, :spoiler_run
    post "/spoiler-run/retry", ManageRoutes, :retry_spoiler_run
    get "/spoiler-run/log", ManageRoutes, :spoiler_run_log
    get "/logic", ManageRoutes, :logic
    post "/logic/rebuild", ManageRoutes, :rebuild_logic
    get "/logic/log", ManageRoutes, :logic_log

    post "/slots/:slot", ManageRoutes, :slot
    post "/invite", ManageRoutes, :invite

    get "/minecraft", ManageRoutes, :minecraft
    get "/minecraft/log", ManageRoutes, :minecraft_log
    post "/minecraft/:slot/start", ManageRoutes, :start_minecraft
    post "/minecraft/:slot/stop", ManageRoutes, :stop_minecraft
    post "/minecraft/:slot/direct", ManageRoutes, :direct_minecraft

    # Cheats: logged with the admin's name, shown in the live feed
    get "/cheat", CheatRoutes, :cheats
    get "/cheat/names", CheatRoutes, :cheat_names
    post "/cheat", CheatRoutes, :cheat

    get "/server", ManageRoutes, :server
    post "/server/:action", ManageRoutes, :control
    post "/command", ManageRoutes, :command
    get "/stream", ManageRoutes, :stream
  end

  # A session's help: the cheats but for release and collect, and how its spoiler log is completed
  scope "/api/sessions/:id/support" do
    pipe_through [:login, :session_support]

    get "/", CheatRoutes, :help
    get "/names", CheatRoutes, :help_names
    post "/", CheatRoutes, :help_with
    get "/spoiler-run", CheatRoutes, :spoiler_run
    get "/spoiler-run/log", CheatRoutes, :spoiler_run_log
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

  # A session's live state, for its members: its summary (once and as a stream), a slot's details, its archive;
  # its spoiler log (before the finish only for who runs it)
  scope "/api/sessions/:id" do
    pipe_through [:login, :session_member]

    get "/state", LiveRoutes, :state
    get "/player/:slot", LiveRoutes, :player
    get "/stream", LiveRoutes, :stream
    get "/archive", LiveRoutes, :archive
    get "/replay", LiveRoutes, :replay

    # The long lists by ranges; which logic counts a slot's available checks
    get "/events", RangeRoutes, :events
    get "/player/:slot/checks", RangeRoutes, :checks
    get "/player/:slot/items", RangeRoutes, :items
    put "/player/:slot/available-by", AvailableByRoute, :choose

    # A player's own hints
    get "/hints", OwnHintRoutes, :view
    get "/hints/items", OwnHintRoutes, :items
    post "/hints", OwnHintRoutes, :pick

    # A slot's map from the tracker pack in use for its game, and the pack's own logic
    get "/player/:slot/pack", PackRoutes, :map
    get "/player/:slot/pack/logic", PackRoutes, :logic
    get "/player/:slot/pack/maps/:n", PackRoutes, :map_image
    get "/player/:slot/pack/items/:n", PackRoutes, :sheet

    # Where and with which passwords they connect, and the seed's files of their slots
    get "/connection", ConnectionRoutes, :connection
    get "/files", ConnectionRoutes, :files
    get "/files/:name", ConnectionRoutes, :file

    get "/spoiler", SpoilerRoutes, :playthrough
    get "/spoiler/settings", SpoilerRoutes, :settings
    get "/spoiler/placements", SpoilerRoutes, :placements
    get "/spoiler/paths", SpoilerRoutes, :paths
    get "/spoiler/log", SpoilerRoutes, :log
    get "/spoiler/search", SpoilerRoutes, :search
  end

  # A session by its share link, without a login: rate-limited
  scope "/api/watch/:token" do
    pipe_through :watch_limit

    get "/state", LiveRoutes, :watch_state
    get "/player/:slot", LiveRoutes, :watch_player
    get "/stream", LiveRoutes, :watch_stream
    get "/replay", LiveRoutes, :watch_replay

    get "/events", RangeRoutes, :watch_events
    get "/player/:slot/checks", RangeRoutes, :watch_checks
    get "/player/:slot/items", RangeRoutes, :watch_items
  end

  # Its players' avatars and its slots' pack maps: a page loads many at once, so by a limit of their own
  scope "/api/watch/:token" do
    pipe_through :watch_image_limit

    get "/avatars/:hash", AvatarRoutes, :watch_image
    get "/player/:slot/pack", PackRoutes, {:watch, :map}
    get "/player/:slot/pack/logic", PackRoutes, {:watch, :logic}
    get "/player/:slot/pack/maps/:n", PackRoutes, {:watch, :map_image}
    get "/player/:slot/pack/items/:n", PackRoutes, {:watch, :sheet}
  end

  # Randogeddon Bridge, outside /api (whose cookie login doesn't take a key)
  get "/downloads/bridge", BridgeRoutes, :downloads
  get "/downloads/bridge/SHA256SUMS", BridgeRoutes, :checksums
  get "/downloads/bridge/:file", BridgeRoutes, :file

  scope "/bridge" do
    pipe_through :bridge_key

    get "/info", BridgeRoutes, :info
    get "/me", MeRoute, :bridge_me
    # A key never acts as an Administrator: the sessions its user has a part in
    get "/sessions", LiveRoutes, :list
    delete "/key", BridgeRoutes, :logout_key
  end

  scope "/bridge/sessions/:id" do
    pipe_through [:bridge_key, :session_member]

    get "/connection", ConnectionRoutes, :connection
  end

  get "/next", WebApp, :old_next
  get "/next/*rest", WebApp, :old_next
  match :*, "/", WebApp, :serve
  match :*, "/*path", WebApp, :serve
end
