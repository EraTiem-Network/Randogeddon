defmodule Randogeddon.Umbrella.MixProject do
  @moduledoc false
  use Mix.Project

  # The project's version, for every app here (VERSION; the root build.gradle.kts has the same). Mix takes SemVer only:
  # a fourth part (a fix of a release, 0.26.2.1) goes into its build metadata (0.26.2+1); Randogeddon.Gateway.version/0
  # gives VERSION as it is written
  @version "VERSION"
           |> Path.expand(__DIR__)
           |> File.read!()
           |> String.trim()
           |> String.replace(~r/^(\d+\.\d+\.\d+)\.(\d+)(-[^+]*)?$/, "\\1\\3+\\2")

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

  # The gateway as a release of its own (`MIX_ENV=prod mix release gateway`: _build/prod/rel/gateway, which the image
  # copies to /app/gateway and starts as `bin/gateway start`), the tracker as a second one (`mix release tracker`,
  # _build/prod/rel/tracker; no image runs it yet: the tracker's image stays the Kotlin one until the switch). Their
  # bin/randogeddon (rel/tracker) runs the host's commands beside it, as the Kotlin program did. Their
  # environment (rel/env.sh.eex): no distribution, their temp under /tmp. The shared folders' helper and
  # randogeddon.lua are in the gateway app's priv/ (the compiler step writes the helper there), the schema's migrations
  # in the tracker app's (priv/repo/migrations, compiled when the tracker runs them)
  defp releases do
    [
      gateway: [
        applications: [core: :permanent, gateway: :permanent],
        include_executables_for: [:unix],
        strip_beams: true
      ],
      tracker: [
        applications: [core: :permanent, tracker: :permanent],
        include_executables_for: [:unix],
        overlays: ["rel/tracker"],
        strip_beams: true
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
