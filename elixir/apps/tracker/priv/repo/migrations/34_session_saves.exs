defmodule Randogeddon.Tracker.Repo.Migrations.V34SessionSaves do
  # The sessions' saves (0.27.4) are among their files: the time of the file each was kept from (ns since 1970) says
  # whether the folder's or the database's is newer. NULL: every other file.
  use Randogeddon.Core.Migration

  def up do
    execute("ALTER TABLE session_files ADD COLUMN modified bigint")
  end
end
