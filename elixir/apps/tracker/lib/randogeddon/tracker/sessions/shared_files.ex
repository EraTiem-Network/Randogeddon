defmodule Randogeddon.Tracker.Sessions.SharedFiles do
  @moduledoc """
  The files of the data directory the routes serve again and again (the tracker packs with their images,
  `Randogeddon.Tracker.Sessions.PackFiles`; the games' icons, `Randogeddon.Tracker.Sessions.GameIconFiles`), read once
  for everyone and again only once they changed (by their modification time, size and inode).

  How they are kept, and why: a map's image has megabytes, and a prepared pack is a big value of which most questions
  need a small part. So what a file gives is kept in parts (`read`: the file's bytes to its parts by name), each a row
  of this process's table (ETS): an image's bytes are one binary every request shares, and a request copies only the
  part it asks for. A request looks at the file and takes the part out of the table itself; only a file that is new or
  changed is read, in a process of its own that writes the parts into the table and ends (whatever the reading took
  goes with it), once for everyone who waits for it. This process only knows who waits, and sleeps in between.

  A file nobody asked for in `kept_ms` (10 min) goes from the table (one deleted since too).
  """

  use GenServer

  require Logger

  @kept_ms 10 * 60_000

  # How often a file that keeps changing while it is read is looked at again
  @tries 3

  @typedoc "What a file's bytes give, in parts by their names; none: it doesn't read."
  @type parts :: %{optional(atom()) => term()}

  @typedoc "How a file's bytes become its parts."
  @type reader :: (binary() -> parts())

  @doc "Starts it; `name:` its name and its table's (this module's by default), `kept_ms:` see above."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, Keyword.put(opts, :name, name), name: name)
  end

  @doc """
  The `part` of the file at `path` as `read` makes it; `nil`: no regular file there (a link isn't one), one larger than
  `max` bytes, one without that part, or no process that keeps them.
  """
  @spec part(atom(), Path.t(), pos_integer(), atom(), reader()) :: term() | nil
  def part(files, path, max, part, read), do: asked(files, {path, max, part, read}, @tries)

  defp asked(_files, _ask, 0), do: nil

  defp asked(files, {path, max, part, read} = ask, tries) do
    with mark when mark != nil <- mark(path, max),
         :none <- look(files, path, mark, part),
         :ok <- load(files, path, mark, read) do
      asked(files, ask, tries - 1)
    else
      {:ok, value} -> value
      _none -> nil
    end
  end

  # What tells a file's versions apart (its inode too: one replaced by another of the same size in the same second)
  defp mark(path, max) do
    case File.lstat(path, time: :posix) do
      {:ok, %File.Stat{type: :regular, size: size} = stat} when size <= max -> {stat.mtime, size, stat.inode}
      _none -> nil
    end
  end

  defp look(files, path, mark, part) do
    case :ets.lookup(files, path) do
      [{^path, ^mark, _used}] ->
        _ = :ets.update_element(files, path, {3, now()})
        {:ok, value(:ets.lookup(files, {path, part}))}

      _other ->
        :none
    end
  rescue
    # No table: nobody keeps files here
    ArgumentError -> :absent
  end

  defp value([{_key, value}]), do: value
  defp value([]), do: nil

  defp load(files, path, mark, read), do: GenServer.call(files, {:load, path, mark, read}, 60_000)

  defp now, do: System.monotonic_time(:millisecond)

  # ------------------------------------------------------------------------------------------------- the process

  # `works`: the files being read, by the monitor of the process reading each: its path and mark, who waits for it
  @impl GenServer
  @spec init(keyword()) :: {:ok, map(), :hibernate}
  def init(opts) do
    table = :ets.new(Keyword.fetch!(opts, :name), [:named_table, :set, :public, read_concurrency: true])
    kept_ms = Keyword.get(opts, :kept_ms, @kept_ms)
    _ = Process.send_after(self(), :sweep, kept_ms)
    {:ok, %{table: table, kept_ms: kept_ms, works: %{}}, :hibernate}
  end

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:noreply, map()}
  def handle_call({:load, path, mark, read}, from, state) do
    works =
      case Enum.find(state.works, fn {_monitor, work} -> work.file == {path, mark} end) do
        {monitor, work} ->
          Map.put(state.works, monitor, %{work | waiting: [from | work.waiting]})

        nil ->
          table = state.table
          {_pid, monitor} = spawn_monitor(fn -> read(table, path, mark, read) end)
          Map.put(state.works, monitor, %{file: {path, mark}, waiting: [from]})
      end

    {:noreply, %{state | works: works}}
  end

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()} | {:noreply, map(), :hibernate}
  def handle_info({:DOWN, monitor, :process, _pid, _reason}, state) do
    case Map.pop(state.works, monitor) do
      {nil, _works} ->
        {:noreply, state}

      {work, works} ->
        Enum.each(work.waiting, &GenServer.reply(&1, :ok))
        {:noreply, %{state | works: works}, :hibernate}
    end
  end

  def handle_info(:sweep, state) do
    before = now() - state.kept_ms
    unused = :ets.select(state.table, [{{:"$1", :_, :"$2"}, [{:<, :"$2", before}], [:"$1"]}])
    Enum.each(unused, &drop(state.table, &1))
    _ = Process.send_after(self(), :sweep, state.kept_ms)
    {:noreply, state, :hibernate}
  end

  def handle_info(_other, state), do: {:noreply, state}

  # In the process that reads the file: its parts first, then the row that says they are this version's
  defp read(table, path, mark, read) do
    parts = parts(path, read)
    :ok = drop(table, path)
    true = :ets.insert(table, Enum.map(parts, fn {name, value} -> {{path, name}, value} end))
    true = :ets.insert(table, {path, mark, now()})
  end

  # A file that doesn't read has none (and isn't tried again until it changes)
  defp parts(path, read) do
    path |> File.read!() |> read.()
  rescue
    problem ->
      Logger.warning("Could not read #{Path.basename(path)}: #{Exception.message(problem)}")
      %{}
  end

  defp drop(table, path) do
    true = :ets.delete(table, path)
    true = :ets.match_delete(table, {{path, :_}, :_})
    :ok
  end
end
