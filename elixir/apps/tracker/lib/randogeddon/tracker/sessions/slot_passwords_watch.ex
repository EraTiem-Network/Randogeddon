defmodule Randogeddon.Tracker.Sessions.SlotPasswordsWatch do
  @moduledoc """
  The game passwords of each session's seed: every slot a client can connect as gets one, the lock slot too (the host's
  CLI lists it; the gateway refuses it all the same).

    * As soon as a session's seed has its room.json its passwords are made, so the gateway knows them before a player
      joins (looked at every 5 s).
    * The gateway's locks are kept in step with the session's summary: at once when a lock slot received a key
      (`changed/2`), and every second when something of it changed (a goal, a reopened session). Until the summary
      knows the locks, those of the session's creation stay; its lock slot is locked from the first look on and stays
      so. Once written, the gateway is told to read them at once (`write_locks/3`).

  Who is given which password (a player's connection): `Randogeddon.Tracker.Sessions.Connections`. No password is ever
  logged.

  Options: `sessions` (the live sessions' name), `config`, `game_server` (the gateway's client, `config`'s by default),
  `name`, `every_ms` (1000; 0: only when told, `look/1`: a test's).
  """

  use GenServer

  require Logger

  alias Randogeddon.Core.Stores.SlotPasswords
  alias Randogeddon.Tracker.Accounts.PasswordGenerator
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.LiveViews
  alias Randogeddon.Tracker.Sessions.RoomFiles
  alias Randogeddon.Tracker.Sessions.SummaryJson
  alias Randogeddon.Tracker.State.Model
  alias Randogeddon.Tracker.State.Room

  @every_ms 1000
  # The passwords are looked at at every fifth look
  @password_rounds 5

  @doc "Starts the watching (see the options above)."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    # Between its rounds it gives back the memory a round took
    options = [name: Keyword.get(opts, :name, __MODULE__), hibernate_after: 1_000]
    GenServer.start_link(__MODULE__, opts, options)
  end

  @doc "Looks at every session now (a test's); the passwords too."
  @spec look(GenServer.server()) :: :ok
  def look(server \\ __MODULE__), do: GenServer.call(server, :look, 60_000)

  @doc "Session `id`'s lock slot received something: its locks are looked at now."
  @spec changed(GenServer.server(), String.t()) :: :ok
  def changed(server \\ __MODULE__, id), do: GenServer.cast(server, {:changed, id})

  @doc """
  `room`'s slots of a lock game (Lockageddon's, or World Locks' `Locks` of an older session): the slot whose locations
  hold the keys. Nobody plays it: it is always locked at the gateway (`gateway_locks/3`), and nobody is given its
  password (`without_lock_slots/2`).
  """
  @spec lock_slots_of(Room.t() | nil) :: [String.t()]
  def lock_slots_of(nil), do: []
  def lock_slots_of(%Room{} = room), do: for(p <- Room.players(room), Model.lock_game?(p.game), do: p.name)

  @doc "Slot name => password of `room`'s seed (its lock slots' too), the missing ones made; none without a seed."
  @spec passwords(Room.t()) :: %{optional(String.t()) => String.t()}
  def passwords(%Room{seed_name: nil}), do: %{}

  def passwords(%Room{seed_name: seed} = room),
    do: SlotPasswords.ensure(seed, Enum.map(Room.players(room), & &1.name), &PasswordGenerator.generate/0)

  @doc "`passwords` without `room`'s lock slots: no one is handed the password of a slot nobody plays."
  @spec without_lock_slots(%{optional(String.t()) => String.t()}, Room.t()) :: %{optional(String.t()) => String.t()}
  def without_lock_slots(passwords, room), do: Map.drop(passwords, lock_slots_of(room))

  @doc """
  The slots the gateway refuses even with their password, by name: the ones whose key isn't found yet, as `players`
  (the session's summary) have them once it knows the locks, until then the ones the session was created with
  (`created`, asked only then); and always its `lock_slots`, which no key opens. `nil`: a session without locks,
  nothing to keep in step.
  """
  @spec gateway_locks([SummaryJson.object()], [String.t()], (-> Enumerable.t(String.t()))) :: [String.t()] | nil
  def gateway_locks(players, lock_slots, created) do
    cond do
      Enum.any?(players, &(&1["lock"] != nil)) -> names(still_locked(players) ++ lock_slots)
      lock_slots == [] -> nil
      true -> names(Enum.to_list(created.()) ++ lock_slots)
    end
  end

  defp still_locked(players), do: for(%{"lock" => %{"unlocked" => false}, "name" => name} <- players, do: name)
  defp names(slots), do: slots |> Enum.uniq() |> Enum.sort()

  @doc """
  Writes session `id`'s locked slots (`write`), then has the gateway read them anew at once (`tell`): only once they
  are in the database, so it can't read the ones before. A failed `tell` changes nothing but the time (the gateway
  reads them within 10 s as always, a lock never opens early); after a failed `write` the gateway isn't told. Whether
  they were written.
  """
  @spec write_locks(String.t(), (-> any()), (-> any())) :: :ok | {:error, String.t()}
  def write_locks(id, write, tell) do
    with :ok <- attempt(write) do
      case attempt(tell) do
        :ok ->
          :ok

        {:error, why} ->
          Logger.warning("Could not tell the gateway of #{id}'s new locks (it reads them within 10 s): #{why}")
      end
    end
  end

  defp attempt(step) do
    _ = step.()
    :ok
  rescue
    problem -> {:error, Exception.message(problem)}
  catch
    :exit, reason -> {:error, inspect(reason)}
  end

  # ------------------------------------------------------------------------------------------------- the process

  @impl GenServer
  @spec init(keyword()) :: {:ok, map()}
  def init(opts) do
    %Config{} = config = Keyword.fetch!(opts, :config)

    state = %{
      sessions: Keyword.get(opts, :sessions, LiveSessions),
      config: config,
      game_server: Keyword.get_lazy(opts, :game_server, fn -> GameServerClient.of(config) end),
      every_ms: Keyword.get(opts, :every_ms, @every_ms),
      round: 0,
      rooms: RoomFiles.new(),
      ready: %{},
      synced: %{},
      synced_at: %{}
    }

    _ = if state.every_ms > 0, do: Process.send_after(self(), :look, 0)
    {:ok, state}
  end

  @impl GenServer
  @spec handle_call(:look, GenServer.from(), map()) :: {:reply, :ok, map()}
  def handle_call(:look, _from, state), do: {:reply, :ok, look_at_all(state, true)}

  @impl GenServer
  @spec handle_cast({:changed, String.t()}, map()) :: {:noreply, map()}
  def handle_cast({:changed, id}, state) do
    case LiveSessions.get(state.sessions, id) do
      nil -> {:noreply, state}
      live -> {:noreply, look_at(state, live, false)}
    end
  end

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()}
  def handle_info(:look, state) do
    state = look_at_all(state, rem(state.round, @password_rounds) == 0)
    _ = Process.send_after(self(), :look, state.every_ms)
    {:noreply, %{state | round: state.round + 1}}
  end

  def handle_info(_message, state), do: {:noreply, state}

  defp look_at_all(state, passwords_due) do
    state = %{state | rooms: RoomFiles.refresh(state.rooms)}
    state.sessions |> LiveSessions.all() |> Enum.reduce(state, &look_at(&2, &1, passwords_due))
  end

  defp look_at(state, live, passwords_due) do
    case RoomFiles.room(state.rooms, live.id) do
      %Room{seed_name: seed} = room when is_binary(seed) ->
        state = sync_if_changed(state, live, room)
        if passwords_due and not Map.has_key?(state.ready, seed), do: make(state, live, room), else: state

      _none ->
        state
    end
  end

  defp make(state, live, room) do
    made = passwords(room)
    Logger.info("Slot passwords ready for #{live.id} (seed #{room.seed_name}, #{map_size(made)} slots)")
    %{state | ready: Map.put(state.ready, room.seed_name, true)}
  rescue
    problem ->
      Logger.warning("Could not create the slot passwords of #{live.id}: #{Exception.message(problem)}")
      state
  end

  # Only when something of it changed since its locks were last in step
  defp sync_if_changed(state, live, room) do
    if LiveSession.finished?(live) do
      state
    else
      sync_if_changed(state, live, room, version(state, live))
    end
  end

  defp sync_if_changed(state, _live, _room, nil), do: state

  defp sync_if_changed(state, live, room, version) do
    if Map.get(state.synced_at, live.id) == version do
      state
    else
      case sync(state, live, room) do
        {:ok, state} -> %{state | synced_at: Map.put(state.synced_at, live.id, version)}
        :error -> state
      end
    end
  end

  defp version(state, live) do
    LiveViews.version(state.sessions, live)
  rescue
    _problem -> nil
  catch
    :exit, _gone -> nil
  end

  # The gateway's locks in step with its summary; `:error`: to be tried again. Its lock slot's password row is made
  # first, so the lock reaches it
  defp sync(state, live, %Room{seed_name: seed} = room) do
    players = LiveViews.shown(state.sessions, live).summary["players"] || []
    lock_slots = lock_slots_of(room)
    _ = if lock_slots != [], do: passwords(room)

    case gateway_locks(players, lock_slots, fn -> SlotPasswords.locked(seed) end) do
      nil -> {:ok, state}
      locked -> if Map.get(state.synced, seed) == locked, do: {:ok, state}, else: write(state, live.id, seed, locked)
    end
  rescue
    _problem -> :error
  catch
    :exit, _gone -> :error
  end

  defp write(state, id, seed, locked) do
    write = fn -> SlotPasswords.set_locked(seed, locked) end

    case write_locks(id, write, fn -> GameServerClient.locks_changed(state.game_server, id) end) do
      :ok ->
        Logger.info("Locked slots of #{id}: #{if locked == [], do: "none", else: Enum.join(locked, ", ")}")
        {:ok, %{state | synced: Map.put(state.synced, seed, locked)}}

      {:error, why} ->
        Logger.warning("Could not write the locked slots of #{id}: #{why}")
        :error
    end
  end
end
