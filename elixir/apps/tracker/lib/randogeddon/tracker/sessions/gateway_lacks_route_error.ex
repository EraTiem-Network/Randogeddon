defmodule Randogeddon.Tracker.Sessions.GatewayLacksRouteError do
  @moduledoc """
  The gateway answered 404 for `path`, a route it should have: it is older than the tracker (or not the one deployed).
  A slot's PopTracker says so as `:gateway_unavailable` (`Randogeddon.Tracker.Sessions.PackLogics`).
  """

  defexception [:path]

  @type t :: %__MODULE__{path: String.t()}

  @impl true
  def message(%__MODULE__{path: path}), do: "The gateway has no #{path}: it is older than the tracker"
end
