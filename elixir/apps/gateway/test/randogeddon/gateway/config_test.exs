defmodule Randogeddon.Gateway.ConfigTest do
  # The settings as application.yaml and Application.kt read them: the defaults, the environment, the checks
  use ExUnit.Case, async: true

  alias Randogeddon.Core.AddressRange
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Gateway.Config

  defp config!(env, cores \\ 4) do
    {:ok, config} = Config.from_env(env, cores)
    config
  end

  test "the defaults are application.yaml's" do
    config = config!(%{})
    assert {config.port, config.base_domain, config.internal_port, config.internal_token} == {38_281, "", 8001, ""}
    assert config.trusted_proxies == []

    assert config.database == %DatabaseConfig{
             url: "jdbc:postgresql://localhost:5432/randogeddon",
             user: "randogeddon_gateway",
             password: ""
           }

    server = config.game_server

    assert {server.ap_root, server.python, server.data_dir, server.custom_worlds} ==
             {"/opt/archipelago", "python", "/data", "/custom_worlds"}

    assert {server.run_as, Config.process_user(server)} == {"", nil}
    assert {server.generation_minutes, server.generations_at_once} == {60, 3}
    assert {server.minecraft_api, server.minecraft_token, server.minecraft_eula} == {"", "", false}
    pop = server.pop_tracker
    assert {pop.binary, pop.at_once, pop.idle_millis, pop.fps, pop.port} == {"", 8, 600_000, 4, 0}
    assert config.notes == []
  end

  test "the environment, and how each value is cleaned" do
    config =
      config!(%{
        "PORT" => "40000",
        "BASE_DOMAIN" => " .randogeddon.eratiem.net. ",
        "TRUSTED_PROXIES" => "10.0.0.0/8, fd00::/8,203.0.113.7",
        "INTERNAL_PORT" => "9001",
        "INTERNAL_TOKEN" => "s3cret",
        "AP_ROOT" => "/ap",
        "AP_RUN_AS" => " archipelago ",
        "GENERATION_MINUTES" => "90",
        "GENERATIONS_AT_ONCE" => "40",
        "MINECRAFT_API" => " http://minecraft:8002// ",
        "MINECRAFT_TOKEN" => " mc-token ",
        "MINECRAFT_EULA" => " TRUE ",
        "POPTRACKER" => " /opt/poptracker/poptracker ",
        "POPTRACKERS_AT_ONCE" => "0",
        "POPTRACKER_IDLE_MINUTES" => "-3",
        "POPTRACKER_FPS" => "99",
        "POPTRACKER_PORT" => "70000",
        "DB_URL" => "jdbc:postgresql://postgres:5432/randogeddon",
        "DB_USER" => "gw",
        "DB_PASSWORD" => "pw"
      })

    assert {config.port, config.base_domain, config.internal_port} == {40_000, "randogeddon.eratiem.net", 9001}

    assert config.trusted_proxies ==
             Enum.map(["10.0.0.0/8", "fd00::/8", "203.0.113.7"], &AddressRange.parse/1)

    server = config.game_server
    assert {server.ap_root, Config.process_user(server), server.generation_minutes} == {"/ap", "archipelago", 90}
    # At most 32 at once
    assert server.generations_at_once == 32
    assert {server.minecraft_api, server.minecraft_token} == {"http://minecraft:8002", "mc-token"}
    assert server.minecraft_eula
    pop = server.pop_tracker
    # Each kept to its range: at least one, at least a minute, 1 to 30 frames, a port
    assert {pop.binary, pop.at_once, pop.idle_millis, pop.fps, pop.port} ==
             {"/opt/poptracker/poptracker", 1, 60_000, 30, 65_535}
  end

  test "unreadable optional numbers take their defaults" do
    server =
      config!(
        %{
          "GENERATIONS_AT_ONCE" => "many",
          "POPTRACKERS_AT_ONCE" => "x",
          "POPTRACKER_IDLE_MINUTES" => "",
          "POPTRACKER_FPS" => "4.5",
          "POPTRACKER_PORT" => " 1"
        },
        1
      ).game_server

    assert server.generations_at_once == 1
    pop = server.pop_tracker
    assert {pop.at_once, pop.idle_millis, pop.fps, pop.port} == {8, 600_000, 4, 0}
  end

  test "a required number that isn't one stops the start" do
    for name <- ["PORT", "INTERNAL_PORT", "GENERATION_MINUTES"] do
      assert Config.from_env(%{name => "eighty"}, 4) == {:error, ~s(#{name}: "eighty" is not a number)}
    end

    assert {:error, "PORT: " <> _} = Config.from_env(%{"PORT" => " 38281"}, 4)
  end

  test "a trusted proxy that is no address stops the start" do
    assert Config.from_env(%{"TRUSTED_PROXIES" => "10.0.0.1, proxy.example"}, 4) ==
             {:error, "TRUSTED_PROXIES: proxy.example is neither an address nor a CIDR range"}
  end

  test "a database URL that can't be used stops the start" do
    assert {:error, "DB_URL: more than one host isn't supported"} =
             Config.from_env(%{"DB_URL" => "jdbc:postgresql://a:5432,b:5432/rg"}, 4)
  end

  test "the minecraft token is never the internal one" do
    config = config!(%{"INTERNAL_TOKEN" => "same", "MINECRAFT_TOKEN" => " same "})
    assert config.game_server.minecraft_token == ""
    assert [{:warning, "MINECRAFT_TOKEN is ignored: it is INTERNAL_TOKEN" <> _}] = config.notes
    assert config!(%{"INTERNAL_TOKEN" => "one", "MINECRAFT_TOKEN" => "two"}).notes == []
  end

  test "how many generations at once" do
    assert Config.generations_at_once(0, 8) == 7
    assert Config.generations_at_once(0, 1) == 1
    assert Config.generations_at_once(-2, 3) == 2
    assert Config.generations_at_once(5, 1) == 5
    assert Config.generations_at_once(100, 1) == 32
  end

  test "what the start says about the settings" do
    quiet = config!(%{"INTERNAL_TOKEN" => "t", "AP_RUN_AS" => "archipelago"})
    assert Config.start_notes(quiet, %{}) == [{:info, "Archipelago's processes run as archipelago, not as the gateway"}]
    # A blank one is none
    assert Config.start_notes(quiet, %{"AP_ADMIN_PASSWORD" => " "}) == Config.start_notes(quiet, %{})

    loud =
      config!(%{
        "INTERNAL_TOKEN" => "  ",
        "DB_URL" => "jdbc:postgresql://db/rg?reWriteBatchedInserts=true&sslmode=prefer"
      })

    warnings = for {:warning, message} <- Config.start_notes(loud, %{"AP_ADMIN_PASSWORD" => "x"}), do: message

    assert warnings == [
             "AP_ADMIN_PASSWORD is ignored: `!admin` is gone, a game server's console is the admin panel's",
             "Archipelago's processes run as the gateway's own user (no AP_RUN_AS): they could read its secrets",
             "No INTERNAL_TOKEN: the admin panel can't control the game servers",
             "DB_URL: left out (not taken here): reWriteBatchedInserts",
             "DB_URL: sslmode=prefer connects without TLS here (no fall back); require: with TLS"
           ]
  end

  test "the secrets are never in inspect" do
    config =
      config!(%{"INTERNAL_TOKEN" => "internal-secret", "DB_PASSWORD" => "db-secret", "MINECRAFT_TOKEN" => "mc-secret"})

    text = inspect(config, limit: :infinity, printable_limit: :infinity)

    for secret <- ["internal-secret", "db-secret", "mc-secret"] do
      refute text =~ secret
    end

    assert text =~ "randogeddon_gateway"
  end
end
