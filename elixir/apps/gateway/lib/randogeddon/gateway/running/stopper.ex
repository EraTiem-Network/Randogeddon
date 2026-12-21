defmodule Randogeddon.Gateway.Running.Stopper do
  @moduledoc """
  What the gateway does at its stop (Application.kt's `ApplicationStopping`), the last child of
  `Randogeddon.Gateway.Running` and so the first to end, while everything else still runs: the logic and the
  PopTrackers end, every game server saves (MultiServer on `/exit`) and ends, all at once (each may take its stop
  time, and the container's stop time is for all of them together), then their `stop`s are written (so the tracker
  doesn't show their players as connected) and the last counts of the session time.

  It does nothing while it runs. Options: `sessions`, `events` (`Randogeddon.Gateway.SessionEvents`), `counts` (the
  counts' task supervisor); the logic and the PopTrackers by their names.
  """

  use GenServer

  require Logger

  alias Randogeddon.Gateway.Logic
  alias Randogeddon.Gateway.PopTrackers
  alias Randogeddon.Gateway.SessionEvents
  alias Randogeddon.Gateway.Sessions

  # Its supervisor's time for its stop: within the compose file's 30 s, the rest for the ports and the pool
  @shutdown 22_000
  # The last events and counts: what isn't written by then is lost
  @written_within 5_000

  @doc "How long its supervisor gives it to stop (ms)."
  @spec shutdown() :: pos_integer()
  def shutdown, do: @shutdown

  @doc "Waits for the stop."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  @impl GenServer
  @spec init(keyword()) :: {:ok, keyword()}
  def init(opts) do
    Process.flag(:trap_exit, true)
    {:ok, opts}
  end

  @impl GenServer
  @spec terminate(term(), keyword()) :: :ok
  def terminate(_reason, opts) do
    _ = quietly(fn -> Logic.stop_all(Randogeddon.Gateway.Logic) end)
    _ = quietly(fn -> PopTrackers.stop_all(Randogeddon.Gateway.PopTrackers) end)
    _ = quietly(fn -> Sessions.stop_all(Keyword.fetch!(opts, :sessions)) end)
    _ = quietly(fn -> SessionEvents.flush(Keyword.fetch!(opts, :events), @written_within) end)
    _ = quietly(fn -> await_counts(Keyword.fetch!(opts, :counts)) end)
    Logger.info("The game servers are stopped")
  end

  defp await_counts(counts) do
    deadline = System.monotonic_time(:millisecond) + @written_within

    counts
    |> Task.Supervisor.children()
    |> Enum.each(fn pid -> await_down(Process.monitor(pid), deadline) end)
  end

  defp await_down(ref, deadline) do
    receive do
      {:DOWN, ^ref, :process, _pid, _reason} -> :ok
    after
      max(deadline - System.monotonic_time(:millisecond), 0) -> Process.demonitor(ref, [:flush])
    end
  end

  defp quietly(fun) do
    fun.()
  rescue
    error -> Logger.warning("At the stop: #{Exception.message(error)}")
  catch
    :exit, reason -> Logger.warning("At the stop: #{inspect(reason)}")
  end
end
