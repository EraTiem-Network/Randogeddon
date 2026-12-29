defmodule Randogeddon.Gateway do
  @moduledoc """
  The gateway: the game host. Its settings (`Randogeddon.Gateway.Config`), its start, which waits for the database
  (`Randogeddon.Gateway.Starter`), then everything that runs (`Randogeddon.Gateway.Running`): the internal API for the
  tracker (`Randogeddon.Gateway.InternalApi`), the sessions with their game servers, and the game clients' entry to
  them (`Randogeddon.Gateway.Relay`).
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
