defmodule Randogeddon.Tracker.Sessions.Archives do
  @moduledoc """
  What a finished session's dashboard showed when it finished (its archive: the summary with every slot's details,
  `Randogeddon.Tracker.Sessions.SummaryJson`), kept in the database as the session's final snapshot
  (`Randogeddon.Core.Stores.SessionSnapshots`), and all of them in memory, read at the start. Reopening makes it live
  again.

  One process keeps them; anyone reads them without asking it (`read/2`, `pack_items/2`, `whole/2`): which sessions
  have one in its table, the archives themselves, which are big, without a copy (`Dashboards`); it reads them at its
  start (in `init/1`, so the live sessions that start after it find them). Its options: `name` (the process's and its
  table's, `__MODULE__` by default), `snapshots` (a module like `SessionSnapshots`: `finals/0`,
  `save_final/3`, `reopen/1`, `delete/1`; `nil`: no database, a test's).
  """

  use GenServer

  require Logger

  alias Randogeddon.Tracker.Sessions.Dashboards
  alias Randogeddon.Tracker.Sessions.Replay
  alias Randogeddon.Tracker.Sessions.SummaryJson

  @typedoc "An archive as it is shown (`SummaryJson.read_archived/1`'s, without its slots' pack items)."
  @type archive :: SummaryJson.object()

  @doc "Starts the archives' process (see the options above)."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, Keyword.put(opts, :name, name), name: name)
  end

  @doc "Session `id`'s archive as it is shown, without its slots' last pack items; `nil`: none."
  @spec read(atom(), String.t()) :: archive() | nil
  def read(archives \\ __MODULE__, id) do
    case lookup(archives, id) do
      {archive, _items} -> archive
      nil -> nil
    end
  end

  @doc """
  Each slot's last pack items in session `id`'s archive (as its PopTracker last reported them, by slot, as written):
  only for who asks for a slot's, never with the rest of it.
  """
  @spec pack_items(atom(), String.t()) :: SummaryJson.object()
  def pack_items(archives \\ __MODULE__, id) do
    case lookup(archives, id) do
      {_archive, items} -> items
      nil -> %{}
    end
  end

  @doc "Session `id`'s archive whole, its slots' pack items with it: as the database keeps it."
  @spec whole(atom(), String.t()) :: archive() | nil
  def whole(archives \\ __MODULE__, id) do
    case lookup(archives, id) do
      {archive, items} -> Map.put(archive, "packItems", items)
      nil -> nil
    end
  end

  @doc "Every session with an archive, by ID."
  @spec ids(atom()) :: [String.t()]
  def ids(archives \\ __MODULE__) do
    :ets.select(archives, [{{:"$1"}, [], [:"$1"]}])
  rescue
    ArgumentError -> []
  end

  defp lookup(archives, id) do
    if :ets.member(archives, id), do: Dashboards.get(archives, id)
  rescue
    # No archives' table (not started): none
    ArgumentError -> nil
  end

  @doc """
  Session `id` finished with `archive` (an archive's JSON, as `SessionFinish.finish/4` wrote it with the finish
  itself): it is read from here from now on. `:error`: it isn't one.
  """
  @spec remember(atom(), String.t(), String.t()) :: :ok | :error
  def remember(archives \\ __MODULE__, id, json), do: GenServer.call(archives, {:remember, id, json})

  @doc "The session is reopened: it is live again (its archive is its last snapshot until the tracker writes one)."
  @spec forget(atom(), String.t()) :: :ok
  def forget(archives \\ __MODULE__, id), do: GenServer.call(archives, {:forget, id})

  @doc "The session is deleted: its snapshot or archive goes."
  @spec delete(atom(), String.t()) :: :ok
  def delete(archives \\ __MODULE__, id), do: GenServer.call(archives, {:delete, id})

  # ------------------------------------------------------------------------------------------------- the process

  @impl GenServer
  @spec init(keyword()) :: {:ok, map()}
  def init(opts) do
    name = Keyword.fetch!(opts, :name)
    table = :ets.new(name, [:named_table, :set, :protected, read_concurrency: true])
    state = %{table: table, snapshots: Keyword.get(opts, :snapshots)}
    :ok = load(state)
    {:ok, state}
  end

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()}
  def handle_call({:remember, id, json}, _from, state), do: {:reply, keep(state, id, json), state}

  def handle_call({:forget, id}, _from, state) do
    :ok = if state.snapshots, do: state.snapshots.reopen(id), else: :ok
    :ok = drop(state, id)
    {:reply, :ok, state}
  end

  def handle_call({:delete, id}, _from, state) do
    :ok = drop(state, id)
    :ok = if state.snapshots, do: state.snapshots.delete(id), else: :ok
    {:reply, :ok, state}
  end

  defp drop(state, id) do
    true = :ets.delete(state.table, id)
    :ok = Replay.forget(id)
    Dashboards.forget(state.table, id)
  end

  # Every archive, into the table
  defp load(state) do
    _ =
      for {id, json} <- finals(state.snapshots),
          keep(state, id, json) == :error,
          do: Logger.warning("Could not read #{id}'s archive")

    Logger.info("#{:ets.info(state.table, :size)} archived sessions")
  end

  defp finals(nil), do: %{}

  defp finals(snapshots) do
    snapshots.finals()
  rescue
    problem ->
      Logger.warning("Could not read the archives: #{Exception.message(problem)}")
      %{}
  end

  defp keep(state, id, json) do
    case SummaryJson.read_archived(json) do
      {:ok, archive, items} ->
        :ok = Dashboards.put(state.table, id, {archive, items})
        true = :ets.insert(state.table, {id})
        :ok

      :error ->
        :error
    end
  end
end
