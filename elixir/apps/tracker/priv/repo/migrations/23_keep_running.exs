defmodule Randogeddon.Tracker.Repo.Migrations.V23KeepRunning do
  # V23__keep_running.sql: a session whose game server keeps running without players (Phase 18): an Administrator's
  # choice; else it sleeps after the time of the setting `idle_minutes` and starts again when a player connects
  use Randogeddon.Tracker.Migration

  def up do
    execute("ALTER TABLE sessions ADD COLUMN keep_running boolean NOT NULL DEFAULT false")
  end
end
