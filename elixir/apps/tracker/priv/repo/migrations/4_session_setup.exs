defmodule Randogeddon.Tracker.Repo.Migrations.V4SessionSetup do
  # V4__session_setup.sql: sessions created in the admin panel (Phase 3): the Archipelago version they were generated
  # with, the game server's options, and which users play which world (a world can belong to several users: they play
  # it together)
  use Randogeddon.Tracker.Migration

  def up do
    execute("ALTER TABLE sessions ADD COLUMN ap_version varchar(32)")
    execute("ALTER TABLE sessions ADD COLUMN options text")

    execute(~S"""
    CREATE TABLE session_worlds
    (
        session_id uuid        NOT NULL REFERENCES sessions (id) ON DELETE CASCADE,
        slot_name  varchar(64) NOT NULL,
        user_id    uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
        PRIMARY KEY (session_id, slot_name, user_id)
    )
    """)
  end
end
