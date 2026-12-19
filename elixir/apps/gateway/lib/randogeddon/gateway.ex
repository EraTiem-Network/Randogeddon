defmodule Randogeddon.Gateway do
  @moduledoc """
  The gateway, rewritten in Elixir (Phase 26), beside the Kotlin gateway in gateway/ until a later version switches the
  image. So far its foundation: the settings (`Randogeddon.Gateway.Config`), the database waited for at the start
  (`Randogeddon.Gateway.Starter`), the Administrators' settings cached (`Randogeddon.Gateway.Settings`) and the internal
  API's frame (`Randogeddon.Gateway.InternalApi`).
  """

  @doc """
  This build's version (the panel shows it), as the Kotlin gateway's `RandogeddonVersion.VERSION`: the image that runs
  it sets `RANDOGEDDON_VERSION`; without it (a checkout, the tests) the application's own (elixir/VERSION).
  """
  @spec version() :: String.t()
  def version do
    case "RANDOGEDDON_VERSION" |> System.get_env("") |> String.trim() do
      "" -> :gateway |> Application.spec(:vsn) |> to_string()
      version -> version
    end
  end
end
