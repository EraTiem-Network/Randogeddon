defmodule Randogeddon.Gateway.Running.Ticker do
  @moduledoc """
  The gateway's two clocks (Application.kt's two loops): every 30 s the time of each running game server is counted
  (`Randogeddon.Core.Stores.SessionTime.tick/3`, under the seed's name from its room.json); every minute the game
  servers nobody played on for the Administrators' time go to sleep (`Randogeddon.Gateway.Sessions.sweep/3`, with each
  session's rules: `Randogeddon.Gateway.Running.rules_of/1`), and a logic whose game server ended that long ago ends
  (`Randogeddon.Gateway.Logic.sweep/2`).

  Options: `sessions` and `logic` (their names), `tick_every` and `sweep_every` (ms; 30 s and 60 s).
  """

  use GenServer

  require Logger

  alias Randogeddon.Core.Stores.SessionTime
  alias Randogeddon.Gateway.Logic
  alias Randogeddon.Gateway.Running
  alias Randogeddon.Gateway.Sessions
  alias Randogeddon.Gateway.Settings

  @tick_every 30_000
  @sweep_every 60_000

  @doc "Its first tick in `tick_every` ms, its first sweep in `sweep_every`."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  @impl GenServer
  @spec init(keyword()) :: {:ok, map()}
  def init(opts) do
    state = %{
      sessions: Keyword.fetch!(opts, :sessions),
      logic: Keyword.fetch!(opts, :logic),
      tick_every: Keyword.get(opts, :tick_every, @tick_every),
      sweep_every: Keyword.get(opts, :sweep_every, @sweep_every)
    }

    _tick = Process.send_after(self(), :tick, state.tick_every)
    _sweep = Process.send_after(self(), :sweep, state.sweep_every)
    {:ok, state}
  end

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()}
  def handle_info(:tick, state) do
    _tick = Process.send_after(self(), :tick, state.tick_every)

    state.sessions
    |> Sessions.all()
    |> Enum.filter(&(Sessions.state(&1).status == :running))
    |> Enum.each(&tick/1)

    {:noreply, state}
  end

  def handle_info(:sweep, state) do
    _sweep = Process.send_after(self(), :sweep, state.sweep_every)
    idle_minutes = Settings.idle_minutes()
    _ = sweep_sessions(state.sessions, idle_minutes)
    _ = sweep_logic(state.logic, idle_minutes)
    {:noreply, state}
  end

  def handle_info(_message, state), do: {:noreply, state}

  defp tick(session) do
    case Sessions.seed_name(session) do
      nil -> :ok
      seed -> Running.count(fn -> SessionTime.tick(seed) end)
    end
  end

  defp sweep_sessions(sessions, idle_minutes) do
    case Sessions.sweep(sessions, idle_minutes, &Running.rules_of/1) do
      [] -> :ok
      asleep -> Logger.info("Asleep, nobody played: #{Enum.join(asleep, ", ")}")
    end
  rescue
    error -> Logger.warning("Could not put idle game servers to sleep: #{Exception.message(error)}")
  catch
    :exit, reason -> Logger.warning("Could not put idle game servers to sleep: #{inspect(reason)}")
  end

  # A logic stays as long again after its game server ended
  defp sweep_logic(logic, idle_minutes) do
    case Logic.sweep(logic, idle_minutes) do
      [] -> :ok
      ended -> Logger.info("Logic ended, its game server sleeps: #{Enum.join(ended, ", ")}")
    end
  catch
    :exit, reason -> Logger.warning("Could not end the idle logic: #{inspect(reason)}")
  end
end
