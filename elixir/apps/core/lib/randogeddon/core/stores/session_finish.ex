defmodule Randogeddon.Core.Stores.SessionFinish do
  @moduledoc """
  Finishing and reopening sessions; the tracker decides when, the gateway only asks whether one is finished
  (SessionStores.kt's `SessionFinishStore`: the gateway's role reads `of/1` alone, the rest is the tracker's). The
  times are UTC without a zone (`NaiveDateTime`); a `DateTime` given is taken in UTC.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.AccountRows
  alias Randogeddon.Core.Stores.SessionRows
  alias Randogeddon.Core.Stores.SessionSnapshots

  defmodule FinishState do
    @moduledoc """
    Whether a session is finished (`finished_at`), by whom (`nil`: by itself), when it finishes by itself (`due_at`),
    whether its auto-deletion is disabled (`keep`), and since when its retention counts (`retained_since`)
    (SessionStores.kt's `FinishState`). The times are UTC.
    """

    @enforce_keys [:finished_at, :finished_by, :due_at, :keep]
    defstruct [:finished_at, :finished_by, :due_at, :keep, retained_since: nil]

    @type t :: %__MODULE__{
            finished_at: NaiveDateTime.t() | nil,
            finished_by: String.t() | nil,
            due_at: NaiveDateTime.t() | nil,
            keep: boolean(),
            retained_since: NaiveDateTime.t() | nil
          }
  end

  defmodule FinishedSession do
    @moduledoc "A finished session (SessionStores.kt's `FinishedSession`); the times are UTC."

    @enforce_keys [:seed_name, :created_at, :finished_at, :finished_by, :keep]
    defstruct [:seed_name, :created_at, :finished_at, :finished_by, :keep, retained_since: nil]

    @type t :: %__MODULE__{
            seed_name: String.t(),
            created_at: NaiveDateTime.t(),
            finished_at: NaiveDateTime.t(),
            finished_by: String.t() | nil,
            keep: boolean(),
            retained_since: NaiveDateTime.t() | nil
          }
  end

  @type time :: DateTime.t() | NaiveDateTime.t()

  @state "SELECT finished_at, finished_by, finish_due_at, keep, retained_since FROM sessions"
  @reopen "UPDATE sessions SET finished_at = NULL, finished_by = NULL, finish_due_at = NULL WHERE seed_name = $1"

  @doc "`seed_name`'s finish state; `nil`: no such session."
  @spec of(String.t()) :: FinishState.t() | nil
  def of(seed_name) do
    Database.transaction(fn ->
      case Database.rows("#{@state} WHERE seed_name = $1", [seed_name]) do
        [row] -> state(row)
        [] -> nil
      end
    end)
  end

  @doc "Every seed's finish state, by its name, in one read (the tracker's refresh of all sessions)."
  @spec all() :: %{optional(String.t()) => FinishState.t()}
  def all do
    Database.transaction(fn ->
      "SELECT seed_name, finished_at, finished_by, finish_due_at, keep, retained_since FROM sessions"
      |> Database.rows()
      |> Map.new(fn [seed | row] -> {seed, state(row)} end)
    end)
  end

  @doc "The session finishes by itself at `at`; `nil`: not (any more)."
  @spec set_due(String.t(), time() | nil) :: :ok
  def set_due(seed_name, at) do
    Database.transaction(fn ->
      _ = Database.rows("UPDATE sessions SET finish_due_at = $2 WHERE seed_name = $1", [seed_name, maybe_stored(at)])
      :ok
    end)
  end

  @doc """
  The session is finished (by `by`; `nil`: by itself) at `now`, with its `archive` (the dashboard's JSON, its final
  snapshot) in the same transaction: a stop in between leaves neither half.
  """
  @spec finish(String.t(), String.t() | nil, time(), String.t() | nil) :: :ok
  def finish(seed_name, by, now \\ DateTime.utc_now(), archive \\ nil) do
    at = SessionRows.stored(now)

    Database.transaction(fn ->
      statement = "UPDATE sessions SET finished_at = $2, finished_by = $3, finish_due_at = NULL WHERE seed_name = $1"
      _ = Database.rows(statement, [seed_name, at, by])
      :ok = archived(public_id_of(seed_name), at, archive)
    end)
  end

  defp archived(nil, _at, _archive), do: :ok
  defp archived(_id, _at, nil), do: :ok

  defp archived(id, at, archive) do
    millis = at |> DateTime.from_naive!("Etc/UTC") |> DateTime.to_unix(:millisecond)
    SessionSnapshots.write_final(id, millis, archive)
  end

  @doc "The session runs again; its archive is its live snapshot from now on (in the same transaction)."
  @spec reopen(String.t()) :: :ok
  def reopen(seed_name) do
    Database.transaction(fn ->
      _ = Database.rows(@reopen, [seed_name])
      reopened(public_id_of(seed_name))
    end)
  end

  defp reopened(nil), do: :ok

  defp reopened(id) do
    _ = Database.rows("UPDATE session_snapshots SET final = false WHERE session = $1", [id])
    :ok
  end

  defp public_id_of(seed_name) do
    case Database.rows("SELECT public_id FROM sessions WHERE seed_name = $1", [seed_name]) do
      [[id]] -> id
      [] -> nil
    end
  end

  @doc """
  `keep`: the session's auto-deletion is disabled. Enabling it again starts its retention anew, at `now`. `false`: no
  such session.
  """
  @spec set_keep(String.t(), boolean(), time()) :: boolean()
  def set_keep(seed_name, keep, now \\ DateTime.utc_now()) do
    at = SessionRows.stored(now)

    {statement, params} =
      if keep,
        do: {"UPDATE sessions SET keep = true WHERE seed_name = $1", [seed_name]},
        else: {"UPDATE sessions SET keep = false, retained_since = $2 WHERE seed_name = $1", [seed_name, at]}

    Database.transaction(fn -> AccountRows.count(statement, params) > 0 end)
  end

  @doc "Every finished session, the newest first."
  @spec finished() :: [FinishedSession.t()]
  def finished do
    statement =
      "SELECT seed_name, created_at, finished_at, finished_by, keep, retained_since FROM sessions " <>
        "WHERE finished_at IS NOT NULL ORDER BY finished_at DESC"

    Database.transaction(fn ->
      statement
      |> Database.rows()
      |> Enum.map(fn [seed, created_at, finished_at, finished_by, keep, retained_since] ->
        %FinishedSession{
          seed_name: seed,
          created_at: created_at,
          finished_at: finished_at,
          finished_by: finished_by,
          keep: keep,
          retained_since: retained_since
        }
      end)
    end)
  end

  defp state([finished_at, finished_by, due_at, keep, retained_since]) do
    %FinishState{
      finished_at: finished_at,
      finished_by: finished_by,
      due_at: due_at,
      keep: keep,
      retained_since: retained_since
    }
  end

  defp maybe_stored(nil), do: nil
  defp maybe_stored(at), do: SessionRows.stored(at)
end
