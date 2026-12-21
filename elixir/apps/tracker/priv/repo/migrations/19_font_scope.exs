defmodule Randogeddon.Tracker.Repo.Migrations.V19FontScope do
  # V19__font_scope.sql: where a person's font shows (Phase 14): `all` (all text) or `headings` (the headings only);
  # null: as the font is made (a display font in the headings, every other in all text). In place of the yes/no of
  # V18, which only a display font had.
  use Randogeddon.Tracker.Migration

  def up do
    execute("ALTER TABLE users ADD COLUMN font_scope varchar(8)")
    execute("UPDATE users SET font_scope = 'all' WHERE font_everywhere")
    execute("ALTER TABLE users DROP COLUMN font_everywhere")
  end
end
