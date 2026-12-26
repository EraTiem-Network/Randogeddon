defmodule Randogeddon.Tracker.Sessions.GatewayLacksRouteError do
  @moduledoc """
  The gateway answered 404 for `path`, a route it should have (GameServerClient.kt's `GatewayLacksRoute`): it is older
  than the tracker (or not the one deployed). Those who ask for such a route say so in their own way: a slot's
  PopTracker as `:gateway_unavailable` (`Randogeddon.Tracker.Sessions.PackLogics`), the games' icons with both versions
  (`Randogeddon.Tracker.Web.GameIconRoutes`).
  """

  defexception [:path]

  @type t :: %__MODULE__{path: String.t()}

  @impl true
  def message(%__MODULE__{path: path}), do: "The gateway has no #{path}: it is older than the tracker"
end
