defmodule Randogeddon.Tracker.Sessions.SharedFiles do
  @moduledoc """
  The files of the database the routes serve again and again (the tracker packs with their images,
  `Randogeddon.Tracker.Sessions.PackFiles`), read once for everyone, each version of one under a key of its own.

  How they are kept, and why: a map's image has megabytes, and a prepared pack is a big value of which most questions
  need a small part. So what a file gives is kept in parts (`read`: its parts by name), each a row of this process's
  table (ETS): an image's bytes are one binary every request shares, and a request copies only the part it asks for. A
  request takes the part out of the table itself; only a file that isn't there is read, in a process of its own that
  writes the parts into the table and ends (whatever the reading took goes with it), once for everyone who waits for
  it. This process only knows who waits, and sleeps in between.

  A file nobody asked for in `kept_ms` (10 min) goes from the table.
  """

  use GenServer

  require Logger

  @kept_ms 10 * 60_000

  @typedoc "A version of a file: its name and hash."
  @type key :: term()

  @typedoc "What a file gives, in parts by their names; none: it doesn't read."
  @type parts :: %{optional(atom()) => term()}

  @typedoc "Reads a file into its parts; `nil`: it isn't there (asked again the next time)."
  @type reader :: (-> parts() | nil)

  @doc "Starts it; `name:` its name and its table's (this module's by default), `kept_ms:` see above."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, Keyword.put(opts, :name, name), name: name)
  end

  @doc """
  The `part` of the file `key` as `read` makes it; `nil`: no such file, one without that part, one that can't be read
  now, or no process that keeps them.
  """
  @spec part(atom(), key(), atom(), reader()) :: term() | nil
  def part(files, key, part, read) do
    with :none <- look(files, key, part),
         :ok <- GenServer.call(files, {:load, key, read}, 60_000),
         {:ok, value} <- look(files, key, part) do
      value
    else
      {:ok, value} -> value
      _none -> nil
    end
  end

  defp look(files, key, part) do
    if :ets.update_element(files, key, {3, now()}),
      do: {:ok, value(:ets.lookup(files, {key, part}))},
      else: :none
  rescue
    # No table: nobody keeps files here
    ArgumentError -> :absent
  end

  defp value([{_key, value}]), do: value
  defp value([]), do: nil

  defp now, do: System.monotonic_time(:millisecond)

  # ------------------------------------------------------------------------------------------------- the process

  # `works`: the files being read, by the monitor of the process reading each: its key, who waits for it
  @impl GenServer
  @spec init(keyword()) :: {:ok, map(), :hibernate}
  def init(opts) do
    table = :ets.new(Keyword.fetch!(opts, :name), [:named_table, :set, :public, read_concurrency: true])
    kept_ms = Keyword.get(opts, :kept_ms, @kept_ms)
    _ = Process.send_after(self(), :sweep, kept_ms)
    {:ok, %{table: table, kept_ms: kept_ms, works: %{}}, :hibernate}
  end

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:noreply, map()} | {:reply, :ok, map()}
  def handle_call({:load, key, read}, from, state) do
    # Read between the asker's look and now: not once more
    if :ets.member(state.table, key),
      do: {:reply, :ok, state},
      else: {:noreply, load(state, key, read, from)}
  end

  defp load(state, key, read, from) do
    works =
      case Enum.find(state.works, fn {_monitor, work} -> work.file == key end) do
        {monitor, work} ->
          Map.put(state.works, monitor, %{work | waiting: [from | work.waiting]})

        nil ->
          table = state.table
          {_pid, monitor} = spawn_monitor(fn -> read(table, key, read) end)
          Map.put(state.works, monitor, %{file: key, waiting: [from]})
      end

    %{state | works: works}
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
    unused = :ets.select(state.table, [{{:"$1", :used, :"$2"}, [{:<, :"$2", before}], [:"$1"]}])
    Enum.each(unused, &drop(state.table, &1))
    _ = Process.send_after(self(), :sweep, state.kept_ms)
    {:noreply, state, :hibernate}
  end

  def handle_info(_other, state), do: {:noreply, state}

  # In the process that reads the file: its parts first, then the row that says they are there
  defp read(table, key, read) do
    with %{} = parts <- parts(read) do
      true = :ets.insert(table, Enum.map(parts, fn {name, value} -> {{key, name}, value} end))
      true = :ets.insert(table, {key, :used, now()})
    end
  end

  defp parts(read) do
    read.()
  rescue
    problem ->
      Logger.warning("Could not read a file: #{Exception.message(problem)}")
      nil
  end

  defp drop(table, key) do
    true = :ets.delete(table, key)
    true = :ets.match_delete(table, {{key, :_}, :_})
    :ok
  end
end
