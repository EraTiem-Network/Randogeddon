defmodule Randogeddon.Tracker.Repo.Migrations.V42DraftConfirmations do
  # Who is added to a session being put together confirms it first (0.27.19): whether they did, who added them, and the
  # names of those who declined. Who takes part already has confirmed.
  use Randogeddon.Core.Migration

  def up do
    execute("ALTER TABLE draft_people ADD COLUMN confirmed boolean NOT NULL DEFAULT true")
    execute("ALTER TABLE draft_people ADD COLUMN added_by uuid REFERENCES users (id) ON DELETE SET NULL")
    execute("ALTER TABLE session_drafts ADD COLUMN declined text[] NOT NULL DEFAULT '{}'")
  end
end
