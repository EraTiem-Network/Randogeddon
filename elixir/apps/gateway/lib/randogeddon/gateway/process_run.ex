defmodule Randogeddon.Gateway.ProcessRun do
  @moduledoc """
  One of Archipelago's processes run to its end by the calling process, which owns its port (Archipelago.kt's
  `endAfter` and `eachLine` together): its output's lines handed on as they come (`Randogeddon.Gateway.LineReader`,
  each cut to `Processes.max_log_line/0`), then its exit status and how it was ended, if it was.

  A time limit (`limit`, ms) ends its tree (`Processes.end_tree/1`) once it ran longer, not counting the time it was
  held (`pause/2`): it is counted a second at a time, as Kotlin counted it. Whoever holds the calling process's pid
  can end it too (`end_run/2`, with a reason: a cancel, a yield): the reason is the run's `ended`, the first one wins.
  An end asked for before the process started ends it right after its start; one that comes as it ends still counts,
  as Kotlin's flags did.
  """

  alias Randogeddon.Gateway.LineReader
  alias Randogeddon.Gateway.Processes

  # How often the time limit is looked at
  @tick 1_000

  @typedoc """
  `run/5`'s options: `start` (`Processes.start/3`'s), `limit` (ms; `:infinity` by default), `on_start` (given the
  started process: to signal it or ask its CPU time from elsewhere), `max_line`.
  """
  @type option ::
          {:start, [Processes.option()]}
          | {:limit, pos_integer() | :infinity}
          | {:on_start, (Processes.t() -> any())}
          | {:max_line, non_neg_integer()}

  @typedoc "A run's end: its exit status (137 after a kill), why it was ended (`nil`: by itself), the lines' `acc`."
  @type result(acc) :: %{status: non_neg_integer(), ended: atom() | nil, acc: acc}

  @doc """
  Runs `command` in `home` until it ends, each line of its output given to `on_line` with the accumulator
  (`on_line.(line, acc)`); `{:error, reason}` where it can't be started.
  """
  @spec run([String.t(), ...], Path.t() | nil, acc, (String.t(), acc -> acc), [option()]) ::
          {:ok, result(acc)} | {:error, term()}
        when acc: term()
  def run(command, home, acc, on_line, opts \\ []) do
    with {:ok, proc} <- Processes.start(command, home, Keyword.get(opts, :start, [])) do
      _ = Keyword.get(opts, :on_start, fn _proc -> :ok end).(proc)
      ref = make_ref()
      limit = Keyword.get(opts, :limit, :infinity)

      run = %{
        proc: proc,
        ref: ref,
        reader: LineReader.new(Keyword.get(opts, :max_line, Processes.max_log_line())),
        limit: limit,
        timer: schedule(ref, limit),
        ran: 0,
        paused: false,
        ended: nil,
        on_line: on_line,
        acc: acc
      }

      {:ok, loop(run)}
    end
  end

  @doc "Asks the run in process `pid` to end its process now, for `reason` (`:cancelled`, `:yields`, ...)."
  @spec end_run(pid(), atom()) :: :ok
  def end_run(pid, reason) when is_atom(reason) do
    send(pid, {__MODULE__, :end, reason})
    :ok
  end

  @doc "Tells the run in process `pid` that its process is held (`true`) or goes on: its time limit counts only then."
  @spec pause(pid(), boolean()) :: :ok
  def pause(pid, paused) when is_boolean(paused) do
    send(pid, {__MODULE__, :paused, paused})
    :ok
  end

  defp schedule(_ref, :infinity), do: nil
  defp schedule(ref, _limit), do: Process.send_after(self(), {__MODULE__, :tick, ref}, @tick)

  defp loop(%{proc: %Processes{port: port}, ref: ref} = run) do
    receive do
      {^port, {:data, data}} ->
        {lines, reader} = LineReader.feed(run.reader, data)
        loop(%{run | reader: reader, acc: Enum.reduce(lines, run.acc, run.on_line)})

      {^port, {:exit_status, status}} ->
        finish(run, status)

      {__MODULE__, :end, reason} ->
        loop(end_with(run, reason))

      {__MODULE__, :paused, paused} ->
        loop(%{run | paused: paused})

      {__MODULE__, :tick, ^ref} ->
        loop(tick(run))
    end
  end

  defp end_with(%{ended: nil} = run, reason) do
    :ok = Processes.end_tree(run.proc)
    %{run | ended: reason}
  end

  defp end_with(run, _reason), do: run

  defp tick(%{paused: true} = run), do: %{run | timer: schedule(run.ref, run.limit)}

  defp tick(run) do
    ran = run.ran + @tick

    if ran > run.limit do
      end_with(%{run | ran: ran, timer: nil}, :stopped)
    else
      %{run | ran: ran, timer: schedule(run.ref, run.limit)}
    end
  end

  defp finish(run, status) do
    _ = run.timer && Process.cancel_timer(run.timer)
    ref = run.ref
    acc = Enum.reduce(LineReader.finish(run.reader), run.acc, run.on_line)

    receive do
      {__MODULE__, :tick, ^ref} -> :ok
    after
      0 -> :ok
    end

    %{status: status, ended: late_end(run.ended), acc: acc}
  end

  # An end asked for as the process ended still counts (Kotlin read its flags after the end); what is left of the
  # messages for this run goes
  defp late_end(ended) do
    receive do
      {__MODULE__, :end, reason} -> late_end(ended || reason)
      {__MODULE__, :paused, _paused} -> late_end(ended)
    after
      0 -> ended
    end
  end
end
