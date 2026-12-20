defmodule Randogeddon.Gateway.SlotPasswordCache do
  @moduledoc """
  The slot passwords of the seed MultiServer serves (named in its session's room.json, `Randogeddon.Gateway.RoomJson`)
  and the slots still locked, read with `read_passwords` and `read_locked` (the database's
  `Randogeddon.Core.Stores.SlotPasswords` by default) at most every 10 s (SlotPasswordCache.kt). The tracker creates
  them when it sees a new seed; until then the map is empty and every `Connect` is refused, and they are asked for
  again at most once a second (`retry`). A new seed in room.json drops everything of the one before.

  The locks don't fail open: when they can't be read for a seed whose locks weren't read before, every slot counts as
  locked until they can. Once read, a failed read keeps what was read, for the passwords as for the locks.

  One process per session: its calls are served one at a time (Kotlin's mutex), the database's reads among them. A
  caller that gets no answer in time gets no passwords (`current/1`) and every slot locked (`locked/1`: `:all`).
  """

  use GenServer

  require Logger

  alias Randogeddon.Core.Stores.SlotPasswords
  alias Randogeddon.Gateway.RoomJson

  @refresh 10_000
  @retry 1_000
  # How long a caller waits for its answer (the database's reads included)
  @call_timeout 30_000

  @typedoc """
  `start_link/1`'s options: `room` (the session's room.json, required), `read_passwords` and `read_locked` (by the
  seed's name; may raise), `retry` and `refresh` (ms), `name`.
  """
  @type option ::
          {:room, Path.t()}
          | {:read_passwords, (String.t() -> %{optional(String.t()) => String.t()})}
          | {:read_locked, (String.t() -> MapSet.t(String.t()))}
          | {:retry, non_neg_integer()}
          | {:refresh, non_neg_integer()}
          | {:name, GenServer.name()}

  @doc "A session's cache (nothing read until the first look)."
  @spec start_link([option()]) :: GenServer.on_start()
  def start_link(opts) do
    case Keyword.fetch(opts, :name) do
      {:ok, name} -> GenServer.start_link(__MODULE__, opts, name: name)
      :error -> GenServer.start_link(__MODULE__, opts)
    end
  end

  @doc "Slot name => password of the current seed; empty: none known (no seed, not made yet, no database)."
  @spec current(GenServer.server()) :: %{optional(String.t()) => String.t()}
  def current(server) do
    GenServer.call(server, :current, @call_timeout)
  catch
    :exit, _ -> %{}
  end

  @doc "The slots still locked (their key not found yet), read with the passwords; `:all`: every slot is."
  @spec locked(GenServer.server()) :: MapSet.t(String.t()) | :all
  def locked(server) do
    GenServer.call(server, :locked, @call_timeout)
  catch
    :exit, _ -> :all
  end

  @doc "Read again at the next look (a slot's password changed, a slot was unlocked)."
  @spec invalidate(GenServer.server()) :: :ok
  def invalidate(server), do: GenServer.call(server, :invalidate, @call_timeout)

  @impl GenServer
  @spec init([option()]) :: {:ok, map()}
  def init(opts) do
    {:ok,
     %{
       room: RoomJson.new(Keyword.fetch!(opts, :room)),
       read_passwords: Keyword.get(opts, :read_passwords, &SlotPasswords.passwords/1),
       read_locked: Keyword.get(opts, :read_locked, &SlotPasswords.locked/1),
       retry: Keyword.get(opts, :retry, @retry),
       refresh: Keyword.get(opts, :refresh, @refresh),
       seed: nil,
       passwords: %{},
       locked: MapSet.new(),
       # Whether the seed's passwords and its locks were read once (its locks: until then, a failed read locks all)
       passwords_read: false,
       locks_read: false,
       # When both were read for the seed (monotonic ms); nil: never, or invalidated
       loaded_at: nil,
       # The last try, whatever came of it: what isn't there is asked for at most every `retry`
       tried_at: nil
     }}
  end

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()}
  def handle_call(:current, _from, state) do
    state = refreshed(state)
    {:reply, state.passwords, state}
  end

  def handle_call(:locked, _from, state) do
    state = refreshed(state)
    {:reply, state.locked, state}
  end

  def handle_call(:invalidate, _from, state), do: {:reply, :ok, %{state | loaded_at: nil, tried_at: nil}}

  defp refreshed(state) do
    {seed, room} = RoomJson.seed_name(state.room)
    # Nothing of the seed before holds for this one
    state = if seed == state.seed, do: %{state | room: room}, else: new_seed(%{state | room: room}, seed)
    if seed != nil and not fresh?(state) and not tried_lately?(state), do: load(state, seed), else: state
  end

  defp new_seed(state, seed) do
    %{
      state
      | seed: seed,
        passwords: %{},
        locked: MapSet.new(),
        passwords_read: false,
        locks_read: false,
        loaded_at: nil,
        tried_at: nil
    }
  end

  defp fresh?(%{loaded_at: nil}), do: false
  defp fresh?(state), do: now() - state.loaded_at < state.refresh and map_size(state.passwords) > 0

  defp tried_lately?(%{tried_at: nil}), do: false
  defp tried_lately?(state), do: now() - state.tried_at < state.retry

  # Reads both for the seed; what can't be read keeps what was read before (the locks: all locked, if nothing)
  defp load(state, seed) do
    state = %{state | tried_at: now()}
    passwords = read(state.read_passwords, seed, "slot passwords")
    locked = read(state.read_locked, seed, "slot locks")
    state = state |> put_passwords(seed, passwords) |> put_locked(locked)
    if passwords != :error and locked != :error, do: %{state | loaded_at: now()}, else: state
  end

  defp put_passwords(state, _seed, :error), do: state

  defp put_passwords(state, seed, {:ok, passwords}) do
    _ = if not state.passwords_read, do: Logger.info("Seed #{seed}: #{map_size(passwords)} slot passwords")
    %{state | passwords: passwords, passwords_read: true}
  end

  defp put_locked(state, {:ok, locked}), do: %{state | locked: MapSet.new(locked), locks_read: true}
  defp put_locked(%{locks_read: true} = state, :error), do: state
  defp put_locked(state, :error), do: %{state | locked: state.passwords |> Map.keys() |> MapSet.new()}

  defp read(fun, seed, what) do
    {:ok, fun.(seed)}
  rescue
    error ->
      Logger.warning("Could not read the #{what}: #{Exception.message(error)}")
      :error
  catch
    kind, reason ->
      Logger.warning("Could not read the #{what}: #{inspect({kind, reason})}")
      :error
  end

  defp now, do: System.monotonic_time(:millisecond)
end
