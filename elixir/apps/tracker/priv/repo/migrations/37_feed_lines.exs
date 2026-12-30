defmodule Randogeddon.Tracker.Repo.Migrations.V37FeedLines do
  # The live feed's lines as they are shown, all of a session's (0.27.7; the tracker keeps only the last 500 in memory).
  # `id` is the line's number in its session's feed; an older session's lines from before are filled in below its first.
  use Randogeddon.Core.Migration

  def up do
    execute("""
    CREATE TABLE feed_lines (
      session     varchar(40) NOT NULL REFERENCES sessions (public_id) ON UPDATE CASCADE ON DELETE CASCADE,
      id          bigint NOT NULL,
      type        varchar(16) NOT NULL,
      progression boolean NOT NULL,
      slots       integer[] NOT NULL,
      words       text NOT NULL,
      line        text NOT NULL,
      PRIMARY KEY (session, id)
    )
    """)
  end
end
