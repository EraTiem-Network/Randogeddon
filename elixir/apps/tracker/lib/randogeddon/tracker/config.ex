defmodule Randogeddon.Tracker.Config do
  @moduledoc """
  The tracker's settings: every value of the Kotlin tracker's application.yaml, from the same environment variables
  with the same defaults (server/src/main/resources/application.yaml, read by `TrackerConfig.from` in
  TrackerConfig.kt), each cleaned and checked as it does it. A variable that is set counts, also when empty; else
  application.yaml's default.

  The secrets (`INTERNAL_TOKEN`, `TOTP_KEY`, `DB_PASSWORD`, `GATEWAY_DB_PASSWORD`, `MAIL_PASSWORD`,
  `OIDC_CLIENT_SECRET`, `OIDC_DELETION_TOKEN`) are never in `inspect`, so never in a log line or a crash report.
  """

  alias Randogeddon.Core.AddressRange
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.Parsing
  alias Randogeddon.Tracker.Config.Mail

  # application.yaml's defaults, by environment variable
  @defaults %{
    "PORT" => "8000",
    "TRACKER_TITLE" => "Randogeddon",
    "WEB_DIR" => "web/build",
    "BRIDGE_DIR" => "bridge/build/dist",
    "STATE_DIR" => "/state",
    "DATA_DIR" => "/data",
    "PUBLIC_ADDRESS" => "ws://localhost:38281/{id}",
    "SESSION_RETENTION_DAYS" => "90",
    "COOKIE_SECURE" => "true",
    "PUBLIC_URL" => "http://localhost:8000",
    "TRUSTED_PROXIES" => "",
    "TOTP_KEY" => "",
    "ADMIN_PASSWORD_LOGIN" => "false",
    "MAIL_HOST" => "",
    "MAIL_ADDRESS" => "",
    "MAIL_PORT" => "587",
    "MAIL_SECURITY" => "starttls",
    "MAIL_USER" => "",
    "MAIL_PASSWORD" => "",
    "MAIL_FROM" => "",
    "OIDC_ISSUER" => "",
    "OIDC_CLIENT_ID" => "",
    "OIDC_CLIENT_SECRET" => "",
    "OIDC_ADMIN_GROUP" => "randogeddon-administrators",
    "OIDC_DELETION_TOKEN" => "",
    "OIDC_ACCOUNT_URL" => "",
    "OIDC_NAME" => "Authentik",
    "GATEWAY_HOST" => "localhost",
    "GAME_SERVER_API" => "http://localhost:8001",
    "INTERNAL_TOKEN" => "",
    "DB_URL" => "jdbc:postgresql://localhost:5432/randogeddon",
    "DB_USER" => "randogeddon_tracker",
    "DB_PASSWORD" => "",
    "GATEWAY_DB_USER" => "randogeddon_gateway",
    "GATEWAY_DB_PASSWORD" => ""
  }

  # What a setting that is on unless switched off takes as off (TrackerConfig.kt's `flag`), and what one that is off
  # unless asked for takes as on (`optIn`)
  @off ["0", "false", "no", "off"]
  @on ["1", "true", "yes", "on"]

  defmodule Oidc do
    @moduledoc """
    The OpenID Connect provider (Authentik) Administrators log in through (TrackerConfig.kt's `OidcConfig`): its issuer
    (the discovery document at `<issuer>.well-known/openid-configuration`), this app's client, the group whose members
    are Administrators, the name on the login button, the token of its deletion webhook (empty: none) and where people
    change their account (`account/1`).
    """

    @derive {Inspect, except: [:client_secret, :deletion_token]}
    @enforce_keys [:issuer, :client_id, :client_secret]
    defstruct [
      :issuer,
      :client_id,
      :client_secret,
      admin_group: "randogeddon-administrators",
      name: "Authentik",
      deletion_token: "",
      account_url: ""
    ]

    @type t :: %__MODULE__{
            issuer: String.t(),
            client_id: String.t(),
            client_secret: String.t(),
            admin_group: String.t(),
            name: String.t(),
            deletion_token: String.t(),
            account_url: String.t()
          }

    @doc """
    The provider's page where people change their account: `OIDC_ACCOUNT_URL`, else Authentik's user settings beside
    the issuer (`https://auth.example.org/if/user/` for `https://auth.example.org/application/o/randogeddon/`).
    """
    @spec account(t()) :: String.t()
    def account(%__MODULE__{account_url: "", issuer: issuer}) do
      [before | _rest] = String.split(issuer, "/application/", parts: 2)
      String.trim_trailing(before, "/") <> "/if/user/"
    end

    def account(%__MODULE__{account_url: url}), do: url
  end

  @derive {Inspect, except: [:internal_token, :totp_key, :gateway_db_password]}
  @enforce_keys [
    :port,
    :title,
    :web_dir,
    :state_dir,
    :data_dir,
    :public_address,
    :gateway_host,
    :database,
    :game_server_api,
    :internal_token
  ]
  defstruct [
    :port,
    :title,
    :web_dir,
    :state_dir,
    :data_dir,
    :public_address,
    :gateway_host,
    :database,
    :game_server_api,
    :internal_token,
    session_retention_days: 90,
    cookie_secure: true,
    public_url: "http://localhost:8000",
    mail: %Mail{},
    totp_key: "",
    gateway_db_user: "randogeddon_gateway",
    gateway_db_password: "",
    oidc: nil,
    admin_password_login: false,
    bridge_dir: "bridge/build/dist",
    trusted_proxies: []
  ]

  @type t :: %__MODULE__{
          port: integer(),
          title: String.t(),
          web_dir: Path.t(),
          state_dir: Path.t(),
          data_dir: Path.t(),
          public_address: String.t(),
          gateway_host: String.t(),
          database: DatabaseConfig.t(),
          game_server_api: String.t(),
          internal_token: String.t(),
          session_retention_days: non_neg_integer(),
          cookie_secure: boolean(),
          public_url: String.t(),
          mail: Mail.t(),
          totp_key: String.t(),
          gateway_db_user: String.t(),
          gateway_db_password: String.t(),
          oidc: Oidc.t() | nil,
          admin_password_login: boolean(),
          bridge_dir: Path.t(),
          trusted_proxies: [AddressRange.t()]
        }

  @doc "Every environment variable read, with application.yaml's default (for the test that none is forgotten)."
  @spec defaults() :: %{optional(String.t()) => String.t()}
  def defaults, do: @defaults

  @doc """
  The settings from `env` (the process's environment), as `TrackerConfig.from` reads application.yaml. Why the start
  stops else: a number that isn't one where Kotlin's `toInt()` stops (`PORT`, `SESSION_RETENTION_DAYS`,
  `MAIL_PORT`), a trusted proxy that is no address, a `DB_URL` that can't be used.
  """
  @spec from_env(%{optional(String.t()) => String.t()}) :: {:ok, t()} | {:error, String.t()}
  def from_env(env \\ System.get_env()) do
    value = fn name -> Map.get(env, name, Map.fetch!(@defaults, name)) end
    database = %DatabaseConfig{url: value.("DB_URL"), user: value.("DB_USER"), password: value.("DB_PASSWORD")}

    with {:ok, port} <- Parsing.strict_int(value.("PORT"), "PORT"),
         {:ok, retention} <- Parsing.strict_int(value.("SESSION_RETENTION_DAYS"), "SESSION_RETENTION_DAYS"),
         {:ok, trusted_proxies} <- AddressRange.trusted_proxies(value.("TRUSTED_PROXIES")),
         {:ok, mail} <- mail(value),
         {:ok, _connect} <- DatabaseConfig.connect(database) do
      {:ok,
       %__MODULE__{
         port: port,
         title: value.("TRACKER_TITLE"),
         web_dir: value.("WEB_DIR"),
         state_dir: value.("STATE_DIR"),
         data_dir: value.("DATA_DIR"),
         public_address: value.("PUBLIC_ADDRESS"),
         gateway_host: value.("GATEWAY_HOST"),
         database: database,
         game_server_api: String.trim_trailing(value.("GAME_SERVER_API"), "/"),
         internal_token: value.("INTERNAL_TOKEN"),
         session_retention_days: max(retention, 0),
         cookie_secure: flag(value.("COOKIE_SECURE")),
         public_url: String.trim_trailing(value.("PUBLIC_URL"), "/"),
         bridge_dir: value.("BRIDGE_DIR"),
         trusted_proxies: trusted_proxies,
         totp_key: value.("TOTP_KEY"),
         admin_password_login: opt_in(value.("ADMIN_PASSWORD_LOGIN")),
         gateway_db_user: String.trim(value.("GATEWAY_DB_USER")),
         gateway_db_password: value.("GATEWAY_DB_PASSWORD"),
         mail: mail,
         oidc: oidc(value)
       }}
    end
  end

  @doc "Where the players of the session `id` connect (`PUBLIC_ADDRESS` with its `{id}`)."
  @spec address_of(t(), String.t()) :: String.t()
  def address_of(%__MODULE__{public_address: address}, id), do: String.replace(address, "{id}", id)

  @doc "How the mail server's connection is secured, by its name in any case; anything else: STARTTLS."
  @spec mail_security(String.t()) :: Mail.security()
  def mail_security(value) do
    case value |> String.trim() |> String.downcase() do
      "tls" -> :tls
      "none" -> :none
      _starttls_or_unknown -> :starttls
    end
  end

  # Without its own sender, the mails go out from the login's address
  defp mail(value) do
    with {:ok, port} <- Parsing.strict_int(value.("MAIL_PORT"), "MAIL_PORT") do
      user = value.("MAIL_USER")
      from = value.("MAIL_FROM")

      {:ok,
       %Mail{
         host: String.trim(value.("MAIL_HOST")),
         address: String.trim(value.("MAIL_ADDRESS")),
         port: port,
         security: mail_security(value.("MAIL_SECURITY")),
         user: user,
         password: value.("MAIL_PASSWORD"),
         from: if(String.trim(from) == "", do: user, else: from)
       }}
    end
  end

  # Single sign-on only with an issuer and a client
  defp oidc(value) do
    oidc = %Oidc{
      issuer: String.trim(value.("OIDC_ISSUER")),
      client_id: String.trim(value.("OIDC_CLIENT_ID")),
      client_secret: value.("OIDC_CLIENT_SECRET"),
      admin_group: String.trim(value.("OIDC_ADMIN_GROUP")),
      name: String.trim(value.("OIDC_NAME")),
      deletion_token: String.trim(value.("OIDC_DELETION_TOKEN")),
      account_url: String.trim(value.("OIDC_ACCOUNT_URL"))
    }

    if oidc.issuer != "" and oidc.client_id != "", do: oidc
  end

  defp flag(value), do: normalized(value) not in @off
  defp opt_in(value), do: normalized(value) in @on
  defp normalized(value), do: value |> String.trim() |> String.downcase()
end
