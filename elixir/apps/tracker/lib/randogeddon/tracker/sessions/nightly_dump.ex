defmodule Randogeddon.Tracker.Sessions.NightlyDump do
  @moduledoc """
  How the server's nightly dump of the database stands, for the Administrators: its script writes each run's end into
  `nightly_dump`. A server without that script has no row: `:unknown`, which says nothing is wrong.
  """

  alias Randogeddon.Core.Database

  # A night left out: a day and a half without one
  @late_ms 36 * 60 * 60_000

  @typedoc "How it stands, and when the last good one was made (epoch ms)."
  @type stands :: {:ok | :failed | :late | :unknown, integer() | nil}

  @doc "How it stands at `now` (epoch ms)."
  @spec stands(integer()) :: stands()
  def stands(now \\ System.system_time(:millisecond)) do
    case Database.transaction(fn -> Database.rows("SELECT made_at, failed_at FROM nightly_dump", []) end) do
      [[made_at, failed_at]] -> {state(made_at, failed_at, now), made_at}
      [] -> {:unknown, nil}
    end
  end

  defp state(made_at, failed_at, _now) when failed_at != nil and (made_at == nil or failed_at > made_at), do: :failed
  defp state(made_at, _failed_at, now) when made_at != nil and now - made_at > @late_ms, do: :late
  defp state(nil, nil, _now), do: :unknown
  defp state(_made_at, _failed_at, _now), do: :ok
end
