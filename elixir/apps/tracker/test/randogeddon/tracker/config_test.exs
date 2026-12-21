defmodule Randogeddon.Tracker.ConfigTest do
  # The settings as application.yaml and TrackerConfig.kt read them: the defaults, the environment, the checks
  use ExUnit.Case, async: true

  alias Randogeddon.Core.AddressRange
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Config.Mail
  alias Randogeddon.Tracker.Config.Oidc

  defp config!(env) do
    {:ok, config} = Config.from_env(env)
    config
  end

  test "the defaults are application.yaml's" do
    config = config!(%{})
    assert {config.port, config.title} == {8000, "Randogeddon"}
    assert {config.web_dir, config.bridge_dir} == {"web/build", "bridge/build/dist"}
    assert {config.state_dir, config.data_dir} == {"/state", "/data"}
    assert config.public_address == "ws://localhost:38281/{id}"
    assert {config.session_retention_days, config.cookie_secure, config.admin_password_login} == {90, true, false}
    assert {config.public_url, config.trusted_proxies, config.totp_key} == {"http://localhost:8000", [], ""}
    assert {config.gateway_host, config.game_server_api} == {"localhost", "http://localhost:8001"}
    assert config.internal_token == ""

    assert config.database == %DatabaseConfig{
             url: "jdbc:postgresql://localhost:5432/randogeddon",
             user: "randogeddon_tracker",
             password: ""
           }

    assert {config.gateway_db_user, config.gateway_db_password} == {"randogeddon_gateway", ""}

    assert config.mail == %Mail{
             host: "",
             address: "",
             port: 587,
             security: :starttls,
             user: "",
             password: "",
             from: ""
           }

    # Without an issuer and a client: no single sign-on
    assert config.oidc == nil
  end

  test "the environment, and how each value is cleaned" do
    config =
      config!(%{
        "PORT" => "9000",
        "TRACKER_TITLE" => " Meadow Games ",
        "WEB_DIR" => "/app/web",
        "BRIDGE_DIR" => "/app/bridge",
        "STATE_DIR" => "/srv/state",
        "DATA_DIR" => "/srv/data",
        "PUBLIC_ADDRESS" => "{id}.randogeddon.example.org:443",
        "SESSION_RETENTION_DAYS" => "-5",
        "COOKIE_SECURE" => " Off ",
        "PUBLIC_URL" => "https://randogeddon.example.org//",
        "TRUSTED_PROXIES" => "172.16.0.0/12, 10.0.0.5",
        "TOTP_KEY" => "a2V5",
        "ADMIN_PASSWORD_LOGIN" => " YES ",
        "GATEWAY_HOST" => "gateway",
        "GAME_SERVER_API" => "http://gateway:8001/",
        "INTERNAL_TOKEN" => "s3cret",
        "DB_URL" => "jdbc:postgresql://postgres:5432/randogeddon",
        "DB_USER" => "tracker",
        "DB_PASSWORD" => "pw",
        "GATEWAY_DB_USER" => " gw ",
        "GATEWAY_DB_PASSWORD" => "gw-pw"
      })

    # The title and the folders as they are
    assert {config.port, config.title} == {9000, " Meadow Games "}
    assert {config.web_dir, config.bridge_dir} == {"/app/web", "/app/bridge"}
    assert {config.state_dir, config.data_dir} == {"/srv/state", "/srv/data"}
    assert Config.address_of(config, "brave-otter") == "brave-otter.randogeddon.example.org:443"
    # At least 0 days; off by any of 0, false, no, off; on only by 1, true, yes, on
    assert {config.session_retention_days, config.cookie_secure, config.admin_password_login} == {0, false, true}
    assert config.public_url == "https://randogeddon.example.org"
    assert config.trusted_proxies == Enum.map(["172.16.0.0/12", "10.0.0.5"], &AddressRange.parse/1)
    assert {config.gateway_host, config.game_server_api} == {"gateway", "http://gateway:8001"}
    assert {config.internal_token, config.totp_key} == {"s3cret", "a2V5"}
    assert config.database.url == "jdbc:postgresql://postgres:5432/randogeddon"
    assert {config.database.user, config.database.password} == {"tracker", "pw"}
    assert {config.gateway_db_user, config.gateway_db_password} == {"gw", "gw-pw"}
  end

  test "what switches on and off" do
    for value <- ["0", "false", "no", "off", " FALSE "] do
      refute config!(%{"COOKIE_SECURE" => value}).cookie_secure, value
    end

    # Anything else is on: only an explicit no switches the secure cookie off
    for value <- ["", "true", "1", "maybe"] do
      assert config!(%{"COOKIE_SECURE" => value}).cookie_secure, value
    end

    for value <- ["1", "true", "yes", "on", " On "] do
      assert config!(%{"ADMIN_PASSWORD_LOGIN" => value}).admin_password_login, value
    end

    # Anything else is off: the Administrators' password login only when asked for
    for value <- ["", "0", "false", "maybe"] do
      refute config!(%{"ADMIN_PASSWORD_LOGIN" => value}).admin_password_login, value
    end
  end

  test "the mail server" do
    mail =
      config!(%{
        "MAIL_HOST" => " mail.example.org ",
        "MAIL_ADDRESS" => " 192.0.2.10 ",
        "MAIL_PORT" => "465",
        "MAIL_SECURITY" => " TLS ",
        "MAIL_USER" => "randogeddon@example.org",
        "MAIL_PASSWORD" => "mail-pw",
        "MAIL_FROM" => "Randogeddon <noreply@example.org>"
      }).mail

    assert mail == %Mail{
             host: "mail.example.org",
             address: "192.0.2.10",
             port: 465,
             security: :tls,
             user: "randogeddon@example.org",
             password: "mail-pw",
             from: "Randogeddon <noreply@example.org>"
           }

    # Without a sender of its own: the login's address
    assert config!(%{"MAIL_USER" => "me@example.org", "MAIL_FROM" => "  "}).mail.from == "me@example.org"
    securities = Enum.map(["starttls", "None", "tls", "ssl", ""], &Config.mail_security/1)
    assert securities == [:starttls, :none, :tls, :starttls, :starttls]
  end

  test "single sign-on only with an issuer and a client" do
    issuer = "https://auth.example.org/application/o/randogeddon/"
    assert config!(%{"OIDC_ISSUER" => issuer}).oidc == nil
    assert config!(%{"OIDC_CLIENT_ID" => "randogeddon"}).oidc == nil
    assert config!(%{"OIDC_ISSUER" => " ", "OIDC_CLIENT_ID" => "randogeddon"}).oidc == nil

    oidc =
      config!(%{
        "OIDC_ISSUER" => " #{issuer} ",
        "OIDC_CLIENT_ID" => " randogeddon ",
        "OIDC_CLIENT_SECRET" => " client-secret ",
        "OIDC_ADMIN_GROUP" => " admins ",
        "OIDC_NAME" => " Meadow ID ",
        "OIDC_DELETION_TOKEN" => " deletion-token ",
        "OIDC_ACCOUNT_URL" => " "
      }).oidc

    assert oidc == %Oidc{
             issuer: issuer,
             client_id: "randogeddon",
             client_secret: " client-secret ",
             admin_group: "admins",
             name: "Meadow ID",
             deletion_token: "deletion-token",
             account_url: ""
           }

    # Authentik's user settings beside the issuer, unless the account's page is set
    assert Oidc.account(oidc) == "https://auth.example.org/if/user/"
    assert Oidc.account(%{oidc | account_url: "https://id.example.org/me"}) == "https://id.example.org/me"
    assert Oidc.account(%{oidc | issuer: "https://id.example.org/"}) == "https://id.example.org/if/user/"
  end

  test "a required number that isn't one stops the start" do
    for name <- ["PORT", "SESSION_RETENTION_DAYS", "MAIL_PORT"] do
      assert Config.from_env(%{name => "eighty"}) == {:error, ~s(#{name}: "eighty" is not a number)}
    end

    assert {:error, "PORT: " <> _} = Config.from_env(%{"PORT" => " 8000"})
  end

  test "a trusted proxy that is no address stops the start" do
    assert Config.from_env(%{"TRUSTED_PROXIES" => "10.0.0.1, proxy.example"}) ==
             {:error, "TRUSTED_PROXIES: proxy.example is neither an address nor a CIDR range"}
  end

  test "a database URL that can't be used stops the start" do
    assert {:error, "DB_URL: more than one host isn't supported"} =
             Config.from_env(%{"DB_URL" => "jdbc:postgresql://a:5432,b:5432/rg"})
  end

  test "the secrets are never in inspect" do
    config =
      config!(%{
        "INTERNAL_TOKEN" => "internal-secret",
        "TOTP_KEY" => "totp-secret",
        "DB_PASSWORD" => "db-secret",
        "GATEWAY_DB_PASSWORD" => "gateway-secret",
        "MAIL_PASSWORD" => "mail-secret",
        "OIDC_ISSUER" => "https://auth.example.org/application/o/randogeddon/",
        "OIDC_CLIENT_ID" => "randogeddon",
        "OIDC_CLIENT_SECRET" => "client-secret",
        "OIDC_DELETION_TOKEN" => "deletion-secret"
      })

    text = inspect(config, limit: :infinity, printable_limit: :infinity)

    for secret <- ~w(internal-secret totp-secret db-secret gateway-secret mail-secret client-secret deletion-secret) do
      refute text =~ secret
    end

    assert text =~ "randogeddon_tracker"
    assert text =~ "auth.example.org"
  end
end
