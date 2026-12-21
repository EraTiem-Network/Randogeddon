defmodule Randogeddon.Tracker.Repo.Migrations.V12Language do
  # V12__language.sql: the language a person reads Randogeddon in (Phase 9): `en` or `de`; null follows their browser.
  # Their mails go out in it too (null: English).
  use Randogeddon.Tracker.Migration

  def up do
    execute("ALTER TABLE users ADD COLUMN language varchar(8)")
  end
end
