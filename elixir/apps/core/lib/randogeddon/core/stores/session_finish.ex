defmodule Randogeddon.Core.Stores.SessionFinish do
  @moduledoc """
  Whether a session is finished; the tracker decides when, the gateway only asks (SessionStores.kt's
  `SessionFinishStore.of`).
  """

  alias Randogeddon.Core.Database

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

  @doc "`seed_name`'s finish state; `nil`: no such session."
  @spec of(String.t()) :: FinishState.t() | nil
  def of(seed_name) do
    Database.transaction(fn ->
      statement =
        "SELECT finished_at, finished_by, finish_due_at, keep, retained_since FROM sessions WHERE seed_name = $1"

      case Database.rows(statement, [seed_name]) do
        [[finished_at, finished_by, due_at, keep, retained_since]] ->
          %FinishState{
            finished_at: finished_at,
            finished_by: finished_by,
            due_at: due_at,
            keep: keep,
            retained_since: retained_since
          }

        [] ->
          nil
      end
    end)
  end
end
