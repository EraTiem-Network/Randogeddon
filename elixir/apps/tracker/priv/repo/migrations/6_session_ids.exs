defmodule Randogeddon.Tracker.Repo.Migrations.V6SessionIds do
  # V6__session_ids.sql: several sessions at once (Phase 4): each has an ID, its address for game clients
  # (<id>.<domain>) and in the dashboard's links. Sessions from before get "s-<seed>" (seed names are digits; an ID
  # starts with a letter).
  use Randogeddon.Tracker.Migration

  def up do
    execute("ALTER TABLE sessions ADD COLUMN IF NOT EXISTS public_id varchar(40)")

    execute(~S"""
    UPDATE sessions
    SET public_id = 's-' || left(trim(BOTH '-' FROM regexp_replace(lower(seed_name), '[^a-z0-9]+', '-', 'g')), 38)
    WHERE public_id IS NULL
    """)

    execute("ALTER TABLE sessions ALTER COLUMN public_id SET NOT NULL")
    execute("CREATE UNIQUE INDEX IF NOT EXISTS sessions_public_id ON sessions (public_id)")
  end
end
