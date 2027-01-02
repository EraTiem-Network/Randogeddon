defmodule Randogeddon.Core.Stores.SessionReads do
  @moduledoc """
  Every session with all the tracker keeps of it in memory, in one read of `sessions`: its refresh every few seconds.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.SessionFinish
  alias Randogeddon.Core.Stores.SessionFinish.FinishState
  alias Randogeddon.Core.Stores.Sessions.SessionRecord
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.SessionSetup.Setup
  alias Randogeddon.Core.Stores.SessionTime.RunTime

  @enforce_keys [:record]
  defstruct [:record, :time, :setup, :finish]

  @typedoc "A session: its record, its game server's running time, its setup and its finish state."
  @type t :: %__MODULE__{
          record: SessionRecord.t(),
          time: RunTime.t() | nil,
          setup: Setup.t() | nil,
          finish: FinishState.t() | nil
        }

  @setup "id, seed_name, ap_version, options, created_at, created_by, keep_running"
  @finish "finished_at, finished_by, finish_due_at, keep, retained_since"
  @sessions "SELECT public_id, run_time_ms, counted_until, #{@finish}, #{@setup} FROM sessions ORDER BY created_at DESC"

  @doc "Every session, the newest first."
  @spec all() :: [t()]
  def all do
    Database.transaction(fn ->
      rows = Database.rows(@sessions)
      setups = rows |> Enum.map(&Enum.drop(&1, 8)) |> SessionSetup.of_rows()
      Enum.map(rows, &read(&1, setups))
    end)
  end

  defp read([id, run_time_ms, counted_until | row], setups) do
    {[finished_at | _rest] = finish, [_key, seed, ap_version, _options, created_at | _more]} = Enum.split(row, 5)

    %__MODULE__{
      record: %SessionRecord{
        id: id,
        seed_name: seed,
        created_at: created_at,
        ap_version: ap_version,
        finished_at: finished_at
      },
      time: %RunTime{run_time_ms: run_time_ms, counted_until: counted_until},
      setup: Map.get(setups, seed),
      finish: SessionFinish.state(finish)
    }
  end
end
