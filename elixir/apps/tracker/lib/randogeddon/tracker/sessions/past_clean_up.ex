defmodule Randogeddon.Tracker.Sessions.PastCleanUp do
  @moduledoc """
  The past sessions' clean-up (SessionAdmin.kt's `cleanUp`): once an hour (the first time at once) the finished
  sessions whose time has come are deleted (`SessionAdmin.delete_due/2`).

  Options: `admin` (a `SessionAdmin`, required), `name`, `every_ms` (an hour; 0: not at all, a test's).
  """

  use GenServer

  require Logger

  alias Randogeddon.Tracker.Sessions.SessionAdmin

  @every_ms 60 * 60 * 1000

  @doc "Starts the schedule (see the options above)."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    # Between its rounds it gives back the memory a round took
    options = [name: Keyword.get(opts, :name, __MODULE__), hibernate_after: 1_000]
    GenServer.start_link(__MODULE__, opts, options)
  end

  @impl GenServer
  @spec init(keyword()) :: {:ok, map()}
  def init(opts) do
    %SessionAdmin{} = admin = Keyword.fetch!(opts, :admin)
    state = %{admin: admin, every_ms: Keyword.get(opts, :every_ms, @every_ms)}
    _ = if state.every_ms > 0, do: send(self(), :clean_up)
    {:ok, state}
  end

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()}
  def handle_info(:clean_up, state) do
    :ok = clean_up(state.admin)
    _ = Process.send_after(self(), :clean_up, state.every_ms)
    {:noreply, state}
  end

  def handle_info(_message, state), do: {:noreply, state}

  defp clean_up(admin) do
    SessionAdmin.delete_due(admin, DateTime.utc_now())
  rescue
    problem -> Logger.warning("Could not delete old sessions: #{Exception.message(problem)}")
  end
end
