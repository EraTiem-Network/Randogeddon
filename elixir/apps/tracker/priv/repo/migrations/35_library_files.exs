defmodule Randogeddon.Tracker.Repo.Migrations.V35LibraryFiles do
  # The uploaded APWorlds and tracker packs (0.27.5; only in data/apworlds and data/trackerpacks before), as the
  # sessions' files: in parts of 1 MB, compressed already.
  use Randogeddon.Core.Migration

  def up do
    execute("""
    CREATE TABLE library_files (
      folder varchar(200) NOT NULL,
      name   varchar(300) NOT NULL,
      size   bigint NOT NULL,
      hash   varchar(64) NOT NULL,
      PRIMARY KEY (folder, name)
    )
    """)

    execute("""
    CREATE TABLE library_file_parts (
      folder varchar(200) NOT NULL,
      name   varchar(300) NOT NULL,
      part   integer NOT NULL,
      bytes  bytea NOT NULL,
      PRIMARY KEY (folder, name, part),
      FOREIGN KEY (folder, name) REFERENCES library_files (folder, name) ON DELETE CASCADE
    )
    """)

    execute("ALTER TABLE library_file_parts ALTER COLUMN bytes SET STORAGE EXTERNAL")
  end
end
