defmodule Randogeddon.Tracker.Repo.Migrations.V3SessionTime do
  # V3__session_time.sql: how long the game server has been running for a seed, without the times it was stopped. The
  # gateway adds to run_time_ms while it runs (every 30 s and when it ends); counted_until is when it last did, NULL
  # while not running.
  use Randogeddon.Tracker.Migration

  def up do
    execute("ALTER TABLE sessions ADD COLUMN run_time_ms bigint NOT NULL DEFAULT 0")
    execute("ALTER TABLE sessions ADD COLUMN counted_until timestamp")
  end
end
