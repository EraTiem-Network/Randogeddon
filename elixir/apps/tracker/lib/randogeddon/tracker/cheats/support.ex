defmodule Randogeddon.Tracker.Cheats.Support do
  @moduledoc """
  Support's help in a session (Support.kt): giving items, checking locations and free hints, even if the session has no
  cheat hints. Not release or collect, the game server or its console. Every action is logged with their name and
  shown in the live feed ("Bob (support) gave …").
  """

  alias Randogeddon.Tracker.Cheats.Cheating
  alias Randogeddon.Tracker.Cheats.CheatRequest
  alias Randogeddon.Tracker.Cheats.Offers
  alias Randogeddon.Tracker.Cheats.Picks
  alias Randogeddon.Tracker.Cheats.Source
  alias Randogeddon.Tracker.Sessions.SessionProblemError

  # What support may not do of the cheats
  @not_theirs [:release, :collect]

  @doc "The slots to help, as for the cheats; hints are always there."
  @spec view(Source.t(), String.t()) :: Offers.view()
  def view(source, id), do: %{Offers.view(source, id) | cheat_hints: true}

  @doc "Runs the cheat `request` in session `id` by the supporter `name`; 403, `SUPPORT_CANT`, for one not theirs."
  @spec run(Source.t(), String.t(), CheatRequest.t(), String.t()) :: :ok
  def run(_source, _id, %CheatRequest{action: action}, _name) when action in @not_theirs,
    do: SessionProblemError.raise!(403, :support_cant, action: Picks.name(action))

  def run(source, id, %CheatRequest{} = request, name),
    do: Cheating.run(source, id, request, %{name: name, role: "support"}, free_hints: true)
end
