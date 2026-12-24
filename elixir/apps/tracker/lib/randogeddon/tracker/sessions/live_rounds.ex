defmodule Randogeddon.Tracker.Sessions.LiveRounds do
  @moduledoc """
  The live sessions' background rounds (LiveSessions.kt's `askLogic`, `handOutKeys`, `askPackLogic`, `keep`,
  `keepWhenDue`), each run by `Randogeddon.Tracker.Sessions.LiveSessions` in a process of its own, over every session
  it knows; what goes wrong with one session is logged and the round goes on with the next.

    * The logic (`logic_round/4`): each running session's logic is asked about the slots whose items or checks
      changed (every slot when another key was found), with the keys found, while it runs and the tracker is
      connected; after each build every slot anew. Then the Lockageddon keys due are handed out (`/send_location`).
    * The pack's own logic (`pack_round/1`): each slot whose game has a tracker pack in use and that has checks left,
      one after another, while the session isn't finished, its tracker is connected and its game server awake; its
      last known items where a running PopTracker reported some. A gateway without a PopTracker: every pack count is
      dropped, and nothing more is asked for a minute.
    * The dashboards (`keep_round/3`): one is kept when its tracker's connection ended, or at most every 5 min while
      it is connected and something changed; only once the tracker has been connected, never over an archive.

  Not here: a full Blocked check's lookup holding the logic's round back (the Blocked check's routes, a later step).
  """

  require Logger

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.AvailableRequest
  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Tracker.Live.TrackerService
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.LiveViews
  alias Randogeddon.Tracker.Sessions.PackFiles
  alias Randogeddon.Tracker.Sessions.SummaryJson
  alias Randogeddon.Tracker.State.Kept
  alias Randogeddon.Tracker.State.Logic
  alias Randogeddon.Tracker.State.Model
  alias Randogeddon.Tracker.State.Output
  alias Randogeddon.Tracker.State.PackCount
  alias Randogeddon.Tracker.State.Queries
  alias Randogeddon.Tracker.State.Rounds
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.State.ViewJson

  @keep_every 5 * 60_000

  @typedoc "When each session's logic was last seen built, by session."
  @type logic_since :: %{optional(String.t()) => integer() | nil}

  @typedoc "Each session's keeper: whether it was connected, the version kept last and when (epoch ms)."
  @type keepers :: %{optional(String.t()) => {boolean(), integer() | nil, integer()}}

  # ------------------------------------------------------------------------------------------------------ the logic

  @doc "One round of the logic's questions and the keys handed out, for every session in `lives`."
  @spec logic_round(atom(), [LiveSession.t()], GameServerClient.t(), logic_since()) :: logic_since()
  def logic_round(sessions, lives, client, since) do
    Enum.reduce(lives, since, fn live, since ->
      since = guarded("ask #{live.id}'s logic", since, fn -> ask_logic(sessions, live, client, since) end)
      guarded("hand out #{live.id}'s keys", :ok, fn -> hand_out_keys(sessions, live, client) end)
      since
    end)
  end

  @doc """
  Asks session `live`'s logic about the slots whose items or checks changed, while it runs and its tracker is
  connected; what it was asked last is forgotten after each build of it (`since`, by session).
  """
  @spec ask_logic(atom(), LiveSession.t(), GameServerClient.t(), logic_since()) :: logic_since()
  def ask_logic(sessions, %LiveSession{id: id} = live, client, since) do
    pid = tracker(sessions, id)
    logic = LiveSession.logic(live)

    if askable?(pid, logic, live), do: ask(pid, id, client, logic.since, since), else: since
  end

  # Its logic runs, it isn't finished, and its tracker is connected (only then does it know what they received)
  defp askable?(nil, _logic, _live), do: false
  defp askable?(_pid, nil, _live), do: false

  defp askable?(pid, logic, live),
    do: logic.status == :running and not LiveSession.finished?(live) and TrackerService.read(pid, & &1.connected)

  defp ask(pid, id, client, built, since) do
    :ok = if Map.get(since, id) != built, do: TrackerService.update(pid, &Logic.forget_available_asks/1), else: :ok
    # The keys found with the slots they were counted for, and the slots' maps (once per build): read together
    {asks, locks, maps} = TrackerService.read(pid, &asked/1)
    :ok = if asks != [] or maps != [], do: available(pid, id, client, {asks, locks, maps}), else: :ok
    Map.put(since, id, built)
  end

  defp asked(s), do: {Logic.available_asks(s), Logic.locks_found(s), Logic.maps_wanted(s)}

  defp available(pid, id, client, {asks, locks, maps}) do
    case GameServerClient.available(client, id, %AvailableRequest{slots: asks, maps: maps, locks: locks}) do
      nil -> :ok
      answer -> TrackerService.update(pid, &Logic.on_available(&1, asks, answer, maps, locks))
    end
  end

  @doc """
  Has session `live`'s game server check the key locations of the keys its Lockageddon slot received, once each,
  while its tracker is connected (`Rounds.hand_out/3`).
  """
  @spec hand_out_keys(atom(), LiveSession.t(), GameServerClient.t()) :: :ok
  def hand_out_keys(sessions, %LiveSession{id: id} = live, client) do
    pid = tracker(sessions, id)

    if pid != nil and not LiveSession.finished?(live) and TrackerService.read(pid, & &1.connected) do
      due = TrackerService.read(pid, &Queries.handouts_due/1)

      Rounds.hand_out(due, &GameServerClient.command(client, id, &1), fn location ->
        Logger.info("#{id}: handed out the item of key location #{location}")
        TrackerService.handed_out(pid, location)
      end)
    else
      :ok
    end
  end

  # ---------------------------------------------------------------------------------------------- the pack's logic

  @doc """
  One round of the pack's own logic for every session (`{sessions, lives, client, packs' root, files read}`): the
  files read now, and whether the gateway said it has no PopTracker.
  """
  @spec pack_round({atom(), [LiveSession.t()], GameServerClient.t(), Path.t(), PackFiles.read()}) ::
          {PackFiles.read(), boolean()}
  def pack_round({sessions, lives, client, root, files}) do
    {packs, files} = PackFiles.in_use(root, files)

    answered =
      Enum.all?(lives, fn live ->
        guarded("ask #{live.id}'s pack logic", true, fn -> ask_pack_logic(sessions, live, client, packs) end)
      end)

    :ok = if answered, do: :ok, else: drop_every_pack(sessions, lives)
    {files, not answered}
  end

  defp drop_every_pack(sessions, lives) do
    _ =
      for %LiveSession{id: id} <- lives, pid <- [tracker(sessions, id)], pid != nil do
        guarded("drop #{id}'s packs", :ok, fn -> TrackerService.update(pid, &Logic.drop_packs_other_than(&1, [])) end)
      end

    :ok
  end

  @doc """
  Asks the pack's own logic about each of session `live`'s slots whose game has a pack in use (`packs`, by game) and
  that has checks left (`Rounds.pack_asks/5`); a slot whose game has no pack in use any more loses its pack count and
  its last known items. `false`: the gateway has no PopTracker (every pack count of it is dropped).
  """
  @spec ask_pack_logic(atom(), LiveSession.t(), GameServerClient.t(), %{optional(String.t()) => map()}) :: boolean()
  def ask_pack_logic(sessions, %LiveSession{id: id} = live, client, packs) do
    case tracker(sessions, id) do
      nil -> true
      pid -> ask_packs(pid, live, client, packs)
    end
  end

  defp ask_packs(pid, live, client, packs) do
    games = Map.keys(packs)
    ids = Map.new(packs, fn {game, pack} -> {game, pack.id} end)
    :ok = TrackerService.update(pid, &dropped(&1, games, ids))
    {connected, open} = TrackerService.read(pid, &{&1.connected, Logic.open_checks(&1)})
    asks = Rounds.pack_asks(LiveSession.finished?(live), LiveSession.asleep?(live), connected, open, games)

    if asks == %{} do
      :ok = TrackerService.update(pid, &Logic.pack_not_live/1)
      true
    else
      Enum.all?(asks, fn {slot, {game, checks}} ->
        ask_slot(pid, live.id, client, slot, {Map.fetch!(packs, game), checks})
      end)
    end
  end

  # A slot whose game has another pack in use now (or none) loses its pack count and its last known items
  defp dropped(s, games, ids), do: s |> Logic.drop_packs_other_than(games) |> Logic.drop_pack_items_other_than(ids)

  # One slot's report: its last known items where the gateway answered, its count; `false`: no PopTracker
  defp ask_slot(pid, id, client, slot, {pack, checks}) do
    report = pop_report(client, id, slot)

    :ok =
      if report.status == :gateway_unavailable,
        do: :ok,
        else: TrackerService.update(pid, &Logic.on_pack_items(&1, slot, report))

    if report.status == :no_poptracker do
      :ok = TrackerService.update(pid, &Logic.drop_packs_other_than(&1, []))
      false
    else
      :ok = TrackerService.update(pid, &Logic.on_pack_count(&1, slot, PackCount.of(report, pack, checks)))
      true
    end
  end

  defp pop_report(client, id, slot) do
    GameServerClient.pop_tracker(client, id, slot, true)
  rescue
    _unavailable -> %PopTrackerReport{status: :gateway_unavailable}
  end

  # --------------------------------------------------------------------------------------------------- dashboards

  @doc """
  One round of the dashboards kept, for every session in `lives` (each one's keeper before, `keepers`): the keepers
  now, and the dashboards kept (by session) for while each one's tracker isn't connected.
  """
  @spec keep_round(atom(), [LiveSession.t()], keepers()) :: {keepers(), [{String.t(), map()}]}
  def keep_round(sessions, lives, keepers) do
    now = System.system_time(:millisecond)

    Enum.reduce(lives, {%{}, []}, fn %LiveSession{id: id} = live, acc ->
      keeper = Map.get(keepers, id, {false, nil, 0})
      add_step(acc, id, guarded("keep #{id}'s dashboard", nil, fn -> keeper_step(sessions, live, keeper, now) end))
    end)
  end

  defp add_step(acc, _id, nil), do: acc
  defp add_step({next, kept}, id, {keeper, nil}), do: {Map.put(next, id, keeper), kept}
  defp add_step({next, kept}, id, {keeper, snapshot}), do: {Map.put(next, id, keeper), [{id, snapshot} | kept]}

  defp keeper_step(sessions, live, {was_connected, kept_version, kept_at}, now) do
    case tracker(sessions, live.id) do
      nil ->
        nil

      pid ->
        {connected, version} = TrackerService.read(pid, &{&1.connected, &1.version})
        due = connected and version != kept_version and now - kept_at >= @keep_every

        if (was_connected and not connected) or due,
          do: {{connected, version, now}, keep(sessions, live, pid, now)},
          else: {{connected, kept_version, kept_at}, nil}
    end
  end

  @doc "Every dashboard of `lives` kept (the tracker stops)."
  @spec keep_all(atom(), [LiveSession.t()]) :: :ok
  def keep_all(sessions, lives) do
    now = System.system_time(:millisecond)

    _ =
      for %LiveSession{id: id} = live <- lives, pid <- [tracker(sessions, id)], pid != nil do
        guarded("keep #{id}'s dashboard", nil, fn -> keep(sessions, live, pid, now) end)
      end

    :ok
  end

  @doc """
  Keeps what session `live`'s dashboard shows now in the database (`save_live`), for while its tracker isn't
  connected: only once the tracker has been, not over its archive; its pack counts as the last known, with the state
  its events made up to the last one heard. The dashboard kept; `nil`: none.
  """
  @spec keep(atom(), LiveSession.t(), pid(), integer()) :: map() | nil
  def keep(sessions, %LiveSession{id: id} = live, pid, now) do
    snapshots = LiveSessions.settings(sessions).snapshots

    if snapshots != nil and not LiveSession.finished?(live) and LiveViews.status(sessions, id).connected_once do
      summary = sessions |> LiveViews.build(live) |> SummaryJson.with_pack_not_live()
      details = pid |> TrackerService.read(&details/1) |> Enum.map(&SummaryJson.with_pack_not_live/1)
      snapshot = SummaryJson.archived(summary, details, nil)
      {state, until} = TrackerService.read(pid, &{Kept.kept_json(&1), &1.server_cursor})
      _saved = snapshots.save_live(id, now, ApiJson.encode(snapshot), state, until)
      snapshot
    end
  end

  @doc "Every slot's details, as the tracker knows them (LiveSession's `details`; the lock slot isn't one)."
  @spec details(SessionState.t()) :: [SummaryJson.object()]
  def details(s) do
    Enum.flat_map(SessionState.players(s), fn player ->
      case not Model.lock_game?(player.game) and Output.player_detail(s, player.slot) do
        false -> []
        nil -> []
        detail -> [ViewJson.player_detail(detail)]
      end
    end)
  end

  # ------------------------------------------------------------------------------------------------------- helpers

  defp tracker(sessions, id), do: LiveSessions.settings(sessions).trackers.whereis(id)

  # `fun`'s result; `fallback` where it raised or a process it asked went (logged)
  defp guarded(what, fallback, fun) do
    fun.()
  rescue
    problem ->
      Logger.debug("Could not #{what}: #{Exception.message(problem)}")
      fallback
  catch
    :exit, reason ->
      Logger.debug("Could not #{what}: #{inspect(reason)}")
      fallback
  end
end
