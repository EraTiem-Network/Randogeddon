defmodule Randogeddon.Tracker.Repo.Migrations.V2Admins do
  # V2__admins.sql: admins see and reach the admin panel (Phase 3); granted with `randogeddon admins --grant <person>`
  use Randogeddon.Tracker.Migration

  def up do
    execute("ALTER TABLE users ADD COLUMN is_admin boolean NOT NULL DEFAULT false")
  end
end
