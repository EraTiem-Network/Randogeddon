defmodule Randogeddon.Core.Stores.SessionSnapshots do
  @moduledoc """
  What the sessions' dashboards show, kept by the tracker (SessionStores.kt's `SessionSnapshotStore`): while a session
  runs the last it knew (`save_live/5`: shown while its game server doesn't run), once it finished its archive
  (`save_final/3`). A live one never replaces an archive; reopening a session makes its archive live again
  (`reopen/1`). Also the state the session's events are replayed onto (`baseline/1`): once the tracker's history file
  from before, then what `save_live/5` kept with it. By the session's public ID; the gateway's role reads nothing of it.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.AccountRows

  defmodule Snapshot do
    @moduledoc """
    A session's snapshot as it was kept: its JSON, whether it is the final one (the archive), and when (epoch
    milliseconds) (SessionStores.kt's `SessionSnapshot`).
    """

    @enforce_keys [:json, :final, :at_ms]
    defstruct [:json, :final, :at_ms]

    @type t :: %__MODULE__{json: String.t(), final: boolean(), at_ms: integer()}
  end

  @save_live "UPDATE session_snapshots SET at_ms = $2, snapshot = $3 WHERE session = $1 AND final = false"
  @save_live_state "UPDATE session_snapshots SET at_ms = $2, snapshot = $3, baseline = $4, events_until = $5 " <>
                     "WHERE session = $1 AND final = false"
  @insert_live "INSERT INTO session_snapshots (session, at_ms, snapshot, baseline, events_until) " <>
                 "VALUES ($1, $2, $3, $4, $5) ON CONFLICT DO NOTHING"
  @write_final "UPDATE session_snapshots SET at_ms = $2, final = true, snapshot = $3 WHERE session = $1"
  @insert_final "INSERT INTO session_snapshots (session, at_ms, final, snapshot) VALUES ($1, $2, true, $3) " <>
                  "ON CONFLICT DO NOTHING"

  @doc "`session`'s snapshot; `nil`: none yet (a row with only the history of before has none)."
  @spec of(String.t()) :: Snapshot.t() | nil
  def of(session) do
    Database.transaction(fn ->
      case Database.rows("SELECT snapshot, final, at_ms FROM session_snapshots WHERE session = $1", [session]) do
        [[json, final, at_ms]] when is_binary(json) -> %Snapshot{json: json, final: final, at_ms: at_ms}
        _none -> nil
      end
    end)
  end

  @doc "Every final snapshot (archive), by session."
  @spec finals() :: %{optional(String.t()) => String.t()}
  def finals do
    Database.transaction(fn ->
      "SELECT session, snapshot FROM session_snapshots WHERE final = true AND snapshot IS NOT NULL"
      |> Database.rows()
      |> Map.new(fn [session, json] -> {session, json} end)
    end)
  end

  @doc """
  `session`'s live snapshot; `false`: not written, it has its archive already. With `state`: the state its events
  are replayed onto from now on, heard up to the event `events_until` (a restart replays only the ones after it).
  Decided by the database, in one statement each: an archive written at the same moment is never overwritten.
  """
  @spec save_live(String.t(), integer(), String.t(), String.t() | nil, integer() | nil) :: boolean()
  def save_live(session, at_ms, json, state \\ nil, events_until \\ nil) do
    Database.transaction(fn ->
      updated =
        if state == nil,
          do: AccountRows.count(@save_live, [session, at_ms, json]),
          else: AccountRows.count(@save_live_state, [session, at_ms, json, state, events_until])

      # None yet: made; one there now (an archive) stays
      updated > 0 or AccountRows.count(@insert_live, [session, at_ms, json, state, events_until]) > 0
    end)
  end

  @doc "`session`'s archive: it finished."
  @spec save_final(String.t(), integer(), String.t()) :: :ok
  def save_final(session, at_ms, json), do: Database.transaction(fn -> write_final(session, at_ms, json) end)

  @doc """
  `session`'s archive, written over whatever it had, or made; inside a transaction (`save_final/3`, and a session's
  finish with its archive). A live one made at the same moment is written over after all.
  """
  @spec write_final(String.t(), integer(), String.t()) :: :ok
  def write_final(session, at_ms, json) do
    params = [session, at_ms, json]

    _ =
      if AccountRows.count(@write_final, params) == 0 and AccountRows.count(@insert_final, params) == 0,
        do: AccountRows.count(@write_final, params)

    :ok
  end

  @doc "`session` is reopened: its archive is its live snapshot from now on."
  @spec reopen(String.t()) :: :ok
  def reopen(session), do: run("UPDATE session_snapshots SET final = false WHERE session = $1", [session])

  @doc "The state `session`'s events are replayed onto; `nil`: none."
  @spec baseline(String.t()) :: String.t() | nil
  def baseline(session), do: column("baseline", session)

  @doc "Up to which event the state of `baseline/1` was heard; `nil`: not known (none, or the history file of before)."
  @spec events_until(String.t()) :: integer() | nil
  def events_until(session), do: column("events_until", session)

  @doc "Keeps `json` as `session`'s history from before (once: one that is there stays)."
  @spec import_baseline(String.t(), integer(), String.t()) :: :ok
  def import_baseline(session, at_ms, json) do
    update = "UPDATE session_snapshots SET baseline = $2 WHERE session = $1 AND baseline IS NULL"
    insert = "INSERT INTO session_snapshots (session, at_ms, baseline) VALUES ($1, $2, $3) ON CONFLICT DO NOTHING"

    Database.transaction(fn ->
      _ = if AccountRows.count(update, [session, json]) == 0, do: AccountRows.count(insert, [session, at_ms, json])
      :ok
    end)
  end

  @doc "`session`'s snapshot goes (it goes with the session anyway: V29)."
  @spec delete(String.t()) :: :ok
  def delete(session), do: run("DELETE FROM session_snapshots WHERE session = $1", [session])

  defp column(name, session) do
    Database.transaction(fn ->
      case Database.rows("SELECT #{name} FROM session_snapshots WHERE session = $1", [session]) do
        [[value]] -> value
        [] -> nil
      end
    end)
  end

  defp run(statement, params) do
    Database.transaction(fn ->
      _ = Database.rows(statement, params)
      :ok
    end)
  end
end
