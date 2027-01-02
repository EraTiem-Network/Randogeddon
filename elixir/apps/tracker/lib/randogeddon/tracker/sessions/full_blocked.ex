defmodule Randogeddon.Tracker.Sessions.FullBlocked do
  @moduledoc """
  The sessions' full lookups of what blocks a check or where an item lies: one at a time per session, known by what it
  asks (`t:question/0`). Such a lookup can take minutes, so whoever asks gets where it stands and asks again (`ask/4`)
  until the answer is there. The first to find it done gets it, whatever was checked or received while it was worked out
  (in a session being played that is always something); from then on it is kept for 2 minutes for the same question in
  the state it was first given for (after a release, a check or an item it is asked anew), and a new question replaces
  it at once. While one is worked out the session's other questions to its logic are held back (`running?/2`): the logic
  answers one question at a time.

  A lookup is a process of its own: it has the logic asked in another (whose answer goes straight into this process's
  table, ETS) and looks every 2 s whether the session and its logic are still there; when not, or when its session ends
  (`cancel/2`), it ends without an answer. The tracker's own connection doesn't matter to it. Whoever asked can stop it
  (`stop/3`): the others who ask for it are told so once. This process only knows where each one stands, and sleeps in
  between.

  Its options: `name` (its name and its table's), `kept_ms`, `look_ms`, `clock` (epoch ms).
  """

  use GenServer

  require Logger

  # At most how long the logic works a chain resolved fully out, as the one who asks is told (`logic_run.py`'s
  # BLOCKED_FULL_SECONDS)
  @most_seconds 300
  @kept_ms 2 * 60_000
  @look_ms 2_000
  # How long a stop may take: the logic is told (the gateway's few seconds), then it is over
  @stop_ms 20_000

  @typedoc """
  What a full lookup asks: what blocks the slot's check of that name (`item` `false`), or where its item of that name
  still lies. Whether the checks' names are shown isn't part of it: they are put in when the answer is given.
  """
  @type question :: %{item: boolean(), slot: integer(), name: String.t()}

  @typedoc """
  A question by someone (`who`, an account's ID); `asked`: the question to the logic as the session's state makes it now
  (every slot's items and checked locations, the keys found).
  """
  @type asking :: %{question: question(), asked: term(), who: String.t()}

  @typedoc """
  What a lookup runs: `start` asks the logic (`nil`: no answer), `alive` says whether its session and logic are still
  there, `stop` has the logic stop working on it, `afterwards` is called once right after it is done, with an answer or
  not.
  """
  @type jobs :: %{start: (-> term() | nil), alive: (-> boolean()), stop: (-> any()), afterwards: (-> any())}

  @typedoc """
  Where a lookup stands, for the one who asks: worked out for so many seconds so far, the answer (each with whether they
  hear of this lookup the first time), ended without one, stopped by someone else, or another question's still being
  worked out.
  """
  @type stands ::
          {:working, non_neg_integer(), boolean()} | {:done, term(), boolean()} | :no_answer | :stopped | :busy

  @doc "At most how many seconds the logic works on a full lookup, as the one who asks is told."
  @spec most_seconds() :: pos_integer()
  def most_seconds, do: @most_seconds

  @doc "Starts it (see the options above)."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, Keyword.put(opts, :name, name), name: name)
  end

  @doc """
  The question `asking` about session `id`: no lookup of it yet (or one kept too long, a done one of another question,
  or one whose answer was given before for another state than now's) -> it starts with `jobs`; one of it -> where it
  stands; one of another question still worked out -> `:busy`. An end without an answer is told once, then it goes.
  """
  @spec ask(atom(), String.t(), asking(), jobs()) :: stands()
  def ask(full, id, asking, jobs) do
    # Only whether the state is the same matters: a digest of the question instead of every slot's items
    digest = :crypto.hash(:sha256, :erlang.term_to_binary(asking.asked, [:deterministic]))

    case GenServer.call(full, {:ask, id, %{asking | asked: digest}, jobs}) do
      {:done, token, first} -> done(full, id, asking, jobs, {token, first})
      stands -> stands
    end
  end

  defp done(full, id, asking, jobs, {token, first}) do
    case :ets.lookup(full, token) do
      [{^token, answer}] -> {:done, answer, first}
      # Another question took its place just now
      [] -> ask(full, id, asking, jobs)
    end
  end

  @doc "A full lookup of session `id` is being worked out now: its other questions to its logic wait."
  @spec running?(atom(), String.t()) :: boolean()
  def running?(full \\ __MODULE__, id) do
    :ets.member(full, {:running, id})
  rescue
    ArgumentError -> false
  end

  @doc "There is a lookup of session `id` for `question`: worked out now, or kept."
  @spec known?(atom(), String.t(), question()) :: boolean()
  def known?(full, id, question), do: GenServer.call(full, {:known, id, question})

  @doc "The lookup of session `id` being worked out ends without an answer (the session ends)."
  @spec cancel(atom(), String.t()) :: :ok
  def cancel(full \\ __MODULE__, id), do: if(running?(full, id), do: GenServer.cast(full, {:cancel, id}), else: :ok)

  @doc """
  Stops the lookup of session `id` being worked out, for the person `who`; back once its other questions can be asked.
  `false`: none is being worked out.
  """
  @spec stop(atom(), String.t(), String.t()) :: boolean()
  def stop(full, id, who), do: GenServer.call(full, {:stop, id, who}, @stop_ms)

  @doc """
  Waits until session `id`'s lookup is done (with an answer or not) and what waited for it was asked; for the tests.
  """
  @spec settled(atom(), String.t()) :: :ok
  def settled(full \\ __MODULE__, id), do: GenServer.call(full, {:settled, id})

  # ------------------------------------------------------------------------------------------------- the process

  # `lookups`: each session's: its question, when it started and was done (`nil`: not yet), whether there is an answer
  # (in the table, at its token), the state it was first given for, who has heard of it (for the tracker's log: once
  # per person and lookup), its process (`nil` once it ended) and who waits for that (`settled/2`)
  @impl GenServer
  @spec init(keyword()) :: {:ok, map(), :hibernate}
  def init(opts) do
    state = %{
      table: :ets.new(Keyword.fetch!(opts, :name), [:named_table, :set, :public, read_concurrency: true]),
      lookups: %{},
      kept_ms: Keyword.get(opts, :kept_ms, @kept_ms),
      look_ms: Keyword.get(opts, :look_ms, @look_ms),
      clock: Keyword.get(opts, :clock, fn -> System.system_time(:millisecond) end)
    }

    {:ok, state, :hibernate}
  end

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) ::
          {:reply, term(), map()} | {:reply, term(), map(), :hibernate} | {:noreply, map()}
  def handle_call({:ask, id, asking, jobs}, _from, state) do
    at = state.clock.()
    lookup = Map.get(state.lookups, id)
    {told, state} = told(standing(lookup, asking, at, state.kept_ms), state, {id, asking, at}, lookup, jobs)
    {:reply, told, state, :hibernate}
  end

  def handle_call({:known, id, question}, _from, state),
    do: {:reply, match?(%{^id => %{question: ^question}}, state.lookups), state}

  # The answer (if there is one) is in the table
  def handle_call({:done, id, token}, _from, state), do: {:reply, :ok, ended(state, id, token)}

  def handle_call({:stop, id, who}, from, state) do
    case state.lookups do
      %{^id => %{done_at: nil, process: {pid, _monitor}} = lookup} ->
        _ = send(pid, :stop)
        heard = List.delete(lookup.heard, who)
        {:noreply, put(state, id, %{lookup | stopped: true, heard: heard, stopping: [from | lookup.stopping]})}

      _done ->
        {:reply, false, state}
    end
  end

  def handle_call({:settled, id}, from, state) do
    case state.lookups do
      %{^id => %{process: process} = lookup} when process != nil ->
        {:noreply, put(state, id, %{lookup | waiting: [from | lookup.waiting]})}

      _settled ->
        {:reply, :ok, state}
    end
  end

  @impl GenServer
  @spec handle_cast(term(), map()) :: {:noreply, map()}
  def handle_cast({:cancel, id}, state) do
    case state.lookups do
      %{^id => %{done_at: nil, process: {pid, _monitor}}} -> true = Process.exit(pid, :kill)
      _done -> true
    end

    {:noreply, state}
  end

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map(), :hibernate}
  def handle_info({:DOWN, monitor, :process, _pid, _reason}, state) do
    case Enum.find(state.lookups, fn {_id, lookup} -> match?({_, ^monitor}, lookup.process) end) do
      {id, lookup} -> {:noreply, state |> ended(id, lookup.token) |> process_gone(id), :hibernate}
      nil -> {:noreply, state, :hibernate}
    end
  end

  # It was kept long enough (unless another took its place)
  def handle_info({:forget, id, token}, state) do
    case state.lookups do
      %{^id => %{token: ^token} = lookup} -> {:noreply, forget(state, id, lookup), :hibernate}
      _other -> {:noreply, state, :hibernate}
    end
  end

  def handle_info(_other, state), do: {:noreply, state, :hibernate}

  # Where `lookup` stands for the question `asking`
  defp standing(nil, _asking, _at, _kept_ms), do: :new
  defp standing(%{done_at: nil, question: question}, %{question: question}, _at, _kept_ms), do: :working
  defp standing(%{done_at: nil}, _asking, _at, _kept_ms), do: :busy

  defp standing(lookup, asking, at, kept_ms) do
    cond do
      lookup.question != asking.question or at - lookup.done_at >= kept_ms -> :new
      # Who stopped it, or never heard of it, asks anew
      lookup.stopped -> if asking.who in lookup.heard, do: :stopped, else: :new
      not lookup.answered -> :no_answer
      # Given before, for another state than now's: something was checked or received since (a release, say)
      lookup.given_for not in [nil, asking.asked] -> :new
      true -> :done
    end
  end

  defp told(:busy, state, _asked, _lookup, _jobs), do: {:busy, state}
  defp told(:no_answer, state, {id, _asking, _at}, lookup, _jobs), do: {:no_answer, forget(state, id, lookup)}

  # Each of the others is told once
  defp told(:stopped, state, {id, asking, _at}, lookup, _jobs),
    do: {:stopped, put(state, id, %{lookup | heard: List.delete(lookup.heard, asking.who)})}

  defp told(:working, state, {id, asking, at}, lookup, _jobs) do
    {first, lookup} = heard(lookup, asking.who)
    {{:working, div(at - lookup.started, 1000), first}, put(state, id, lookup)}
  end

  # The first to find it done gets it whatever changed while it was worked out; it is kept for that state
  defp told(:done, state, {id, asking, _at}, lookup, _jobs) do
    {first, lookup} = heard(lookup, asking.who)
    {{:done, lookup.token, first}, put(state, id, %{lookup | given_for: asking.asked})}
  end

  defp told(:new, state, {id, asking, at}, lookup, jobs) do
    state = if lookup, do: forget(state, id, lookup), else: state
    token = make_ref()
    true = :ets.insert(state.table, {{:running, id}, token})

    started = %{
      question: asking.question,
      token: token,
      started: at,
      done_at: nil,
      answered: false,
      stopped: false,
      stopping: [],
      given_for: nil,
      heard: [asking.who],
      process: start(state, id, token, jobs),
      waiting: []
    }

    {{:working, 0, true}, put(state, id, started)}
  end

  defp heard(lookup, who) do
    if who in lookup.heard, do: {false, lookup}, else: {true, %{lookup | heard: [who | lookup.heard]}}
  end

  defp put(state, id, lookup), do: %{state | lookups: Map.put(state.lookups, id, lookup)}

  # Done, with an answer or not (a process that never got that far, or was ended, is done all the same)
  defp ended(state, id, token) do
    case state.lookups do
      %{^id => %{token: ^token, done_at: nil} = lookup} ->
        true = :ets.delete(state.table, {:running, id})
        _ = Process.send_after(self(), {:forget, id, token}, state.kept_ms)
        Enum.each(lookup.stopping, &GenServer.reply(&1, true))
        answered = :ets.member(state.table, token)
        put(state, id, %{lookup | done_at: state.clock.(), answered: answered, stopping: []})

      _done ->
        state
    end
  end

  # Its process ended: what waited for the lookup was asked
  defp process_gone(state, id) do
    lookup = Map.fetch!(state.lookups, id)
    Enum.each(lookup.waiting, &GenServer.reply(&1, :ok))
    put(state, id, %{lookup | process: nil, waiting: []})
  end

  # It goes with its answer (what waited for it may still be being asked: that goes on)
  defp forget(state, id, lookup) do
    true = :ets.delete(state.table, lookup.token)
    Enum.each(lookup.waiting, &GenServer.reply(&1, :ok))
    %{state | lookups: Map.delete(state.lookups, id)}
  end

  # ------------------------------------------------------------------------------------------- a lookup's process

  defp start(state, id, token, jobs) do
    full = self()
    %{table: table, look_ms: look_ms} = state

    spawn_monitor(fn ->
      _was = Process.flag(:trap_exit, true)
      asking = spawn_link(fn -> answer(table, token, id, jobs.start) end)
      :ok = wait(asking, jobs, look_ms)
      :ok = GenServer.call(full, {:done, id, token}, :infinity)
      _ = safely(jobs.afterwards, :ok, "ask what waited for a full lookup")
    end)
  end

  # In the process that asks the logic
  defp answer(table, token, id, start) do
    case start.() do
      nil -> true
      answer -> :ets.insert(table, {token, answer})
    end
  rescue
    problem ->
      Logger.warning("A full lookup of #{id} ended without an answer: #{Exception.message(problem)}")
      true
  end

  # Until the logic answered, the lookup is stopped, or the session or its logic ended
  defp wait(asking, jobs, look_ms) do
    receive do
      {:EXIT, ^asking, _reason} ->
        :ok

      :stop ->
        _ = safely(jobs.stop, :ok, "stop a full lookup")
        give_up(asking)
    after
      look_ms ->
        alive = safely(jobs.alive, false, "look after a full lookup")
        if alive, do: wait(asking, jobs, look_ms), else: give_up(asking)
    end
  end

  defp give_up(asking) do
    true = Process.exit(asking, :kill)

    receive do
      {:EXIT, ^asking, _reason} -> :ok
    end
  end

  defp safely(fun, fallback, what) do
    fun.()
  rescue
    problem ->
      Logger.debug("Could not #{what}: #{Exception.message(problem)}")
      fallback
  catch
    :exit, reason ->
      Logger.debug("Could not #{what}: #{inspect(reason)}")
      fallback
  end
end
