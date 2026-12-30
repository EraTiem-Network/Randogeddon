defmodule Randogeddon.Tracker.Repo.Migrations.V36PreparedPacks do
  # The prepared tracker packs (0.27.6; the tracker read them from data/trackerpacks before), as the sessions' files: in
  # parts of 1 MB, compressed already.
  use Randogeddon.Core.Migration

  def up do
    execute("""
    CREATE TABLE prepared_packs (
      pack varchar(120) NOT NULL,
      name varchar(300) NOT NULL,
      size bigint NOT NULL,
      hash varchar(64) NOT NULL,
      PRIMARY KEY (pack, name)
    )
    """)

    execute("""
    CREATE TABLE prepared_pack_parts (
      pack  varchar(120) NOT NULL,
      name  varchar(300) NOT NULL,
      part  integer NOT NULL,
      bytes bytea NOT NULL,
      PRIMARY KEY (pack, name, part),
      FOREIGN KEY (pack, name) REFERENCES prepared_packs (pack, name) ON DELETE CASCADE
    )
    """)

    execute("ALTER TABLE prepared_pack_parts ALTER COLUMN bytes SET STORAGE EXTERNAL")

    # Its folder isn't looked at any more
    execute("DELETE FROM app_settings WHERE key = 'game_icons_imported'")
  end
end
