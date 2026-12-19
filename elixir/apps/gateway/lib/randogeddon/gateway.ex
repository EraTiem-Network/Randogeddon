defmodule Randogeddon.Gateway do
  @moduledoc """
  The gateway, rewritten in Elixir (Phase 26), beside the Kotlin gateway in gateway/ until a later version switches the
  image. So far its foundation: the settings (`Randogeddon.Gateway.Config`), the database waited for at the start
  (`Randogeddon.Gateway.Starter`), the Administrators' settings cached (`Randogeddon.Gateway.Settings`) and the internal
  API's frame (`Randogeddon.Gateway.InternalApi`).
  """

  # elixir/VERSION as it is written (Mix's own version is its SemVer form: elixir/mix.exs)
  @version_file Path.expand("../../../../VERSION", __DIR__)
  @external_resource @version_file
  @version @version_file |> File.read!() |> String.trim()

  @doc """
  This build's version (the panel shows it), as the Kotlin gateway's `RandogeddonVersion.VERSION`: the image that runs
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
