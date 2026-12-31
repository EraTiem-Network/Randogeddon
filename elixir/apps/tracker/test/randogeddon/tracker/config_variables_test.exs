defmodule Randogeddon.Tracker.ConfigVariablesTest do
  # Every variable of the tracker's settings is read, with its default (the list here), and each one changes the
  # settings
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Config

  # The variables and their defaults, written out so none can be forgotten
  @variables %{
    "PORT" => "8000",
    "TRACKER_TITLE" => "Randogeddon",
    "WEB_DIR" => "web/build",
    "BRIDGE_DIR" => "bridge/build/dist",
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
    "MODERATOR_URL" => "http://localhost:8003",
    "MODERATOR_KEY" => "",
    "DB_URL" => "jdbc:postgresql://localhost:5432/randogeddon",
    "DB_USER" => "randogeddon_tracker",
    "DB_PASSWORD" => "",
    "GATEWAY_DB_USER" => "randogeddon_gateway",
    "GATEWAY_DB_PASSWORD" => ""
  }

  # A value of each that differs from its default (and is taken). The single sign-on's settings count only with an
  # issuer and a client: those two are given with each of them (`@with_oidc`)
  @other %{
    "PORT" => "9000",
    "TRACKER_TITLE" => "Meadow Games",
    "WEB_DIR" => "/app/web",
    "BRIDGE_DIR" => "/app/bridge",
    "PUBLIC_ADDRESS" => "{id}.randogeddon.example.org:443",
    "SESSION_RETENTION_DAYS" => "30",
    "COOKIE_SECURE" => "false",
    "PUBLIC_URL" => "https://randogeddon.example.org",
    "TRUSTED_PROXIES" => "172.16.0.0/12",
    "TOTP_KEY" => "a2V5",
    "ADMIN_PASSWORD_LOGIN" => "true",
    "MAIL_HOST" => "mail.example.org",
    "MAIL_ADDRESS" => "192.0.2.10",
    "MAIL_PORT" => "465",
    "MAIL_SECURITY" => "tls",
    "MAIL_USER" => "randogeddon@example.org",
    "MAIL_PASSWORD" => "mail-pw",
    "MAIL_FROM" => "noreply@example.org",
    "OIDC_ISSUER" => "https://auth.example.org/application/o/randogeddon/",
    "OIDC_CLIENT_ID" => "randogeddon",
    "OIDC_CLIENT_SECRET" => "client-secret",
    "OIDC_ADMIN_GROUP" => "admins",
    "OIDC_DELETION_TOKEN" => "deletion-token",
    "OIDC_ACCOUNT_URL" => "https://id.example.org/me",
    "OIDC_NAME" => "Meadow ID",
    "GATEWAY_HOST" => "gateway",
    "GAME_SERVER_API" => "http://gateway:8001",
    "INTERNAL_TOKEN" => "s3cret",
    "MODERATOR_URL" => "http://moderator:8003",
    "MODERATOR_KEY" => "moderator-key",
    "DB_URL" => "jdbc:postgresql://postgres:5432/randogeddon",
    "DB_USER" => "tracker",
    "DB_PASSWORD" => "pw",
    "GATEWAY_DB_USER" => "gw",
    "GATEWAY_DB_PASSWORD" => "gw-pw"
  }

  @with_oidc %{"OIDC_ISSUER" => "https://sso.example.org/application/o/rg/", "OIDC_CLIENT_ID" => "rg"}

  test "every variable is read, with its default" do
    assert Config.defaults() == @variables
    assert Map.keys(@other) == Map.keys(@variables)
  end

  test "each variable changes the settings" do
    for {name, value} <- @other do
      base = if String.starts_with?(name, "OIDC_"), do: @with_oidc, else: %{}
      {:ok, defaults} = Config.from_env(base)
      {:ok, changed} = Config.from_env(Map.put(base, name, value))
      assert changed != defaults, "#{name}=#{value} changed nothing"
    end
  end
end
