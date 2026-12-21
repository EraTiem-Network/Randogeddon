defmodule Randogeddon.Tracker.Repo.Migrations.V30PasswordResets do
  # V30__password_resets.sql: a forgotten password (0.23.9): the link of a mail to the account's address sets a new
  # one. Only the SHA-256 of its token is stored; it works once (the row goes when it is used) and for minutes, and an
  # account has at most one (a new mail replaces it). The gateway's role gets nothing here (GatewayRole names what it
  # reads).
  use Randogeddon.Tracker.Migration

  def up do
    execute(~S"""
    CREATE TABLE password_resets
    (
        token_hash varchar(64) PRIMARY KEY,
        user_id    uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
        created_at timestamp   NOT NULL,
        expires_at timestamp   NOT NULL
    )
    """)

    execute("CREATE UNIQUE INDEX password_resets_user ON password_resets (user_id)")
  end
end
