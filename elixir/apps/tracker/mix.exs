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
      elixirc_paths: ["lib"],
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

  # Phoenix without LiveView, HTML views or assets (it brings phoenix_pubsub for the streams of a later step), on
  # Bandit; the schema's migrations with Ecto's migrator (the core's Repo). The accounts: Argon2id for the passwords
  # (a C NIF), Req for the single sign-on provider, eqrcode for the QR code of two-factor login
  defp deps do
    [
      {:core, in_umbrella: true},
      {:phoenix, "~> 1.8"},
      {:bandit, "~> 1.16"},
      {:plug, "~> 1.20"},
      {:mime, "~> 2.0"},
      {:ecto, "~> 3.13"},
      {:ecto_sql, "~> 3.15"},
      {:postgrex, "~> 0.23"},
      {:db_connection, "~> 2.7"},
      {:argon2_elixir, "~> 4.1"},
      {:req, "~> 0.5"},
      {:eqrcode, "~> 0.2"}
    ]
  end
end
