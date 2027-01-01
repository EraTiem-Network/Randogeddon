defmodule Randogeddon.Tracker.Repo.Migrations.V41SessionDrafts do
  # Sessions put together by their players (0.27.18), until each is generated: who takes part, their slots (a YAML, or
  # the form it is made of) and the session's settings. The gateway's role gets nothing here.
  use Randogeddon.Core.Migration

  def up do
    execute("""
    CREATE TABLE session_drafts (
      id         varchar(40) PRIMARY KEY,
      visibility varchar(8) NOT NULL CHECK (visibility IN ('all', 'games', 'ready')),
      slots_each integer NOT NULL,
      settings   text,
      revision   bigint NOT NULL DEFAULT 0,
      created_by uuid REFERENCES users (id) ON DELETE SET NULL,
      created_at timestamp NOT NULL
    )
    """)

    execute("""
    CREATE TABLE draft_people (
      draft_id varchar(40) NOT NULL REFERENCES session_drafts (id) ON DELETE CASCADE,
      user_id  uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
      role     varchar(8) NOT NULL CHECK (role IN ('manager', 'player')),
      plays    boolean NOT NULL,
      ready    boolean NOT NULL DEFAULT false,
      added_at timestamp NOT NULL,
      PRIMARY KEY (draft_id, user_id)
    )
    """)

    execute("CREATE INDEX draft_people_user ON draft_people (user_id)")

    execute("""
    CREATE TABLE draft_slots (
      id       uuid PRIMARY KEY,
      draft_id varchar(40) NOT NULL,
      user_id  uuid NOT NULL,
      position bigint GENERATED ALWAYS AS IDENTITY,
      name     varchar(64) NOT NULL,
      game     text NOT NULL,
      yaml     text,
      form     text,
      FOREIGN KEY (draft_id, user_id) REFERENCES draft_people (draft_id, user_id) ON DELETE CASCADE,
      CHECK ((yaml IS NULL) <> (form IS NULL))
    )
    """)

    execute("CREATE UNIQUE INDEX draft_slots_name ON draft_slots (draft_id, lower(name))")
  end
end
