defmodule Randogeddon.Tracker.MixProject do
  @moduledoc false
  use Mix.Project

  # VERSION in SemVer for Mix (elixir/mix.exs): a fourth part as build metadata
  @version "../../VERSION"
           |> Path.expand(__DIR__)
           |> File.read!()
           |> String.trim()
           |> String.replace(~r/^(\d+\.\d+\.\d+)\.(\d+)(-[^+]*)?$/, "\\1\\3+\\2")

  def project do
    [
      app: :tracker,
      version: @version,
      build_path: "../../_build",
      config_path: "../../config/config.exs",
      deps_path: "../../deps",
      lockfile: "../../mix.lock",
      elixir: "~> 1.20",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      deps: deps()
    ]
  end

  def application do
    [
      mod: {Randogeddon.Tracker.Application, []},
      extra_applications: [:logger, :crypto, :public_key, :ssl]
    ]
  end

  # The tests' stand-ins (a MultiServer speaking WebSocket, the session state's fixtures) in test/support
  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  # Phoenix without LiveView, HTML views or assets (it brings phoenix_pubsub, the live sessions' streams'), on
  # Bandit; the schema's migrations with Ecto's migrator (the core's Repo). The accounts: Argon2id for the passwords
  # (a C NIF), Req for the single sign-on provider, eqrcode for the QR code of two-factor login. The tracker's own
  # connection to a game server: a WebSocket client (Mint, as the gateway's); its tests' stand-in MultiServer on
  # Bandit with WebSockAdapter (both already in the lock, through the gateway and Phoenix)
  defp deps do
    [
      {:core, in_umbrella: true},
      {:phoenix, "~> 1.8"},
      {:phoenix_pubsub, "~> 2.1"},
      {:bandit, "~> 1.16"},
      {:plug, "~> 1.20"},
      {:mime, "~> 2.0"},
      {:ecto, "~> 3.13"},
      {:ecto_sql, "~> 3.15"},
      {:postgrex, "~> 0.23"},
      {:db_connection, "~> 2.7"},
      {:argon2_elixir, "~> 4.1"},
      {:req, "~> 0.5"},
      {:eqrcode, "~> 0.2"},
      {:mint_web_socket, "~> 1.0"},
      {:websock_adapter, "~> 0.7"}
    ]
  end
end
