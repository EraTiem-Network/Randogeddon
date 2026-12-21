defmodule Randogeddon.Gateway.ConfigVariablesTest do
  # Every variable of the Kotlin gateway's application.yaml is read, with its default: the list here, application.yaml
  # itself where the checkout has it, and each variable changing the settings
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.Config

  @application_yaml Path.expand("../../../../../../gateway/src/main/resources/application.yaml", __DIR__)

  # application.yaml's variables and defaults, written out so none can be forgotten
  @variables %{
    "PORT" => "38281",
    "BASE_DOMAIN" => "",
    "TRUSTED_PROXIES" => "",
    "INTERNAL_PORT" => "8001",
    "INTERNAL_TOKEN" => "",
    "AP_ROOT" => "/opt/archipelago",
    "PYTHON" => "python",
    "DATA_DIR" => "/data",
    "CUSTOM_WORLDS" => "/custom_worlds",
    "AP_RUN_AS" => "",
    "GENERATION_MINUTES" => "60",
    "GENERATIONS_AT_ONCE" => "0",
    "MINECRAFT_API" => "",
    "MINECRAFT_TOKEN" => "",
    "MINECRAFT_EULA" => "false",
    "POPTRACKER" => "",
    "POPTRACKERS_AT_ONCE" => "8",
    "POPTRACKER_IDLE_MINUTES" => "10",
    "POPTRACKER_FPS" => "4",
    "POPTRACKER_PORT" => "0",
    "DB_URL" => "jdbc:postgresql://localhost:5432/randogeddon",
    "DB_USER" => "randogeddon_gateway",
    "DB_PASSWORD" => ""
  }

  # A value of each that differs from its default (and is taken)
  @other %{
    "PORT" => "40000",
    "BASE_DOMAIN" => "randogeddon.eratiem.net",
    "TRUSTED_PROXIES" => "10.0.0.0/8",
    "INTERNAL_PORT" => "9001",
    "INTERNAL_TOKEN" => "s3cret",
    "AP_ROOT" => "/ap",
    "PYTHON" => "python3",
    "DATA_DIR" => "/srv/data",
    "CUSTOM_WORLDS" => "/worlds",
    "AP_RUN_AS" => "archipelago",
    "GENERATION_MINUTES" => "90",
    "GENERATIONS_AT_ONCE" => "2",
    "MINECRAFT_API" => "http://minecraft:8002",
    "MINECRAFT_TOKEN" => "mc-token",
    "MINECRAFT_EULA" => "true",
    "POPTRACKER" => "/opt/poptracker/poptracker",
    "POPTRACKERS_AT_ONCE" => "3",
    "POPTRACKER_IDLE_MINUTES" => "5",
    "POPTRACKER_FPS" => "10",
    "POPTRACKER_PORT" => "38300",
    "DB_URL" => "jdbc:postgresql://postgres:5432/randogeddon",
    "DB_USER" => "gw",
    "DB_PASSWORD" => "pw"
  }

  test "every variable of application.yaml is read, with its default" do
    assert Config.defaults() == @variables
    assert Map.keys(@other) == Map.keys(@variables)
  end

  test "application.yaml has exactly these variables and defaults" do
    if File.regular?(@application_yaml) do
      read =
        ~r/"\$([A-Z_]+):([^"]*)"/
        |> Regex.scan(File.read!(@application_yaml), capture: :all_but_first)
        |> Map.new(fn [name, default] -> {name, default} end)

      assert read == @variables
    end
  end

  test "each variable changes the settings" do
    {:ok, defaults} = Config.from_env(%{}, 4)

    for {name, value} <- @other do
      {:ok, changed} = Config.from_env(%{name => value}, 4)
      assert changed != defaults, "#{name}=#{value} changed nothing"
    end
  end
end
