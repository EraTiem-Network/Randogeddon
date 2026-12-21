defmodule Randogeddon.Gateway.Minecraft.FinishedSessions do
  @moduledoc """
  Whether a session is finished (Minecraft.kt's `FinishedSessions`), as `finished` says, asked again only once `again`
  ms have passed since the session was last found not finished: the servers are looked at every few seconds, each
  session's question goes to the database. A finished one is asked every time (its servers are stopped, and it may be
  reopened).

  When each session was last found not finished is kept in an ETS table of the caller's (`{{:unfinished, id}, time}`):
  `Randogeddon.Gateway.Minecraft`'s.
  """

  @again 30_000

  @doc "How long a session found not finished counts as not finished (ms), before the database is asked again."
  @spec again() :: pos_integer()
  def again, do: @again

  @doc "Whether session `id` is finished, at `now` (ms)."
  @spec of(:ets.table(), String.t(), (String.t() -> boolean()), non_neg_integer(), integer()) :: boolean()
  def of(table, id, finished, again \\ @again, now \\ System.system_time(:millisecond)) do
    case :ets.lookup(table, {:unfinished, id}) do
      [{_key, at}] when now - at < again -> false
      _other -> ask(table, id, finished, now)
    end
  end

  defp ask(table, id, finished, now) do
    if finished.(id) == true do
      true = :ets.delete(table, {:unfinished, id})
      true
    else
      true = :ets.insert(table, {{:unfinished, id}, now})
      false
    end
  end

  @doc "Session `id` is deleted: it is asked anew (for a new session of its ID)."
  @spec forget(:ets.table(), String.t()) :: :ok
  def forget(table, id) do
    true = :ets.delete(table, {:unfinished, id})
    :ok
  end
end
