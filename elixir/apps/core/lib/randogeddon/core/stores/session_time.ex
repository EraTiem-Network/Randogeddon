defmodule Randogeddon.Core.Stores.SessionTime do
  @moduledoc """
  The running time of each seed's game server, kept by the gateway: `started/2` when MultiServer accepts clients,
  `tick/3` while it runs, `stopped/2` when it ends; times it was stopped don't count (SessionStores.kt's
  `SessionTimeStore`). Its role may update `sessions`' `run_time_ms` and `counted_until` alone (GatewayRole.kt).

  The tables keep their times without a zone, as UTC (Tables.kt): written and read here as `NaiveDateTime` in UTC; a
  `DateTime` given is taken in UTC.
  """

  alias Randogeddon.Core.Database

  defmodule RunTime do
    @moduledoc """
    How long a seed's game server has run: `run_time_ms` up to `counted_until` (UTC), which is `nil` while it isn't
    running (SessionStores.kt's `SessionTime`).
    """

    @enforce_keys [:run_time_ms, :counted_until]
    defstruct [:run_time_ms, :counted_until]

    @type t :: %__MODULE__{run_time_ms: integer(), counted_until: NaiveDateTime.t() | nil}
  end

  @type time :: NaiveDateTime.t() | DateTime.t()

  @counted "SELECT run_time_ms, counted_until FROM sessions WHERE seed_name = $1 FOR UPDATE"
  @count "UPDATE sessions SET run_time_ms = $2, counted_until = $3 WHERE seed_name = $1"

  @doc "The count of `seed_name` starts at `now`. Nothing for a seed that is no session (any more)."
  @spec started(String.t(), time()) :: :ok
  def started(seed_name, now \\ NaiveDateTime.utc_now()) do
    at = stored(now)

    Database.transaction(fn ->
      _ = Database.rows("UPDATE sessions SET counted_until = $2 WHERE seed_name = $1", [seed_name, at])
      :ok
    end)
  end

  @doc """
  Adds the time since the last count; `running` false ends the count. The session's row is locked from the read to
  the write: a tick and the stop at the same moment count one after the other, the stop is the last word. Each time
  in milliseconds cut as Java's `Instant.toEpochMilli` does; a clock that went back counts nothing.
  """
  @spec tick(String.t(), time(), boolean()) :: :ok
  def tick(seed_name, now \\ NaiveDateTime.utc_now(), running \\ true) do
    at = stored(now)

    Database.transaction(fn ->
      case Database.rows(@counted, [seed_name]) do
        [[run_time_ms, %NaiveDateTime{} = since]] ->
          added = max(epoch_millis(at) - epoch_millis(since), 0)
          _ = Database.rows(@count, [seed_name, run_time_ms + added, if(running, do: at)])
          :ok

        _ ->
          :ok
      end
    end)
  end

  @doc "The count of `seed_name` ends at `now`, its time added."
  @spec stopped(String.t(), time()) :: :ok
  def stopped(seed_name, now \\ NaiveDateTime.utc_now()), do: tick(seed_name, now, false)

  @doc """
  After the gateway itself ended without counting (killed): what was counted stays, the open stretch is dropped, since
  nobody knows how long the server really ran after the last count. Not at the start while the Kotlin gateway runs on
  the same database: it would end that one's counts.
  """
  @spec drop_open_counts() :: :ok
  def drop_open_counts do
    Database.transaction(fn ->
      _ = Database.rows("UPDATE sessions SET counted_until = NULL WHERE counted_until IS NOT NULL")
      :ok
    end)
  end

  @doc "How long `seed_name`'s game server has run; `nil`: no such session (the tracker's)."
  @spec of(String.t()) :: RunTime.t() | nil
  def of(seed_name) do
    Database.transaction(fn ->
      case Database.rows("SELECT run_time_ms, counted_until FROM sessions WHERE seed_name = $1", [seed_name]) do
        [[run_time_ms, counted_until]] -> %RunTime{run_time_ms: run_time_ms, counted_until: counted_until}
        [] -> nil
      end
    end)
  end

  @doc "Every seed's time, by its name, in one read (the tracker's refresh of all sessions)."
  @spec all() :: %{optional(String.t()) => RunTime.t()}
  def all do
    Database.transaction(fn ->
      "SELECT seed_name, run_time_ms, counted_until FROM sessions"
      |> Database.rows()
      |> Map.new(fn [seed, run_time_ms, counted_until] ->
        {seed, %RunTime{run_time_ms: run_time_ms, counted_until: counted_until}}
      end)
    end)
  end

  @doc "`time` as the tables keep it: UTC without a zone, to the microsecond."
  @spec stored(time()) :: NaiveDateTime.t()
  def stored(%DateTime{} = time) do
    time |> DateTime.to_unix(:microsecond) |> DateTime.from_unix!(:microsecond) |> DateTime.to_naive()
  end

  def stored(%NaiveDateTime{} = time), do: NaiveDateTime.truncate(time, :microsecond)

  defp epoch_millis(%NaiveDateTime{} = time) do
    time |> DateTime.from_naive!("Etc/UTC") |> DateTime.to_unix(:millisecond)
  end
end
