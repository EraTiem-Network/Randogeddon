defmodule Randogeddon.Core.MixProject do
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
      app: :core,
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

  # What the gateway and (later) the tracker share: no processes of its own, each program starts what it needs
  def application do
    [extra_applications: [:logger, :crypto, :public_key, :ssl]]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp deps do
    [
      {:ecto, "~> 3.13"},
      {:ecto_sql, "~> 3.15"},
      {:postgrex, "~> 0.23"},
      {:db_connection, "~> 2.7"}
    ]
  end
end
