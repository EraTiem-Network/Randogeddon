defmodule Randogeddon.Tracker.Sessions.SessionRuns do
  @moduledoc """
  What the gateway runs for a session beside its game server (SpoilerRuns.kt, LogicRuns.kt, MinecraftRuns.kt), for its
  Session-Managers and Administrators: its spoiler log completed after its seed (its level, the run going now or why it
  stopped, tried again), its logic, which counts the available checks (its state, built again), and its Minecraft Dig
  slots' hosted servers (started and stopped by hand; they also start when a player joins through the bridge and sleep
  without players); each with its log. A session there isn't is `NO_SESSION` (404).
  """

  alias Randogeddon.Core.Models.LogicProgress
  alias Randogeddon.Core.Models.LogLines
  alias Randogeddon.Core.Models.MinecraftLogs
  alias Randogeddon.Core.Models.MinecraftServers
  alias Randogeddon.Core.Models.SpoilerProgress
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.SessionAdmin

  @doc "How session `id`'s spoiler log is completed, as the gateway said at its last look; `nil`: nothing to say."
  @spec spoiler(SessionAdmin.t(), String.t()) :: SpoilerProgress.t() | nil
  def spoiler(admin, id) do
    case live(admin, id).server do
      %{spoiler: spoiler} -> spoiler
      _none -> nil
    end
  end

  @doc "That run's log lines after `since`."
  @spec spoiler_log(SessionAdmin.t(), String.t(), integer()) :: LogLines.t()
  def spoiler_log(admin, id, since),
    do: admin.client |> GameServerClient.spoiler_run_log(live(admin, id).id, since) |> lines(since)

  @doc "A stopped run is tried again (after a new version of the gateway or of an APWorld's fix)."
  @spec retry_spoiler(SessionAdmin.t(), String.t()) :: :ok
  def retry_spoiler(admin, id) do
    _again = GameServerClient.retry_spoiler_run(admin.client, live(admin, id).id)
    :ok
  end

  @doc "Session `id`'s logic, as the gateway said at its last look; `nil`: none."
  @spec logic(SessionAdmin.t(), String.t()) :: LogicProgress.t() | nil
  def logic(admin, id), do: LiveSession.logic(live(admin, id))

  @doc "Its logic's log lines after `since`."
  @spec logic_log(SessionAdmin.t(), String.t(), integer()) :: LogLines.t()
  def logic_log(admin, id, since),
    do: admin.client |> GameServerClient.logic_log(live(admin, id).id, since) |> lines(since)

  @doc "Its logic built again from the start; `false`: it can have none. Its new state is read at once."
  @spec rebuild_logic(SessionAdmin.t(), String.t()) :: boolean()
  def rebuild_logic(admin, id) do
    built = GameServerClient.rebuild_logic(admin.client, live(admin, id).id)
    :ok = if built, do: LiveSessions.refresh(admin.sessions), else: :ok
    built
  end

  @doc "Session `id`'s Minecraft Dig slots' hosted servers."
  @spec minecraft(SessionAdmin.t(), String.t()) :: MinecraftServers.t()
  def minecraft(admin, id), do: GameServerClient.minecraft(admin.client, live(admin, id).id)

  @doc "Starts its slot `slot`'s server; `nil`, or why it can't start (the EULA, no room for another server)."
  @spec start_minecraft(SessionAdmin.t(), String.t(), String.t()) :: String.t() | nil
  def start_minecraft(admin, id, slot), do: GameServerClient.start_minecraft(admin.client, live(admin, id).id, slot)

  @doc "Stops its slot `slot`'s server; `false`: it has none."
  @spec stop_minecraft(SessionAdmin.t(), String.t(), String.t()) :: boolean()
  def stop_minecraft(admin, id, slot), do: GameServerClient.stop_minecraft(admin.client, live(admin, id).id, slot)

  @doc "Its servers' log lines after `since`, by slot."
  @spec minecraft_log(SessionAdmin.t(), String.t(), integer()) :: MinecraftLogs.t()
  def minecraft_log(admin, id, since), do: GameServerClient.minecraft_log(admin.client, live(admin, id).id, since)

  defp live(admin, id), do: LiveSessions.require!(admin.sessions, id)

  # A log there isn't has no lines
  defp lines(nil, since), do: %{lines: [], last: since}
  defp lines(lines, _since), do: lines
end
