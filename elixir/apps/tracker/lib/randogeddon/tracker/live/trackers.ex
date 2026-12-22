defmodule Randogeddon.Tracker.Live.Trackers do
  @moduledoc """
  The sessions' trackers (`Randogeddon.Tracker.Live.TrackerService`), one per session, found by its ID: a registry
  and a dynamic supervisor under one supervisor. None at the start: whoever follows the live sessions (LiveSessions.kt,
  a later step) starts and stops them (`start_tracker/1`, `stop_tracker/1`).
  """

  use Supervisor

  alias Randogeddon.Tracker.Live.TrackerService

  @registry __MODULE__.Registry
  @sessions __MODULE__.Sessions

  @doc "The registry and the dynamic supervisor (`opts` aren't read)."
  @spec start_link(keyword()) :: Supervisor.on_start()
  def start_link(opts \\ []), do: Supervisor.start_link(__MODULE__, opts, name: __MODULE__)

  @impl Supervisor
  @spec init(keyword()) :: {:ok, {Supervisor.sup_flags(), [Supervisor.child_spec()]}}
  def init(_opts) do
    children = [
      {Registry, keys: :unique, name: @registry},
      {DynamicSupervisor, name: @sessions, strategy: :one_for_one}
    ]

    Supervisor.init(children, strategy: :rest_for_one)
  end

  @doc """
  Starts the tracker of the session `session_id` with `opts` (`Randogeddon.Tracker.Live.TrackerService`'s options);
  one that runs already is the one.
  """
  @spec start_tracker(keyword()) :: {:ok, pid()} | {:error, term()}
  def start_tracker(opts) do
    session = Keyword.fetch!(opts, :session_id)
    spec = {TrackerService, Keyword.put(opts, :name, via(session))}

    case DynamicSupervisor.start_child(@sessions, spec) do
      {:ok, pid} -> {:ok, pid}
      {:ok, pid, _info} -> {:ok, pid}
      {:error, {:already_started, pid}} -> {:ok, pid}
      :ignore -> {:error, :ignored}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "The tracker of the session `session_id`; `nil`: none runs."
  @spec whereis(String.t()) :: pid() | nil
  def whereis(session_id) do
    case Registry.lookup(@registry, session_id) do
      [{pid, _value}] -> pid
      [] -> nil
    end
  end

  @doc "Stops the tracker of the session `session_id` (its connections close with it); none running is fine."
  @spec stop_tracker(String.t()) :: :ok
  def stop_tracker(session_id) do
    case whereis(session_id) do
      nil ->
        :ok

      pid ->
        _ = DynamicSupervisor.terminate_child(@sessions, pid)
        :ok
    end
  end

  @doc "The session IDs whose trackers run."
  @spec running() :: [String.t()]
  def running, do: @registry |> Registry.select([{{:"$1", :_, :_}, [], [:"$1"]}]) |> Enum.sort()

  defp via(session_id), do: {:via, Registry, {@registry, session_id}}
end
