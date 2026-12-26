defmodule Randogeddon.Tracker.Sessions.PackLogics do
  @moduledoc """
  The pack's own logic of the slots, from the gateway's PopTrackers (PackLogics.kt's `PackLogics`), asked once for
  everyone: each slot's answer is kept for a second after it came (the web app asks every few seconds while a pack map
  is open), and while it is asked for, everyone else who asks for the same slot waits for it. The viewers' answers and
  the tracker's own background round's are kept apart, so a viewer's question always reaches the gateway as a viewer's
  (it may take the place of a PopTracker the background asked for). A gateway that doesn't answer is
  `:gateway_unavailable`, kept as long.

  Each question runs in a process of its own, never in the asker's: one who goes meanwhile leaves nobody waiting. That
  process puts the report into this one's table (ETS) and hands it to those who wait, so this process, which only knows
  who asks what, never holds one, and sleeps in between.

  Its options: `name` (its name and its table's), `game_server` (the gateway's client) or `ask` (the question itself:
  a function of the session, the slot's number and whether it is the background's, raising when there is no answer),
  `on_report` (a function of the session, the slot and the report: it hears of each answer the gateway gave, of either
  kind, once, not of one kept, nor of none; the last known items come from there), `kept_ms`, `clock` (epoch ms).
  Whoever asked first gets the answer after `on_report` is done with it, the others don't wait for that.
  """

  use GenServer

  require Logger

  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Tracker.Sessions.GameServerClient

  @kept_ms 1_000

  @typedoc "What is asked: a session's slot, for a viewer or the background."
  @type key :: {String.t(), integer(), :viewer | :background}

  @doc "Starts it (see the options above)."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, Keyword.put(opts, :name, name), name: name)
  end

  @doc """
  What the gateway says of session `id`'s slot `slot`'s PopTracker: its last answer, or a new one. `background`: the
  tracker's own regular question for the available checks (nobody looking).
  """
  @spec report(atom(), String.t(), integer(), boolean()) :: PopTrackerReport.t()
  def report(logics, id, slot, background \\ false) do
    case GenServer.call(logics, {:report, {id, slot, if(background, do: :background, else: :viewer)}}, :infinity) do
      {:kept, token} -> kept(logics, id, slot, background, token)
      %PopTrackerReport{} = report -> report
    end
  end

  # Gone since (it is a second old): asked anew
  defp kept(logics, id, slot, background, token) do
    case :ets.lookup(logics, token) do
      [{^token, report}] -> report
      [] -> report(logics, id, slot, background)
    end
  end

  # ------------------------------------------------------------------------------------------------- the process

  # `asked`: each question's token (its report's key in the table), when its answer came (`nil`: not yet), who waits for
  # it (the last one first) and the monitor of the process that asks it
  @impl GenServer
  @spec init(keyword()) :: {:ok, map(), :hibernate}
  def init(opts) do
    table = :ets.new(Keyword.fetch!(opts, :name), [:named_table, :set, :public, read_concurrency: true])

    state = %{
      table: table,
      asked: %{},
      ask: Keyword.get_lazy(opts, :ask, fn -> gateway(Keyword.fetch!(opts, :game_server)) end),
      on_report: Keyword.get(opts, :on_report, fn _id, _slot, _report -> :ok end),
      kept_ms: Keyword.get(opts, :kept_ms, @kept_ms),
      clock: Keyword.get(opts, :clock, fn -> System.system_time(:millisecond) end)
    }

    {:ok, state, :hibernate}
  end

  defp gateway(client), do: &GameServerClient.pop_tracker(client, &1, &2, &3)

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()} | {:noreply, map()}
  def handle_call({:report, key}, from, state) do
    state = drop_old(state)

    case state.asked do
      %{^key => %{at: nil} = entry} -> {:noreply, put(state, key, %{entry | waiting: [from | entry.waiting]})}
      %{^key => entry} -> {:reply, {:kept, entry.token}, state}
      _not_asked -> {:noreply, put(state, key, start(state, key, from))}
    end
  end

  # The answer is in the table: who waits for it, the one who asked first at the front
  def handle_call({:answered, key}, _from, state) do
    entry = Map.fetch!(state.asked, key)
    _ = Process.send_after(self(), :old, state.kept_ms)
    {:reply, Enum.reverse(entry.waiting), put(state, key, %{entry | at: state.clock.(), waiting: []})}
  end

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map(), :hibernate}
  def handle_info(:old, state), do: {:noreply, drop_old(state), :hibernate}

  # Its process ended; without an answer: those who wait aren't left waiting, the next one asks anew
  def handle_info({:DOWN, monitor, :process, _pid, _reason}, state) do
    case Enum.find(state.asked, fn {_key, entry} -> entry.monitor == monitor and entry.at == nil end) do
      {key, entry} ->
        Enum.each(entry.waiting, &GenServer.reply(&1, unavailable()))
        {:noreply, %{state | asked: Map.delete(state.asked, key)}, :hibernate}

      nil ->
        {:noreply, state, :hibernate}
    end
  end

  def handle_info(_other, state), do: {:noreply, state, :hibernate}

  defp put(state, key, entry), do: %{state | asked: Map.put(state.asked, key, entry)}

  # Old answers go (a slot nobody looks at any more)
  defp drop_old(state) do
    before = state.clock.() - state.kept_ms
    {old, asked} = Map.split_with(state.asked, fn {_key, entry} -> old?(entry, before) end)
    Enum.each(old, fn {_key, entry} -> :ets.delete(state.table, entry.token) end)
    %{state | asked: asked}
  end

  defp old?(%{at: nil}, _before), do: false
  defp old?(%{at: at}, before), do: at <= before

  defp start(state, key, from) do
    logics = self()
    token = make_ref()
    %{table: table, ask: ask, on_report: on_report} = state

    {_pid, monitor} =
      spawn_monitor(fn ->
        {gave, report} = asked(ask, key)
        true = :ets.insert(table, {token, report})
        [first | others] = GenServer.call(logics, {:answered, key}, :infinity)
        Enum.each(others, &GenServer.reply(&1, report))
        :ok = if gave == :answered, do: heard(on_report, key, report), else: :ok
        GenServer.reply(first, report)
      end)

    %{token: token, at: nil, waiting: [from], monitor: monitor}
  end

  # The gateway's answer, or that there was none
  defp asked(ask, {id, slot, kind} = key) do
    {:answered, ask.(id, slot, kind == :background)}
  rescue
    problem -> no_answer(key, Exception.message(problem))
  catch
    :exit, reason -> no_answer(key, inspect(reason))
  end

  # The background asks every few seconds: its failures only for whoever looks for them
  defp no_answer({_id, _slot, kind} = key, why) do
    text = "The gateway's PopTracker for #{name(key)} didn't answer: #{why}"
    :ok = if kind == :background, do: Logger.debug(text), else: Logger.info(text)
    {:none, unavailable()}
  end

  defp heard(on_report, {id, slot, _kind} = key, report) do
    _ = on_report.(id, slot, report)
    :ok
  rescue
    problem -> Logger.debug("Could not keep the items of #{name(key)}: #{Exception.message(problem)}")
  catch
    :exit, reason -> Logger.debug("Could not keep the items of #{name(key)}: #{inspect(reason)}")
  end

  defp name({id, slot, :background}), do: "#{id}/#{slot}/background"
  defp name({id, slot, :viewer}), do: "#{id}/#{slot}"

  defp unavailable, do: %PopTrackerReport{status: :gateway_unavailable}
end
