defmodule Randogeddon.Tracker.Repo.Migrations.V40NightlyDump do
  # When the server's nightly dump (scripts/backup.sh, which writes it) last succeeded and last failed, in
  # epoch milliseconds: one row. The gateway's role gets nothing here.
  use Randogeddon.Core.Migration

  def up do
    execute("""
    CREATE TABLE nightly_dump (
      id        integer PRIMARY KEY CHECK (id = 1),
      made_at   bigint,
      failed_at bigint
    )
    """)
  end
end
