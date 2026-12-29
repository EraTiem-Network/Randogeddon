defmodule Randogeddon.Tracker.Repo.Migrations.V32GameIcons do
  # The games' icons (0.27.1; in data/gameicons before): one per game, found by its picture's hash. The pictures are
  # compressed already, so PostgreSQL doesn't try.
  use Randogeddon.Core.Migration

  def up do
    execute("""
    CREATE TABLE game_icons (
      game        varchar(200) PRIMARY KEY,
      hash        varchar(64) NOT NULL,
      type        varchar(20) NOT NULL,
      width       integer NOT NULL,
      height      integer NOT NULL,
      uploaded_at bigint NOT NULL,
      image       bytea NOT NULL
    )
    """)

    execute("ALTER TABLE game_icons ALTER COLUMN image SET STORAGE EXTERNAL")
    execute("CREATE INDEX game_icons_hash ON game_icons (hash)")
  end
end
