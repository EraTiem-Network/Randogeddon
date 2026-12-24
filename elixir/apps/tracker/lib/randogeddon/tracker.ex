defmodule Randogeddon.Tracker do
  @moduledoc """
  The tracker, rewritten in Elixir (Phase 26), beside the Kotlin tracker in server/ until a later version switches the
  image (live keeps the Kotlin one until then). So far its foundation (0.26.14): the settings
  (`Randogeddon.Tracker.Config`), the database waited for and its schema migrated at the start
  (`Randogeddon.Tracker.Starter`, `Randogeddon.Tracker.Migrations`), and the HTTP endpoint
  (`Randogeddon.Tracker.Endpoint`) with the health route and the web app's files.

  Its later steps, one version each: accounts and login; admin and sessions with the gateway's client; the live
  state; spoilers, packs, logic, Blocked; the remaining routes and the CLI; the switch.
  """

  # elixir/VERSION as it is written (Mix's own version is its SemVer form: elixir/mix.exs)
  @version_file Path.expand("../../../../VERSION", __DIR__)
  @external_resource @version_file
  @version @version_file |> File.read!() |> String.trim()

  @doc """
  This build's version (the panel shows it), as the Kotlin tracker's `RandogeddonVersion.VERSION`: the image that runs
  it sets `RANDOGEDDON_VERSION`; without it (a checkout, the tests) elixir/VERSION as it is written.
  """
  @spec version() :: String.t()
  def version do
    case "RANDOGEDDON_VERSION" |> System.get_env("") |> String.trim() do
      "" -> @version
      version -> version
    end
  end
end
