import Config

# What is fixed at build time. The programs' settings come from the environment at their start
# (Randogeddon.Gateway.Config and Randogeddon.Tracker.Config, the Kotlin programs' application.yaml), LOG_LEVEL in
# runtime.exs

# The Repo's connection is given at the start (Randogeddon.Core.Repo.put_connect_options/1). Never a query in the log:
# Ecto's debug lines name the statements' values (a password, an address)
config :core, Randogeddon.Core.Repo, log: false
# The schema's Ecto migrations are the tracker's (apps/tracker/priv/repo/migrations), run by the tracker itself at its
# start with their path given (Randogeddon.Tracker.Migrations), not by Mix's ecto tasks. Until the switch the Kotlin
# tracker's Flyway migrations own live's schema (database/src/main/resources/db/migration), written both ways
config :core, ecto_repos: []

# No json column is read or written; should one be, Elixir's own JSON module and not Jason
config :postgrex, :json_library, JSON

# Phoenix's JSON (the tracker's answers, its error pages) with Elixir's own JSON module, not Jason
config :phoenix, :json_library, JSON

# The tests start the programs' parts themselves, never the whole application (it would wait for a database)
config :gateway, start: config_env() != :test
config :tracker, start: config_env() != :test

# The tracker's HTTP endpoint (Phoenix without LiveView, on Bandit). Its port, the web app's folder and whether it is
# served over HTTPS come from the settings at its start (Randogeddon.Tracker.Running.endpoint_options/1). An error
# that reaches Phoenix is answered as JSON; Bandit says where it listens, so Phoenix doesn't say it again
config :tracker, Randogeddon.Tracker.Endpoint,
  adapter: Bandit.PhoenixAdapter,
  render_errors: [formats: [json: Randogeddon.Tracker.ErrorJSON], layout: false],
  log_access_url: false

if config_env() == :test do
  config :logger, level: :warning
end
