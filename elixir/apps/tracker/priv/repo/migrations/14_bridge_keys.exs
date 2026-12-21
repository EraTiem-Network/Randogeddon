defmodule Randogeddon.Tracker.Repo.Migrations.V14BridgeKeys do
  # V14__bridge_keys.sql: Randogeddon Bridge (Phase 12): a key made on the dashboard is a login of its own kind
  # (`bridge`), sent by the app as a bearer token; it reaches only what the app needs. When it was last used, for the
  # list in *Your account*.
  use Randogeddon.Tracker.Migration

  def up do
    execute("ALTER TABLE login_sessions DROP CONSTRAINT login_sessions_method_check")

    execute(~S"""
    ALTER TABLE login_sessions ADD CONSTRAINT login_sessions_method_check
        CHECK (method IN ('password', 'oidc', 'link', 'bridge'))
    """)

    execute("ALTER TABLE login_sessions ADD COLUMN last_used_at timestamp")
  end
end
