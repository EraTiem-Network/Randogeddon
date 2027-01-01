defmodule Randogeddon.Tracker.Sessions.Creations do
  @moduledoc """
  The new sessions being created: one at a time per user. The limits and the form are checked in the request that asks
  (`create/3`, a refusal answers at once); the seed generates and the session is set up in a process of its own, which
  goes on when that request (and its page) is gone. `creation/3` says how far it is and how it ended (kept for an hour),
  `cancel/3` ends it.

  This process holds: who creates right now, the IDs reserved (from a creation's checks on: a second creation of one is
  refused until the first ends), each one's stage, the creations, and the uploaded seeds waiting for their session. It
  never waits for the gateway itself: the callers do. A request that dies in its checks gives its reservation back.

  At a stop the creations still generating end, and the gateway is told to end their generations; one whose seed is
  there and which is being set up gets a moment to finish.

  Options: `sessions` (the live sessions' name), `config`, `game_server` (the gateway's client, `config`'s by default),
  `name`, `tell_again_ms` (2000: how long after a cancel the gateway is told once more).
  """

  use GenServer, shutdown: 8_000

  require Logger

  alias Randogeddon.Core.Models.GenerationProgress
  alias Randogeddon.Core.Models.LogLines
  alias Randogeddon.Core.Models.SeedInfo
  alias Randogeddon.Core.Models.SeedUpload
  alias Randogeddon.Core.Stores.SessionDrafts
  alias Randogeddon.Core.Stores.Sessions
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.ExpiringMap
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Accounts.Text
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.GameServerUnavailableError
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.NewSession
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Sessions.SessionRequests

  # How long an ended creation stays to be asked about (its page shows the end, the log can be downloaded)
  @kept_ms 60 * 60_000
  # As long as the gateway keeps an uploaded seed for its session; the zip's 64 MB as base64
  @seed_kept_ms 60 * 60_000
  @max_seed_base64 div(64 * 1024 * 1024, 3) * 4 + 4

  # The part of a new session's bar that is the seed's generation, in percent
  @generating_from 3
  @generating_to 92

  @checking "CHECKING"
  @saving "SAVING"
  @serving "SERVER"

  @typedoc "One new session's creation, as its page shows it (`Creation`)."
  @type creation :: %{
          id: String.t(),
          state: :running | :done | :failed | :cancelled,
          progress: GenerationProgress.t() | nil,
          created: NewSession.created() | nil,
          error: Refusal.t() | nil,
          creator: String.t() | nil,
          started_at: integer()
        }

  @doc "Starts it (see the options above)."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))

  # --------------------------------------------------------------------------------------------------- creating

  @doc """
  A new session of `creator`, who becomes its Session-Manager. One at a time each (409, `CREATING_ALREADY`): the
  limits (theirs, and the game servers') and the form are checked now; the rest runs in the background.
  """
  @spec create(GenServer.server(), SessionRequests.create(), User.t()) :: creation()
  def create(server \\ __MODULE__, request, %User{} = creator) do
    parts = claim!(server, creator)

    plan =
      try do
        NewSession.prepare(request, creator, checking_env(server, creator, parts, request[:draft] && request.id))
      catch
        kind, reason ->
          :ok = GenServer.call(server, {:release, creator.id})
          :erlang.raise(kind, reason, __STACKTRACE__)
      end

    # From here on it is the creation's to end: what goes wrong after doesn't free what it holds
    :ok = GenServer.call(server, {:start, plan})
    seen(server, plan.id, creator)
  end

  defp seen(server, id, creator) do
    case creation(server, id, creator) do
      %{} = creation -> creation
      nil -> SessionProblemError.no_session!(id)
    end
  end

  defp claim!(server, creator) do
    case GenServer.call(server, {:claim, creator.id}) do
      {:ok, parts} -> parts
      :creating -> SessionProblemError.raise!(409, :creating_already)
    end
  end

  # What the checks need, asked from the request; the making's part is given in the process that makes it
  # (`draft`: the ID of the draft the session is made of, which is its own)
  defp checking_env(server, creator, parts, draft) do
    Map.merge(making_env(server, "", parts), %{
      taken: fn -> taken_ids(server, true, draft) end,
      reserve: fn id -> GenServer.call(server, {:reserve, creator.id, id}) end,
      starting: fn -> GenServer.call(server, :others) end,
      seed: fn token -> GenServer.call(server, {:seed, creator.id, token}) end
    })
  end

  defp making_env(server, id, %{client: client, sessions: sessions}) do
    %{
      client: client,
      sessions: sessions,
      taken: fn -> [] end,
      reserve: fn _id -> false end,
      starting: fn -> 0 end,
      seed: fn _token -> nil end,
      forget_seed: fn token -> GenServer.cast(server, {:forget_seed, token}) end,
      # Asked, not only told: from here on it can't be cancelled
      saving: fn percent -> GenServer.call(server, {:stage, id, @saving, percent}) end,
      serving: fn -> GenServer.cast(server, {:stage, id, @serving, 97}) end
    }
  end

  @doc "Refuses `id` as a new session's ID (`NewSession.check_id!/2`), the IDs in use asked now."
  @spec check_id!(GenServer.server(), String.t()) :: :ok
  def check_id!(server \\ __MODULE__, id), do: NewSession.check_id!(id, fn -> taken_ids(server, true) end)

  @doc """
  Every session ID in use: the database's, the drafts' (but for `draft`), the creations' and the gateway's session
  directories (a deleted one's files are in old/). `fresh`: the gateway asked now (before an ID is taken); else as it
  answered last.
  """
  @spec taken_ids(GenServer.server(), boolean(), String.t() | nil) :: [String.t()]
  def taken_ids(server \\ __MODULE__, fresh, draft \\ nil) do
    {parts, reserved} = GenServer.call(server, :taken)
    stored = Enum.map(Sessions.all(), & &1.id) ++ List.delete(SessionDrafts.ids(), draft)
    Enum.uniq(stored ++ reserved ++ if(fresh, do: listed(parts.client), else: LiveSessions.on_gateway(parts.sessions)))
  end

  @doc "Whether session `id` is being created right now."
  @spec creating?(GenServer.server(), String.t()) :: boolean()
  def creating?(server \\ __MODULE__, id) do
    {_parts, reserved} = GenServer.call(server, :taken)
    id in reserved
  end

  defp listed(client) do
    client |> GameServerClient.sessions() |> Enum.map(& &1.id)
  rescue
    _unavailable -> []
  end

  # ------------------------------------------------------------------------------------------------- the creations

  @doc "New session `id`'s creation, for `user` (its creator or an Administrator); `nil`: none (or long ago)."
  @spec creation(GenServer.server(), String.t(), User.t()) :: creation() | nil
  def creation(server \\ __MODULE__, id, %User{} = user) do
    case GenServer.call(server, {:creation, id, user}) do
      {:ok, %{state: :running} = creation} -> %{creation | progress: generation_progress(server, id)}
      {:ok, creation} -> creation
      :none -> nil
    end
  end

  @doc "`user`'s own newest creation (running, or ended within the hour), for their page after a reload; `nil`: none."
  @spec own_creation(GenServer.server(), User.t()) :: creation() | nil
  def own_creation(server \\ __MODULE__, %User{} = user) do
    case GenServer.call(server, {:own, user.id}) do
      nil -> nil
      id -> creation(server, id, user)
    end
  end

  @doc "The lines of new session `id`'s generation log after `since`; `nil`: none for `user`."
  @spec creation_log(GenServer.server(), String.t(), integer(), User.t()) :: LogLines.t() | nil
  def creation_log(server \\ __MODULE__, id, since, user) do
    case client_of(server, id, user) do
      nil -> nil
      client -> GameServerClient.generation_log(client, id, since)
    end
  end

  @doc "New session `id`'s whole generation log as text (with the command that ran); `nil`: none for `user`."
  @spec creation_log_text(GenServer.server(), String.t(), User.t()) :: String.t() | nil
  def creation_log_text(server \\ __MODULE__, id, user) do
    case client_of(server, id, user) do
      nil -> nil
      client -> GameServerClient.generation_log_text(client, id)
    end
  end

  # The gateway's client, if `user` may see the creation
  defp client_of(server, id, user) do
    case GenServer.call(server, {:creation, id, user}) do
      {:ok, _creation} -> GenServer.call(server, :parts).client
      :none -> nil
    end
  end

  @doc """
  How far new session `id` is; `nil`: none is being created. The gateway's part (the seed) takes the bar's middle, the
  tracker's checks before and its setting up after the ends.
  """
  @spec generation_progress(GenServer.server(), String.t()) :: GenerationProgress.t() | nil
  def generation_progress(server \\ __MODULE__, id) do
    {parts, own} = GenServer.call(server, {:progress, id})
    if own != nil and own.stage != @checking, do: own, else: seed_progress(parts.client, id) || own
  end

  defp seed_progress(client, id) do
    case GameServerClient.generation_progress(client, id) do
      nil ->
        nil

      %GenerationProgress{percent: percent} = seed ->
        %{seed | percent: @generating_from + div(percent * (@generating_to - @generating_from), 100)}
    end
  rescue
    _unavailable -> nil
  end

  @doc """
  Cancels new session `id`'s creation (its creator or an Administrator): the gateway ends Generate.py, and the ID is
  free again. Too late once the seed is there (409, `CANCEL_TOO_LATE`). One that ended is forgotten (its page has seen
  the end). Generating, the creation ends with the gateway's answer; not there yet, it ends here, and the gateway is
  told once more in a moment (in case its request was on the way).
  """
  @spec cancel(GenServer.server(), String.t(), User.t()) :: :ok
  def cancel(server \\ __MODULE__, id, %User{} = user) do
    case GenServer.call(server, {:may_cancel, id, user}) do
      {:running, client} ->
        Logger.info("#{user.name} cancels the creation of session #{id}")
        if cancelled_there?(client, id), do: :ok, else: ended!(GenServer.call(server, {:end, id}))

      other ->
        ended!(other, id)
    end
  end

  defp ended!(answer, id \\ nil)
  defp ended!(:ok, _id), do: :ok
  defp ended!(:too_late, _id), do: SessionProblemError.raise!(409, :cancel_too_late)
  defp ended!(:none, id), do: SessionProblemError.no_session!(id)

  defp cancelled_there?(client, id) do
    GameServerClient.cancel_generation(client, id)
  rescue
    _unavailable -> false
  end

  # ------------------------------------------------------------------------------------------------ uploaded seeds

  @doc """
  A seed generated elsewhere, for a new session of this Administrator: the gateway checks the zip and its multidata
  and keeps it; the form then assigns its slots and creates the session with its token.
  """
  @spec take_seed(GenServer.server(), SeedUpload.t(), User.t()) :: SeedInfo.t()
  def take_seed(server \\ __MODULE__, %SeedUpload{} = upload, %User{} = user) do
    if not user.administrator, do: SessionProblemError.raise!(403, :only_administrators_seed)
    if byte_size(upload.base64) > @max_seed_base64, do: SessionProblemError.raise!(413, :seed_too_large)
    client = GenServer.call(server, :parts).client
    info = GameServerClient.upload_seed(client, upload)

    if SessionSetup.of(info.seed_name) != nil do
      :ok = drop_there(client, info.token)
      SessionProblemError.raise!(409, :seed_in_use)
    end

    :ok = GenServer.call(server, {:keep_seed, user.id, info})
    file = upload.file_name |> Text.logged() |> Text.take(80)
    Logger.info("#{user.name} uploaded seed #{info.seed_name} (#{file}, #{length(info.slots)} slots)")
    info
  end

  @doc "The Administrator took an uploaded seed out of the form again: the gateway needn't keep it."
  @spec drop_seed(GenServer.server(), String.t(), User.t()) :: :ok
  def drop_seed(server \\ __MODULE__, token, %User{} = user) do
    case GenServer.call(server, {:seed, user.id, token}) do
      %SeedInfo{} ->
        :ok = GenServer.cast(server, {:forget_seed, token})
        drop_there(GenServer.call(server, :parts).client, token)

      nil ->
        :ok
    end
  end

  defp drop_there(client, token) do
    GameServerClient.drop_seed(client, token)
  rescue
    problem -> Logger.debug("Could not drop an uploaded seed: #{Exception.message(problem)}")
  end

  # ------------------------------------------------------------------------------------------------- the process

  @impl GenServer
  @spec init(keyword()) :: {:ok, map()}
  def init(opts) do
    Process.flag(:trap_exit, true)
    %Config{} = config = Keyword.fetch!(opts, :config)
    {:ok, tasks} = Task.Supervisor.start_link()

    {:ok,
     %{
       parts: %{
         client: Keyword.get_lazy(opts, :game_server, fn -> GameServerClient.of(config) end),
         sessions: Keyword.get(opts, :sessions, LiveSessions)
       },
       tell_again_ms: Keyword.get(opts, :tell_again_ms, 2000),
       tasks: tasks,
       # Who creates right now: the ID they reserved, and the request that checks (watched until it is started)
       creating: %{},
       stages: %{},
       jobs: %{},
       seeds: ExpiringMap.new(@seed_kept_ms)
     }}
  end

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()}
  def handle_call({:claim, user}, {pid, _tag}, state) do
    if Map.has_key?(state.creating, user) do
      {:reply, :creating, state}
    else
      claim = %{id: nil, watch: Process.monitor(pid)}
      {:reply, {:ok, state.parts}, %{state | creating: Map.put(state.creating, user, claim)}}
    end
  end

  def handle_call({:reserve, user, id}, _from, state) do
    if id in reserved(state) do
      {:reply, false, state}
    else
      creating = Map.update!(state.creating, user, &%{&1 | id: id})
      {:reply, true, staged(%{state | creating: creating}, id, @checking, 1)}
    end
  end

  def handle_call({:release, user}, _from, state), do: {:reply, :ok, released(state, user)}
  def handle_call({:start, plan}, _from, state), do: {:reply, :ok, started(state, plan)}
  def handle_call({:stage, id, stage, percent}, _from, state), do: {:reply, :ok, staged(state, id, stage, percent)}
  def handle_call(:others, _from, state), do: {:reply, max(map_size(state.creating) - 1, 0), state}
  def handle_call(:parts, _from, state), do: {:reply, state.parts, state}
  def handle_call(:taken, _from, state), do: {:reply, {state.parts, reserved(state)}, state}
  def handle_call({:progress, id}, _from, state), do: {:reply, {state.parts, Map.get(state.stages, id)}, state}

  def handle_call({:creation, id, user}, _from, state) do
    case visible(state, id, user) do
      nil -> {:reply, :none, state}
      job -> {:reply, {:ok, view(job)}, state}
    end
  end

  def handle_call({:own, user}, _from, state) do
    own = state.jobs |> Map.values() |> Enum.filter(&(&1.creator_id == user))
    newest = Enum.max_by(own, & &1.started_at, fn -> nil end)
    {:reply, newest && newest.id, state}
  end

  def handle_call({:may_cancel, id, user}, _from, state) do
    case visible(state, id, user) do
      nil -> {:reply, :none, state}
      %{state: :running} -> {:reply, if(set_up?(state, id), do: :too_late, else: {:running, state.parts.client}), state}
      _ended -> {:reply, :ok, %{state | jobs: Map.delete(state.jobs, id)}}
    end
  end

  # The gateway had nothing to end: the creation ends here, unless its seed came meanwhile
  def handle_call({:end, id}, _from, state) do
    case Map.get(state.jobs, id) do
      %{state: :running, task: %Task{} = task} ->
        if set_up?(state, id), do: {:reply, :too_late, state}, else: {:reply, :ok, ended_here(state, id, task)}

      _ended ->
        {:reply, :ok, state}
    end
  end

  def handle_call({:seed, user, token}, _from, state) do
    # Read whatever its age: the gateway says whether it still has it
    case ExpiringMap.peek(state.seeds, token) do
      {^user, info} -> {:reply, info, state}
      _none -> {:reply, nil, state}
    end
  end

  def handle_call({:keep_seed, user, info}, _from, state),
    do: {:reply, :ok, %{state | seeds: ExpiringMap.put(state.seeds, info.token, {user, info}, now())}}

  @impl GenServer
  @spec handle_cast(term(), map()) :: {:noreply, map()}
  def handle_cast({:stage, id, stage, percent}, state), do: {:noreply, staged(state, id, stage, percent)}

  def handle_cast({:forget_seed, token}, state) do
    {_seed, seeds} = ExpiringMap.remove(state.seeds, token, now())
    {:noreply, %{state | seeds: seeds}}
  end

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()} | {:stop, term(), map()}
  def handle_info({ref, outcome}, state) when is_reference(ref) do
    true = Process.demonitor(ref, [:flush])
    {:noreply, finished(state, ref, outcome)}
  end

  def handle_info({:DOWN, ref, :process, _pid, reason}, state) do
    case Enum.find(state.creating, fn {_user, claim} -> claim.watch == ref end) do
      # The request went in its checks
      {user, _claim} -> {:noreply, released(state, user)}
      nil -> {:noreply, finished(state, ref, gone(reason))}
    end
  end

  def handle_info({:tell_again, id}, state) do
    client = state.parts.client
    _ = Task.Supervisor.start_child(state.tasks, fn -> cancelled_there?(client, id) end)
    {:noreply, state}
  end

  def handle_info({:EXIT, tasks, reason}, %{tasks: tasks} = state), do: {:stop, reason, state}
  def handle_info(_message, state), do: {:noreply, state}

  # What is being set up gets a moment to finish; a generation ends, at the gateway too
  @impl GenServer
  @spec terminate(term(), map()) :: :ok
  def terminate(_reason, state) do
    running = state.jobs |> Map.values() |> Enum.filter(&(&1.state == :running))
    {saving, generating} = Enum.split_with(running, &set_up?(state, &1.id))
    Enum.each(generating, &Task.shutdown(&1.task, :brutal_kill))
    ask = &cancelled_there?(state.parts.client, &1.id)
    told = Task.Supervisor.async_stream_nolink(state.tasks, generating, ask, timeout: 2000, on_timeout: :kill_task)
    :ok = Stream.run(told)
    _ = saving |> Enum.map(& &1.task) |> Task.yield_many(timeout: 5000, on_timeout: :kill_task)
    :ok
  end

  # ----------------------------------------------------------------------------------------------------- its state

  defp now, do: System.system_time(:millisecond)

  defp reserved(state), do: for({_user, %{id: id}} when id != nil <- state.creating, do: id)
  defp set_up?(state, id), do: match?(%{stage: stage} when stage in [@saving, @serving], Map.get(state.stages, id))

  defp staged(state, id, stage, percent),
    do: %{state | stages: Map.put(state.stages, id, %GenerationProgress{stage: stage, percent: percent})}

  # Its creator, and Administrators
  defp visible(state, id, %User{} = user) do
    case Map.get(state.jobs, id) do
      %{creator_id: creator} = job -> if creator == user.id or user.administrator, do: job
      nil -> nil
    end
  end

  defp view(job) do
    fields = Map.take(job, [:id, :state, :created, :error, :creator, :started_at])
    Map.put(fields, :progress, nil)
  end

  # What a creation held is free again: its creator may create another one, its ID may be taken
  defp released(state, user) do
    case Map.pop(state.creating, user) do
      {nil, _creating} ->
        state

      {claim, creating} ->
        _ = if claim.watch, do: Process.demonitor(claim.watch, [:flush])
        %{state | creating: creating, stages: Map.delete(state.stages, claim.id)}
    end
  end

  defp started(state, %{id: id, creator: creator} = plan) do
    claim = Map.fetch!(state.creating, creator.id)
    _ = if claim.watch, do: Process.demonitor(claim.watch, [:flush])
    env = making_env(self(), id, state.parts)

    job = %{
      id: id,
      creator_id: creator.id,
      creator: creator.name,
      started_at: now(),
      state: :running,
      created: nil,
      error: nil,
      ended_at: nil,
      task: Task.Supervisor.async_nolink(state.tasks, fn -> made(plan, env) end)
    }

    kept = Map.reject(state.jobs, fn {_id, job} -> job.ended_at != nil and now() - job.ended_at > @kept_ms end)
    creating = Map.put(state.creating, creator.id, %{claim | watch: nil})
    %{state | creating: creating, jobs: Map.put(kept, id, job)}
  end

  # In the creation's own process: how it ended
  defp made(plan, env) do
    NewSession.make(plan, env)
  rescue
    problem in SessionProblemError ->
      {:failed, problem.refusal}

    problem in GameServerUnavailableError ->
      {:failed, Refusal.of(:gateway_answered, [status: problem.status], problem.message)}

    problem ->
      Logger.warning("Creating session #{plan.id} failed: #{Exception.message(problem)}")
      {:failed, Refusal.of(:not_possible, [], Exception.message(problem))}
  end

  defp gone(:shutdown), do: :cancelled
  defp gone(reason), do: {:failed, Refusal.of(:not_possible, [], "The creation ended: #{inspect(reason)}")}

  defp ended_here(state, id, task) do
    _ = Task.Supervisor.terminate_child(state.tasks, task.pid)
    true = Process.demonitor(task.ref, [:flush])
    _ = Process.send_after(self(), {:tell_again, id}, state.tell_again_ms)
    finished(state, task.ref, :cancelled)
  end

  defp finished(state, ref, outcome) do
    case Enum.find(state.jobs, fn {_id, job} -> job.state == :running and job.task.ref == ref end) do
      {id, job} ->
        job = Map.merge(job, ending(outcome))
        _ = if job.state == :cancelled, do: Logger.info("#{job.creator}'s creation of session #{id} was cancelled")
        released(%{state | jobs: Map.put(state.jobs, id, %{job | ended_at: now(), task: nil})}, job.creator_id)

      nil ->
        state
    end
  end

  defp ending({:done, created}), do: %{state: :done, created: created}
  defp ending(:cancelled), do: %{state: :cancelled}
  defp ending({:failed, refusal}), do: %{state: :failed, error: refusal}
end
