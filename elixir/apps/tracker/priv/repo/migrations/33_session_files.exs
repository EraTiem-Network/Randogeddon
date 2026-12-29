defmodule Randogeddon.Tracker.Repo.Migrations.V33SessionFiles do
  # A session's files (0.27.3; only in data/sessions/<id> before): its seed, spoiler log, YAMLs and room.json, in parts
  # of 1 MB. No foreign key to the sessions: a seed is there before its session, and a deleted session's files may be
  # kept. The seeds are compressed already, so PostgreSQL doesn't try.
  use Randogeddon.Core.Migration

  def up do
    execute("""
    CREATE TABLE session_files (
      session varchar(100) NOT NULL,
      name    varchar(300) NOT NULL,
      size    bigint NOT NULL,
      hash    varchar(64) NOT NULL,
      PRIMARY KEY (session, name)
    )
    """)

    execute("""
    CREATE TABLE session_file_parts (
      session varchar(100) NOT NULL,
      name    varchar(300) NOT NULL,
      part    integer NOT NULL,
      bytes   bytea NOT NULL,
      PRIMARY KEY (session, name, part),
      FOREIGN KEY (session, name) REFERENCES session_files (session, name) ON UPDATE CASCADE ON DELETE CASCADE
    )
    """)

    execute("ALTER TABLE session_file_parts ALTER COLUMN bytes SET STORAGE EXTERNAL")
  end
end
