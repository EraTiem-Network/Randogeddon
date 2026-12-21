defmodule Randogeddon.Tracker.Repo.Migrations.V31CheatPicks do
  # V31__cheat_picks.sql: a cheat for several items or locations (0.24.18) is one row: how many it took in all (copies
  # counted) and each of them as it is shown, one a line. NULL in both for any other cheat and the rows of before (one
  # item, location or nothing). Several slots in one cheat are named in one line, so the slot's column takes more.
  use Randogeddon.Tracker.Migration

  def up do
    execute("ALTER TABLE cheat_log ADD COLUMN pick_count integer")
    execute("ALTER TABLE cheat_log ADD COLUMN pick_values text")
    execute("ALTER TABLE cheat_log ALTER COLUMN slot_name TYPE varchar(255)")
  end
end
