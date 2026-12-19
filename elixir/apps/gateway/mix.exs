defmodule Randogeddon.Gateway.MixProject do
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
      app: :gateway,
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
      mod: {Randogeddon.Gateway.Application, []},
      extra_applications: [:logger]
    ]
  end

  defp deps do
    [
      {:core, in_umbrella: true},
      {:bandit, "~> 1.16"},
      {:plug, "~> 1.20"},
      {:plug_crypto, "~> 2.1"}
    ]
  end
end
