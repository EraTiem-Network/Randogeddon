defmodule Randogeddon.Tracker.Accounts.Counts do
  @moduledoc """
  How many times something happened for each key within a window (Limits.kt's `Counts`): a value, kept by the process
  that counts (`LoginAttempts`, `MailLimits`); in memory, so a restart starts afresh. Times in milliseconds. At 10,000
  keys the ones nothing recent is left of go, and the next tidying waits until twice as many as are left (many keys
  that are all recent aren't looked through at every add).
  """

  @prune_from 10_000

  @enforce_keys [:window]
  defstruct [:window, times: %{}, prune_at: @prune_from]

  @type t :: %__MODULE__{
          window: pos_integer(),
          times: %{optional(String.t()) => :queue.queue(integer())},
          prune_at: pos_integer()
        }

  @doc "Counts within `window_ms`."
  @spec new(pos_integer()) :: t()
  def new(window_ms), do: %__MODULE__{window: window_ms}

  @doc "How often `key` counted within the window before `now`; the counts with what is older taken away."
  @spec of(t(), String.t(), integer()) :: {non_neg_integer(), t()}
  def of(%__MODULE__{} = counts, key, now) do
    counts = recent(counts, key, now)
    {counts.times |> Map.get(key, :queue.new()) |> :queue.len(), counts}
  end

  @doc "Counts `key` at `now`."
  @spec add(t(), String.t(), integer()) :: t()
  def add(%__MODULE__{} = counts, key, now) do
    counts =
      if map_size(counts.times) >= counts.prune_at do
        pruned = counts.times |> Map.keys() |> Enum.reduce(counts, &recent(&2, &1, now))
        %{pruned | prune_at: max(@prune_from, map_size(pruned.times) * 2)}
      else
        counts
      end

    times = Map.update(counts.times, key, :queue.from_list([now]), &:queue.in(now, &1))
    %{counts | times: times}
  end

  defp recent(counts, key, now) do
    case Map.fetch(counts.times, key) do
      {:ok, queue} ->
        left = drop_old(queue, now - counts.window)
        times = if :queue.is_empty(left), do: Map.delete(counts.times, key), else: Map.put(counts.times, key, left)
        %{counts | times: times}

      :error ->
        counts
    end
  end

  defp drop_old(queue, oldest) do
    case :queue.peek(queue) do
      {:value, time} when time <= oldest -> queue |> :queue.drop() |> drop_old(oldest)
      _ -> queue
    end
  end
end
