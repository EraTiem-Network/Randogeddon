defmodule Randogeddon.Tracker.Web.RateLimits do
  @moduledoc """
  The rate limits per client address: the logins (`:login`, 5 a minute), the watch pages (`:watch`, 60 a minute) and
  their avatars (`:watch_image`, 300 a minute), and the provider's login (`:sso`, 30 a minute), each counted by the
  address the request came from (`Randogeddon.Tracker.Web.ClientAddresses`), the same count for every route of its name;
  and per account the avatars uploaded (`:avatar`, 10 an hour). A count starts with its first request and holds `limit`
  of them until its time is over, then starts again.

  A route's pipeline takes from them by `Randogeddon.Tracker.Web.RateLimit`.

  The counts are a process's (`start_link/1`, by default under this module's name), in memory.
  """

  use GenServer

  @minute_ms 60 * 1000

  @hour_ms 60 * @minute_ms

  @limits %{
    login: {5, @minute_ms},
    watch: {60, @minute_ms},
    watch_image: {300, @minute_ms},
    sso: {30, @minute_ms},
    avatar: {10, @hour_ms}
  }

  # Counts whose time is over are taken away now and then, so a crowd of addresses doesn't stay in memory
  @sweep_ms 10 * @minute_ms

  @typedoc "A rate limit's name."
  @type name :: :login | :watch | :watch_image | :sso | :avatar

  @typedoc "What a request gets: let through (with what is left), or refused (with how long to wait)."
  @type answer ::
          {:ok, limit :: pos_integer(), remaining :: non_neg_integer(), reset_ms :: integer()}
          | {:refused, wait_ms :: non_neg_integer()}

  @doc "The limits by their names: how many requests in how many milliseconds."
  @spec limits() :: %{name() => {pos_integer(), pos_integer()}}
  def limits, do: @limits

  @doc "Starts the counts; `name:` the process's name (default: this module's); `limits:` others than `limits/0`."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(options \\ []) do
    limits = Keyword.get(options, :limits, @limits)
    GenServer.start_link(__MODULE__, limits, name: Keyword.get(options, :name, __MODULE__))
  end

  @doc "Takes one request of the limit `name` for the client (or account) `key` (`now`: milliseconds since 1970)."
  @spec take(GenServer.server(), name(), String.t(), integer()) :: answer()
  def take(server, name, key, now \\ System.system_time(:millisecond)) do
    GenServer.call(server, {:take, name, key, now})
  end

  @impl GenServer
  @spec init(map()) :: {:ok, map()}
  def init(limits) do
    _ = :timer.send_interval(@sweep_ms, :sweep)
    {:ok, %{limits: limits, counts: %{}}}
  end

  @impl GenServer
  @spec handle_call({:take, name(), String.t(), integer()}, GenServer.from(), map()) :: {:reply, answer(), map()}
  def handle_call({:take, name, key, now}, _from, state) do
    {limit, period} = Map.fetch!(state.limits, name)
    {used, start} = current(Map.get(state.counts, {name, key}), now, period)
    reset = start + period

    if used >= limit do
      {:reply, {:refused, max(reset - now, 0)}, state}
    else
      counts = Map.put(state.counts, {name, key}, {used + 1, start})
      {:reply, {:ok, limit, limit - used - 1, reset}, %{state | counts: counts}}
    end
  end

  @impl GenServer
  @spec handle_info(:sweep, map()) :: {:noreply, map()}
  def handle_info(:sweep, state) do
    now = System.system_time(:millisecond)

    counts =
      Map.reject(state.counts, fn {{name, _key}, {_used, start}} ->
        {_limit, period} = Map.fetch!(state.limits, name)
        start + period <= now
      end)

    {:noreply, %{state | counts: counts}}
  end

  # The count of its time, or a new one when that is over (or there was none)
  defp current({used, start}, now, period) when now < start + period, do: {used, start}
  defp current(_over, now, _period), do: {0, now}
end
