defmodule Randogeddon.Tracker.Repo.Migrations.V20KeptOut do
  # V20__kept_out.sql: an Administrator keeps an account out (Phase 15): since when, until when (null with blocked_at
  # set: suspended, until it is taken back), the reason they are told, and who did it. A time-out that ran out counts
  # as none.
  use Randogeddon.Tracker.Migration

  def up do
    execute("ALTER TABLE users ADD COLUMN blocked_at timestamp")
    execute("ALTER TABLE users ADD COLUMN blocked_until timestamp")
    execute("ALTER TABLE users ADD COLUMN blocked_reason varchar(200)")
    execute("ALTER TABLE users ADD COLUMN blocked_by varchar(64)")
  end
end
