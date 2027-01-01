defmodule Randogeddon.Gateway.PopTrackerReports do
  @moduledoc """
  What a slot's PopTracker reports, for the tracker (`GET /internal/sessions/{id}/poptracker/ {slot}`): it is started
  where none runs (`Randogeddon.Gateway.PopTrackers.view/4`), on the copy of the pack in use for the slot's game
  (`Randogeddon.Gateway.TrackerPacks.run_copy/3`, in `copies`), for the slot's name in its session's room.json, only
  while the session's game server runs: one asleep, stopped or starting stays so, and no PopTracker runs for it. Nor
  does one for a pack whose variant doesn't follow Archipelago: it would never connect.

  **Seams**: `session` (a session's ID to its room (`Randogeddon.Gateway.RoomJson`) and whether its game server runs
  with a port, `t:session/0`; `nil`: no such session), given by the gateway's sessions; `trackers`,
  `packs` (the gateway's `Randogeddon.Gateway.PopTrackers` and `Randogeddon.Gateway.TrackerPacks`) and `copies`, all
  required.
  """

  require Logger

  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Gateway.PopTrackers
  alias Randogeddon.Gateway.RoomJson
  alias Randogeddon.Gateway.TrackerPacks

  @typedoc "A session as a report needs it: its room, and whether its game server runs (and has its port)."
  @type session :: %{room: RoomJson.t(), running: boolean()}

  @type option ::
          {:session, (String.t() -> session() | nil)}
          | {:trackers, GenServer.server()}
          | {:packs, GenServer.server()}
          | {:copies, Path.t()}

  @doc """
  Session `id`'s slot `slot` (its number); `nil`: no such session, or no player's slot of that number. `background`:
  the tracker's own regular question, nobody looking (`PopTrackers.view/4` says what it may start).
  """
  @spec report([option()], String.t(), integer(), boolean()) :: PopTrackerReport.t() | nil
  def report(opts, id, slot, background \\ false) do
    with %{room: room} = session <- Keyword.fetch!(opts, :session).(id),
         {%RoomJson.Slot{} = room_slot, _room} <- RoomJson.slot(room, slot) do
      slot_report(opts, id, slot, session, room_slot, background)
    else
      _none -> nil
    end
  end

  defp slot_report(opts, id, slot, session, room_slot, background) do
    trackers = Keyword.fetch!(opts, :trackers)
    packs = Keyword.fetch!(opts, :packs)

    if PopTrackers.enabled?(trackers) do
      case in_use(packs, room_slot.game) do
        nil -> %PopTrackerReport{status: :no_pack}
        %{autotracking: false} = pack -> %PopTrackerReport{status: :no_autotracking, pack: pack.id}
        pack when not session.running -> %PopTrackerReport{status: :server_not_running, pack: pack.id}
        pack -> started(opts, trackers, packs, pack, {id, slot, room_slot.name}, background)
      end
    else
      %PopTrackerReport{status: :no_poptracker}
    end
  end

  defp in_use(packs, game) do
    TrackerPacks.in_use(packs, game)
  rescue
    _error -> nil
  catch
    :exit, _reason -> nil
  end

  defp started(opts, trackers, packs, pack, {id, slot, name}, background) do
    case TrackerPacks.run_copy(packs, pack, Keyword.fetch!(opts, :copies)) do
      {:ok, copy} ->
        launch = %{session: id, slot: name, pack: pack.id, copy: copy, variant: pack.variant, stamp: pack.stamp}
        view = PopTrackers.view(trackers, "#{id}/#{slot}", launch, background)
        of_view(view)

      {:error, why} ->
        Logger.warning("PopTracker's copy of tracker pack #{pack.id} couldn't be written: #{why}")
        %PopTrackerReport{status: :failed, pack: pack.id}
    end
  end

  # What it reported, while it runs only
  defp of_view(%{status: :running, state: state} = view) when state != nil do
    %PopTrackerReport{
      status: :running,
      pack: view.pack,
      sections: state.sections,
      tabs: state.tabs,
      reported_at: positive(state.updated),
      items: state.items,
      items_at: positive(state.items_at)
    }
  end

  defp of_view(view), do: %PopTrackerReport{status: view.status, pack: view.pack}

  defp positive(at) when at > 0, do: at
  defp positive(_at), do: nil
end
