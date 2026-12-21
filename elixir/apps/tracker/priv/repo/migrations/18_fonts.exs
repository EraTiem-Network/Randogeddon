defmodule Randogeddon.Tracker.Repo.Migrations.V18Fonts do
  # V18__fonts.sql: the font a person reads Randogeddon in (Phase 14): `original`, or a theme's code for that theme's
  # font; null: the font of the theme they chose. And whether a display font (headings only by default) shows in all
  # text.
  use Randogeddon.Tracker.Migration

  def up do
    execute("ALTER TABLE users ADD COLUMN font varchar(16)")
    execute("ALTER TABLE users ADD COLUMN font_everywhere boolean NOT NULL DEFAULT false")
  end
end
