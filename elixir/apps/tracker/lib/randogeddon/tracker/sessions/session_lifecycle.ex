defmodule Randogeddon.Tracker.Sessions.SessionLifecycle do
  @moduledoc """
  Finishing and reopening sessions (SessionLifecycle.kt). A session finishes by itself 2 minutes after every slot is
  done (the panel shows the countdown and can cancel it), or by hand. Finishing freezes what the dashboard shows (the
  archive), stops its tracker and its game server; the gateway then refuses to serve the seed. A finished session that
  wasn't completed (100 %) can be reopened within 14 days, while a game server is free.

  One process does it, one step after another (Kotlin's mutex): its watching, a look at every running session every
  2 s, and what the panel asks (`finish_now/3`, `cancel/3`, `reopen/3`); a refused step is raised where it was asked.

  Options: `sessions` (the live sessions' name), `config`, `game_server` (the gateway's client, `config`'s by default),
  `name`, `every_ms` (2000; 0: only when told, `look/2`: a test's).
  """

  use GenServer

  require Logger

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Stores.SessionFinish
  alias Randogeddon.Core.Stores.SessionFinish.FinishState
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Sessions.Archives
  alias Randogeddon.Tracker.Sessions.FinalArchive
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.GameServerLimit
  alias Randogeddon.Tracker.Sessions.LiveRounds
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.LiveViews
  alias Randogeddon.Tracker.Sessions.PastSessions
  alias Randogeddon.Tracker.Sessions.SessionLimit
  alias Randogeddon.Tracker.Sessions.SessionLimit.Standing
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Sessions.SessionStatus
  alias Randogeddon.Tracker.State.Logic
  alias Randogeddon.Tracker.State.Queries

  # How long after every slot is done the session finishes by itself
  @finish_delay_s 120
  @every_ms 2000
  # Longer than all a step asks of the gateway and the live sessions
  @call_ms 300_000

  @typedoc "What the finishing watch does at a look."
  @type step :: :none | :arm | :disarm | :finish

  @doc "Starts it (see the options above)."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    # Between its rounds it gives back the memory a round took
    options = [name: Keyword.get(opts, :name, __MODULE__), hibernate_after: 1_000]
    GenServer.start_link(__MODULE__, opts, options)
  end

  @doc "Finishes session `id` now (`admin` did); 409 if it is finished already."
  @spec finish_now(GenServer.server(), String.t(), String.t()) :: :ok
  def finish_now(server \\ __MODULE__, id, admin), do: ask(server, {:finish_now, id, admin})

  @doc "Stops the countdown of session `id`; it starts again only after a slot wasn't done for a while."
  @spec cancel(GenServer.server(), String.t(), String.t()) :: :ok
  def cancel(server \\ __MODULE__, id, admin), do: ask(server, {:cancel, id, admin})

  @doc """
  Reopens a finished session: the game server starts on it again (if one is free), and so does its tracker. It runs
  again then and counts towards its creator's limit, who may not be at it (unless `by` acts as an Administrator; a
  session whose creator isn't known or is gone counts for nobody).
  """
  @spec reopen(GenServer.server(), String.t(), User.t()) :: :ok
  def reopen(server \\ __MODULE__, id, %User{} = by), do: ask(server, {:reopen, id, by})

  @doc "Looks at every running session now, as of `now` (a test's)."
  @spec look(GenServer.server(), DateTime.t()) :: :ok
  def look(server \\ __MODULE__, now), do: ask(server, {:look, now})

  defp ask(server, request) do
    case GenServer.call(server, request, @call_ms) do
      :ok -> :ok
      {:raised, problem} -> raise problem
    end
  end

  @doc """
  `done`: every slot is at its goal or released. The countdown starts when that happens (unless an admin cancelled it
  while it stayed so: `cancelled`), stops when it no longer is, and finishes the session when it runs out (`due_at`).
  """
  @spec finish_step(boolean(), NaiveDateTime.t() | nil, boolean(), NaiveDateTime.t()) :: step()
  def finish_step(false, due_at, _cancelled, _now), do: if(due_at, do: :disarm, else: :none)
  def finish_step(true, nil, cancelled, _now), do: if(cancelled, do: :none, else: :arm)
  def finish_step(true, due_at, _cancelled, now), do: if(NaiveDateTime.before?(now, due_at), do: :none, else: :finish)

  @doc """
  Who of a finished session's people (`part`) loses their invitation: the `invited` ones (not signed up yet) that no
  running session still has (`elsewhere`).
  """
  @spec invitations_to_cancel([String.t()], [String.t()], [String.t()]) :: [String.t()]
  def invitations_to_cancel(part, elsewhere, invited),
    do: part |> Enum.uniq() |> Enum.filter(&(&1 not in elsewhere and &1 in invited))

  # ------------------------------------------------------------------------------------------------- the process

  @impl GenServer
  @spec init(keyword()) :: {:ok, map()}
  def init(opts) do
    %Config{} = config = Keyword.fetch!(opts, :config)

    state = %{
      sessions: Keyword.get(opts, :sessions, LiveSessions),
      game_server: Keyword.get_lazy(opts, :game_server, fn -> GameServerClient.of(config) end),
      every_ms: Keyword.get(opts, :every_ms, @every_ms),
      # The sessions whose countdown an admin cancelled, while every slot stays done
      cancelled: []
    }

    _ = if state.every_ms > 0, do: Process.send_after(self(), :look, 0)
    {:ok, state}
  end

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()}
  def handle_info(:look, state) do
    state = look_at_all(state, DateTime.utc_now())
    _ = Process.send_after(self(), :look, state.every_ms)
    {:noreply, state}
  end

  def handle_info(_message, state), do: {:noreply, state}

  # A refused step is the asker's to hear of, not this process's end
  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, :ok | {:raised, Exception.t()}, map()}
  def handle_call(request, _from, state) do
    {:reply, :ok, handle(request, state)}
  rescue
    problem -> {:reply, {:raised, problem}, state}
  catch
    :exit, reason -> {:reply, {:raised, RuntimeError.exception("A process went: #{inspect(reason)}")}, state}
  end

  defp handle({:look, now}, state), do: look_at_all(state, now)

  defp handle({:finish_now, id, admin}, state) do
    live = LiveSessions.require!(state.sessions, id)

    case SessionFinish.of(live.record.seed_name) do
      %FinishState{finished_at: at} when at != nil -> SessionProblemError.raise!(409, :already_finished, id: id)
      _running -> finish(state, live, admin, DateTime.utc_now())
    end

    :ok = LiveSessions.refresh(state.sessions)
    state
  end

  defp handle({:cancel, id, admin}, state) do
    live = LiveSessions.require!(state.sessions, id)
    :ok = SessionFinish.set_due(live.record.seed_name, nil)
    :ok = LiveSessions.refresh(state.sessions)
    Logger.info("#{admin} cancelled the finishing of #{id}")
    cancelled(state, id)
  end

  defp handle({:reopen, id, by}, state) do
    live = LiveSessions.require!(state.sessions, id)
    :ok = creator_may!(live.setup && live.setup.created_by, by)
    finished_at = reopenable!(state, live)
    :ok = GameServerLimit.check(state.game_server, id)
    :ok = started_again(state, live, finished_at)
    :ok = Archives.forget(archives(state), id)
    :ok = LiveSessions.refresh(state.sessions)
    Logger.info("#{by.name} reopened session #{id}")
    # Every slot may still be done: no new countdown until one isn't
    cancelled(state, id)
  end

  defp cancelled(state, id), do: %{state | cancelled: Enum.uniq([id | state.cancelled])}
  defp archives(state), do: LiveSessions.settings(state.sessions).archives

  # ------------------------------------------------------------------------------------------------ the watching

  defp look_at_all(state, now) do
    lives = state.sessions |> LiveSessions.all() |> Enum.reject(&LiveSession.finished?/1)
    ids = Enum.map(lives, & &1.id)
    Enum.reduce(lives, %{state | cancelled: Enum.filter(state.cancelled, &(&1 in ids))}, &looked_at(&2, &1, now))
  end

  defp looked_at(state, live, now) do
    look_at(state, live, now)
  rescue
    problem ->
      Logger.warning("Finishing check of #{live.id} failed: #{Exception.message(problem)}")
      state
  catch
    :exit, reason ->
      Logger.warning("Finishing check of #{live.id} failed: #{inspect(reason)}")
      state
  end

  # Without the connection the tracker doesn't know (`nil`); nothing changes then (e.g. while the server restarts)
  defp look_at(state, live, now) do
    case LiveViews.read(state.sessions, live.id, &if(&1.connected, do: Queries.all_done?(&1))) do
      nil -> state
      true -> watched(state, live, true, now)
      false -> not_done(%{state | cancelled: List.delete(state.cancelled, live.id)}, live, now)
    end
  end

  # Not done and no countdown (as the sessions were read last): nothing to do, the database isn't asked
  defp not_done(state, %LiveSession{finish: %FinishState{due_at: due_at}} = live, now) when due_at != nil,
    do: watched(state, live, false, now)

  defp not_done(state, _live, _now), do: state

  defp watched(state, live, done, now) do
    case SessionFinish.of(live.record.seed_name) do
      %FinishState{finished_at: nil, due_at: due_at} ->
        step = finish_step(done, due_at, live.id in state.cancelled, DateTime.to_naive(now))
        :ok = take(step, state, live, now)
        :ok = if step == :none, do: :ok, else: LiveSessions.refresh(state.sessions)

      _finished ->
        :ok
    end

    state
  end

  defp take(:none, _state, _live, _now), do: :ok

  defp take(:arm, _state, live, now) do
    :ok = SessionFinish.set_due(live.record.seed_name, DateTime.add(now, @finish_delay_s, :second))
    Logger.info("Every slot of #{live.id} is done; it finishes in #{div(@finish_delay_s, 60)} min")
  end

  defp take(:disarm, _state, live, _now) do
    :ok = SessionFinish.set_due(live.record.seed_name, nil)
    Logger.info("A slot of #{live.id} isn't done any more; it doesn't finish")
  end

  defp take(:finish, state, live, now), do: finish(state, live, nil, now)

  # ----------------------------------------------------------------------------------------------------- finishing

  # Freezes the dashboard's view of the session into its archive, then stops its tracker and game server for good
  defp finish(state, %LiveSession{id: id} = live, by, now) do
    summary = LiveViews.build(state.sessions, live)
    {details, items} = LiveViews.read(state.sessions, id, &{LiveRounds.details(&1), Logic.last_pack_items(&1)})
    archive = ApiJson.encode(FinalArchive.of(summary, details, by, DateTime.to_unix(now, :millisecond), items))
    # The archive and the finish in one transaction: a stop in between leaves neither half
    :ok = SessionFinish.finish(live.record.seed_name, by, now, archive)
    _kept = Archives.remember(archives(state), id, archive)
    :ok = LiveSessions.settings(state.sessions).trackers.stop_tracker(id)
    :ok = attempt("stop the game server of #{id}", fn -> GameServerClient.control(state.game_server, id, "stop") end)
    :ok = attempt("cancel the invitations of #{id}", fn -> cancel_invitations(state, live) end)
    Logger.info("Session #{id} finished#{if by, do: " by #{by}", else: " (every slot done)"}")
  end

  defp attempt(what, step) do
    _ = step.()
    :ok
  rescue
    problem -> Logger.warning("Could not #{what}: #{Exception.message(problem)}")
  end

  # The session's invitations nobody accepted go: the invited accounts (and their links) no other running session has
  defp cancel_invitations(_state, %LiveSession{setup: nil}), do: :ok

  defp cancel_invitations(state, live) do
    part = part_of(live)
    others = Enum.reject(LiveSessions.all(state.sessions), &(&1.id == live.id or LiveSession.finished?(&1)))
    invited = Enum.filter(part, &invited?(Users.account(&1)))

    part
    |> invitations_to_cancel(Enum.flat_map(others, &part_of/1), invited)
    |> Enum.each(fn account ->
      :ok = Users.delete(account)
      # By the account's ID: no addresses in the log
      Logger.info("Session #{live.id} finished: the invitation of account #{account} is cancelled")
    end)
  end

  defp part_of(%LiveSession{setup: nil}), do: []
  defp part_of(%LiveSession{setup: setup}), do: Map.keys(setup.members) ++ Map.keys(setup.roles)

  defp invited?(nil), do: false
  defp invited?(account), do: account.signed_up_at == nil

  # ----------------------------------------------------------------------------------------------------- reopening

  defp creator_may!(_creator, %User{administrator: true}), do: :ok
  defp creator_may!(nil, _by), do: :ok

  defp creator_may!(creator, %User{} = by) do
    case SessionLimit.of(creator) do
      %Standing{} = standing -> if Standing.reached?(standing), do: at_limit!(standing, creator == by.id), else: :ok
      nil -> :ok
    end
  end

  @spec at_limit!(Standing.t(), boolean()) :: no_return()
  defp at_limit!(%Standing{running: running, limit: limit, name: name}, false),
    do: SessionProblemError.raise!(403, :creator_at_limit, name: name, running: running, limit: limit)

  defp at_limit!(%Standing{limit: 0}, true), do: SessionProblemError.raise!(403, :only_administrators_reopen)

  defp at_limit!(%Standing{running: running, limit: limit}, true),
    do: SessionProblemError.raise!(403, :session_limit, running: running, limit: limit)

  # When it finished, if it can be reopened still
  defp reopenable!(state, %LiveSession{id: id} = live) do
    case SessionFinish.of(live.record.seed_name) do
      %FinishState{finished_at: %NaiveDateTime{} = at} -> in_time!(at, id, percent(Archives.read(archives(state), id)))
      _running -> SessionProblemError.raise!(409, :not_finished, id: id)
    end
  end

  defp percent(%{"summary" => %{"totals" => %{"percent" => percent}}}), do: percent
  defp percent(_none), do: nil

  defp in_time!(finished_at, id, percent) do
    until = PastSessions.reopen_until(finished_at, SessionStatus.completed?(percent))

    cond do
      until == nil ->
        SessionProblemError.raise!(409, :completed_no_reopen, id: id)

      NaiveDateTime.after?(DateTime.to_naive(DateTime.utc_now()), until) ->
        SessionProblemError.raise!(409, :too_old_to_reopen, id: id, days: PastSessions.reopen_days())

      true ->
        finished_at
    end
  end

  # Unfinished and its archive live again, in one transaction; then its game server
  defp started_again(state, %LiveSession{id: id} = live, finished_at) do
    :ok = SessionFinish.reopen(live.record.seed_name)

    try do
      _server = GameServerClient.control(state.game_server, id, "start")
      :ok
    rescue
      problem ->
        # No game server free after all (or no gateway): it stays finished, with its archive
        whole = Archives.whole(archives(state), id)
        by = live.finish && live.finish.finished_by
        :ok = SessionFinish.finish(live.record.seed_name, by, finished_at, whole && ApiJson.encode(whole))
        reraise problem, __STACKTRACE__
    end
  end
end
