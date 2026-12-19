defmodule Randogeddon.Umbrella.MixProject do
  @moduledoc false
  use Mix.Project

  # The project's version, for every app here (VERSION; the root build.gradle.kts has the same)
  @version "VERSION" |> Path.expand(__DIR__) |> File.read!() |> String.trim()

  def project do
    [
      apps_path: "apps",
      version: @version,
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      releases: releases(),
      dialyzer: dialyzer()
    ]
  end

  # The checks' tools, for the whole umbrella (run from here)
  defp deps do
    [
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false}
    ]
  end

  # The gateway as a release of its own (not in an image yet); the tracker will be a second one
  defp releases do
    [
      gateway: [
        applications: [gateway: :permanent],
        include_executables_for: [:unix]
      ]
    ]
  end

  # Every public function has its @spec (the user's condition for a language without static types): Dialyzer checks
  # them. The PLTs are kept in priv/plts (not committed)
  defp dialyzer do
    [
      plt_core_path: "priv/plts",
      plt_local_path: "priv/plts",
      plt_add_apps: [:ex_unit],
      flags: [:error_handling, :extra_return, :missing_return, :unmatched_returns]
    ]
  end
end
