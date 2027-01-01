defmodule Randogeddon.Tracker.Sessions.NightlyDumpTest do
  # How the nightly dump stands by what its script wrote, against a real PostgreSQL (without TEST_DATABASE_URL left out)
  use ExUnit.Case, async: false

  alias Randogeddon.Core.Database
  alias Randogeddon.Tracker.Sessions.NightlyDump
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database

  @hour 3_600_000
  @now 1_798_000_000_000

  setup_all do: SessionHarness.start_database("tracker_dump")

  setup do
    _ = Database.rows("DELETE FROM nightly_dump", [])
    :ok
  end

  defp stands(made_at, failed_at) do
    Database.transaction(fn ->
      _ = Database.rows("DELETE FROM nightly_dump", [])
      Database.rows("INSERT INTO nightly_dump (id, made_at, failed_at) VALUES (1, $1, $2)", [made_at, failed_at])
    end)

    NightlyDump.stands(@now)
  end

  test "nothing is wrong without a script, or with a dump of last night" do
    assert NightlyDump.stands(@now) == {:unknown, nil}
    assert stands(@now - @hour, nil) == {:ok, @now - @hour}
    # Failed before the last good one
    assert stands(@now - @hour, @now - 25 * @hour) == {:ok, @now - @hour}
  end

  test "a failed one and none for a day and a half are told with the last good one" do
    assert stands(@now - 25 * @hour, @now - @hour) == {:failed, @now - 25 * @hour}
    assert stands(nil, @now - @hour) == {:failed, nil}
    assert stands(@now - 37 * @hour, nil) == {:late, @now - 37 * @hour}
  end
end
