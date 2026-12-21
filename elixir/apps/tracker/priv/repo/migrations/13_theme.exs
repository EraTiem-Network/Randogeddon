defmodule Randogeddon.Tracker.Repo.Migrations.V13Theme do
  # V13__theme.sql: how a person sees Randogeddon (Phase 10): a theme's code and the mode (`light`, `dark`, `auto`);
  # null: the default theme, automatic.
  use Randogeddon.Tracker.Migration

  def up do
    execute("ALTER TABLE users ADD COLUMN theme varchar(16)")
    execute("ALTER TABLE users ADD COLUMN theme_mode varchar(8)")
  end
end
