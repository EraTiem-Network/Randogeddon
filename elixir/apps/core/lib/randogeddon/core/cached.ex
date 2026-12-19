defmodule Randogeddon.Core.Cached do
  @moduledoc """
  What a loader gives, asked again once it is older than its age (the Kotlin gateway's Cached.kt): a setting the
  tracker changes, read at most every 30 s. One load at a time: callers meanwhile wait for its value. A load that
  fails isn't kept; its caller gets the failure, the next caller loads again.
  """

  use GenServer

  @typedoc """
  `:name`, `:max_age` (milliseconds), `:load` (the loader, run in the cache's process) and `:clock` (milliseconds of a
  monotonic clock; the tests give their own).
  """
  @type option ::
          {:name, GenServer.name()}
          | {:max_age, non_neg_integer()}
          | {:load, (-> term())}
          | {:clock, (-> integer())}

  # Longer than a load may take: a database that doesn't answer ends its statement after 20 s, three times
  @call_timeout 90_000

  @doc "A cache; `:max_age` and `:load` must be given."
  @spec start_link([option()]) :: GenServer.on_start()
  def start_link(options) do
    {name, options} = Keyword.pop(options, :name)
    GenServer.start_link(__MODULE__, options, if(name, do: [name: name], else: []))
  end

  @doc "The value, loaded when there is none younger than the age; a failed load is raised here."
  @spec get(GenServer.server()) :: term()
  def get(server) do
    case GenServer.call(server, :get, @call_timeout) do
      {:ok, value} -> value
      {:failed, kind, reason, stacktrace} -> :erlang.raise(kind, reason, stacktrace)
    end
  end

  @impl GenServer
  @spec init(keyword()) :: {:ok, map()}
  def init(options) do
    {:ok,
     %{
       max_age: Keyword.fetch!(options, :max_age),
       load: Keyword.fetch!(options, :load),
       clock: Keyword.get(options, :clock, fn -> System.monotonic_time(:millisecond) end),
       value: nil
     }}
  end

  @impl GenServer
  @spec handle_call(:get, GenServer.from(), map()) :: {:reply, term(), map()}
  def handle_call(:get, _from, state) do
    case state.value do
      {at, value} -> if state.clock.() - at < state.max_age, do: {:reply, {:ok, value}, state}, else: load(state)
      nil -> load(state)
    end
  end

  # The time is taken after the load, as Cached.kt marks it
  defp load(state) do
    value = state.load.()
    {:reply, {:ok, value}, %{state | value: {state.clock.(), value}}}
  catch
    kind, reason -> {:reply, {:failed, kind, reason, __STACKTRACE__}, state}
  end
end
