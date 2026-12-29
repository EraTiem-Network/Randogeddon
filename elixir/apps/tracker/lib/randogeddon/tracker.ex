defmodule Randogeddon.Tracker do
  @moduledoc """
  The tracker: logins, the API, the dashboard's live data, the web app's files and the host's commands
  (`Randogeddon.Tracker.Cli`). Its settings (`Randogeddon.Tracker.Config`), its start, which waits for the database and
  migrates its schema (`Randogeddon.Tracker.Starter`, `Randogeddon.Tracker.Migrations`), and the HTTP endpoint
  (`Randogeddon.Tracker.Endpoint`).
  """

  # elixir/VERSION as it is written (Mix's own version is its SemVer form: elixir/mix.exs)
  @version_file Path.expand("../../../../VERSION", __DIR__)
  @external_resource @version_file
  @version @version_file |> File.read!() |> String.trim()

  @doc """
  This build's version (the panel shows it): the image that runs it sets `RANDOGEDDON_VERSION`; without it
  (a checkout, the tests) elixir/VERSION as it is written.
  """
  @spec version() :: String.t()
  def version do
    case "RANDOGEDDON_VERSION" |> System.get_env("") |> String.trim() do
      "" -> @version
      version -> version
    end
  end
end
