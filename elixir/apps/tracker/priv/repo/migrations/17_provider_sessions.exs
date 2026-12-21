defmodule Randogeddon.Tracker.Repo.Migrations.V17ProviderSessions do
  # V17__provider_sessions.sql: logins through the provider (Phase 13): its session ID (the ID token's `sid`), so its
  # back-channel logout ends exactly the logins of that session.
  use Randogeddon.Tracker.Migration

  def up do
    execute("ALTER TABLE login_sessions ADD COLUMN provider_session varchar(128)")
    execute("CREATE INDEX login_sessions_provider_session ON login_sessions (provider_session)")
  end
end
