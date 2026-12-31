defmodule Randogeddon.Tracker.Repo.Migrations.V38Avatars do
  # The accounts' avatars (0.27.12): one per account, found by its picture's hash, and who may not upload one. The
  # pictures (WebP) are compressed already, so PostgreSQL doesn't try. The gateway's role gets nothing here.
  use Randogeddon.Core.Migration

  def up do
    execute("""
    CREATE TABLE avatars (
      user_id     uuid PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
      hash        varchar(64) NOT NULL,
      uploaded_at timestamp NOT NULL,
      image       bytea NOT NULL
    )
    """)

    execute("ALTER TABLE avatars ALTER COLUMN image SET STORAGE EXTERNAL")
    execute("CREATE INDEX avatars_hash ON avatars (hash)")

    execute("""
    CREATE TABLE avatar_blocks (
      user_id    uuid PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
      blocked_at timestamp NOT NULL,
      blocked_by varchar(64) NOT NULL
    )
    """)
  end
end
