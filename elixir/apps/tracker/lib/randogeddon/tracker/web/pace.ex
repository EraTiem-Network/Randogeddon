defmodule Randogeddon.Tracker.Web.Pace do
  @moduledoc """
  How fast each key (a user and what they ask for) may go (util/Pace.kt): `burst` calls at once, then one every
  `spacing_ms` (a bucket that fills again by one each `spacing_ms`). What a person does at a form passes; a loop is
  held to the spacing. In memory, a process's: a restart starts afresh.

  The tracker's (under this module's name) paces what a new session's form asks (SessionRoleRoutes.kt's
  `newSessionPace`): what it can use, an ID checked, YAMLs inspected, each the gateway's work; 30 at once, then one a
  second. The form's own pace never comes near it.
  """

  use GenServer

  @burst 30
  @spacing_ms 1000
  @many 10_000

  @doc "Starts it. Options: `name`, `burst` (30), `spacing_ms` (1000)."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    pace = {Keyword.get(opts, :burst, @burst), Keyword.get(opts, :spacing_ms, @spacing_ms)}
    GenServer.start_link(__MODULE__, pace, name: Keyword.get(opts, :name, __MODULE__))
  end

  @doc "Whether `key` may go on now (`now`: milliseconds since 1970), counted; `false`: too fast."
  @spec take(GenServer.server(), String.t(), integer()) :: boolean()
  def take(server, key, now \\ System.system_time(:millisecond)), do: GenServer.call(server, {:take, key, now})

  @impl GenServer
  @spec init({pos_integer(), pos_integer()}) :: {:ok, map()}
  def init({burst, spacing}), do: {:ok, %{burst: burst, spacing: spacing, buckets: %{}}}

  @impl GenServer
  @spec handle_call({:take, String.t(), integer()}, GenServer.from(), map()) :: {:reply, boolean(), map()}
  def handle_call({:take, key, now}, _from, state) do
    buckets = pruned(state, now)
    {_tokens, at} = bucket = Map.get(buckets, key, {state.burst, now})
    tokens = filled(bucket, now, state)
    taken = tokens >= 1
    left = if taken, do: tokens - 1, else: tokens
    {:reply, taken, %{state | buckets: Map.put(buckets, key, {left, max(at, now)})}}
  end

  # Now and then, the keys that have filled up again go
  defp pruned(%{buckets: buckets} = state, now) do
    if map_size(buckets) > @many,
      do: Map.reject(buckets, fn {_key, bucket} -> filled(bucket, now, state) >= state.burst end),
      else: buckets
  end

  defp filled({tokens, at}, now, state), do: min(state.burst, tokens + max(now - at, 0) / state.spacing)
end
