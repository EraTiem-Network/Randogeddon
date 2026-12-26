defmodule Randogeddon.Tracker.Sessions.Archives do
  @moduledoc """
  What a finished session's dashboard showed when it finished (its archive: the summary with every slot's details,
  `Randogeddon.Tracker.Sessions.SummaryJson`), kept in the database as the session's final snapshot
  (`Randogeddon.Core.Stores.SessionSnapshots`), and all of them in memory, read at the start (Archives.kt). Reopening
  makes it live again. Until 0.19.10 they were files in the tracker's state directory (`sessions/<id>/archive.json`,
  next to the live tracker's history `tracker.json`): the start brings those in once and leaves them where they are.

  One process keeps them; anyone reads them without asking it (`read/2`, `pack_items/2`, `whole/2`): which sessions
  have one in its table, the archives themselves, which are big, without a copy (`Dashboards`); it reads them at its
  start (in `init/1`, so the live sessions that start after it find them). Its options: `name` (the process's and its
  table's, `__MODULE__` by default), `state_dir`, `snapshots` (a module like `SessionSnapshots`: `finals/0`,
  `save_final/3`, `reopen/1`, `delete/1`; `nil`: no database, a test's).

  Not here: moving the files of before 0.19.10 into `sessions/<id>/` (Archives.kt's `migrate`, for an installation
  that skipped every release since): a tracker of before 0.19.10 has to be started once with a Kotlin release first.
  """

  use GenServer

  require Logger

  alias Randogeddon.Core.SessionIds
  alias Randogeddon.Tracker.Sessions.Dashboards
  alias Randogeddon.Tracker.Sessions.SummaryJson

  @typedoc "An archive as it is shown (`SummaryJson.read_archived/1`'s, without its slots' pack items)."
  @type archive :: SummaryJson.object()

  @doc "Starts the archives' process (see the options above)."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, Keyword.put(opts, :name, name), name: name)
  end

  @doc "Session `id`'s directory in the tracker's state directory `state_dir`."
  @spec dir(Path.t(), String.t()) :: Path.t()
  def dir(state_dir, id) do
    if not SessionIds.valid?(id), do: raise(ArgumentError, "Not a session ID: #{id}")
    Path.join([state_dir, "sessions", id])
  end

  @doc "The live tracker's history file of session `id` from before 0.19.10 (imported once, see `TrackerService`)."
  @spec history(Path.t(), String.t()) :: Path.t()
  def history(state_dir, id), do: Path.join(dir(state_dir, id), "tracker.json")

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

  @doc "The session is deleted: its snapshot or archive goes, and its files of before."
  @spec delete(atom(), String.t()) :: :ok
  def delete(archives \\ __MODULE__, id), do: GenServer.call(archives, {:delete, id})

  # ------------------------------------------------------------------------------------------------- the process

  @impl GenServer
  @spec init(keyword()) :: {:ok, map()}
  def init(opts) do
    name = Keyword.fetch!(opts, :name)
    table = :ets.new(name, [:named_table, :set, :protected, read_concurrency: true])
    state = %{table: table, state_dir: Keyword.get(opts, :state_dir), snapshots: Keyword.get(opts, :snapshots)}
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
    _ = if state.state_dir && SessionIds.valid?(id), do: File.rm_rf(dir(state.state_dir, id))
    {:reply, :ok, state}
  end

  defp drop(state, id) do
    true = :ets.delete(state.table, id)
    Dashboards.forget(state.table, id)
  end

  # Every archive, into the table; the files from before into the database first (those it has none of)
  defp load(state) do
    kept = finals(state.snapshots)
    all = Map.merge(kept, import_files(state, Map.keys(kept)))
    _ = for {id, json} <- all, keep(state, id, json) == :error, do: Logger.warning("Could not read #{id}'s archive")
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

  # The archive files of before, of sessions without one in the database, into it; the ones imported (id -> JSON)
  defp import_files(%{state_dir: nil}, _kept), do: %{}
  defp import_files(%{snapshots: nil}, _kept), do: %{}

  defp import_files(state, kept) do
    root = Path.join(state.state_dir, "sessions")

    case File.ls(root) do
      {:ok, names} ->
        names
        |> Enum.filter(&(SessionIds.valid?(&1) and &1 not in kept and File.dir?(Path.join(root, &1))))
        |> Enum.flat_map(&import_file(state.snapshots, &1, Path.join([root, &1, "archive.json"])))
        |> Map.new()

      {:error, _none} ->
        %{}
    end
  end

  defp import_file(snapshots, id, file) do
    with {:ok, %File.Stat{mtime: mtime}} <- File.stat(file, time: :posix),
         {:ok, text} <- File.read(file),
         {:ok, _archive, _items} <- SummaryJson.read_archived(text) do
      # Only a session that is there has one: a deleted one's file is refused
      :ok = snapshots.save_final(id, mtime * 1000, text)
      Logger.info("Imported #{id}'s archive into the database")
      [{id, text}]
    else
      _none -> []
    end
  rescue
    problem ->
      Logger.warning("Could not import #{file}: #{Exception.message(problem)}")
      []
  end
end
