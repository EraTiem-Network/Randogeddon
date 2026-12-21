import Config

# What is fixed at build time. The gateway's settings come from the environment at its start
# (Randogeddon.Gateway.Config, the Kotlin gateway's application.yaml), LOG_LEVEL in runtime.exs

# The Repo's connection is given at the start (Randogeddon.Core.Repo.put_connect_options/1). Never a query in the log:
# Ecto's debug lines name the statements' values (a password, an address)
config :core, Randogeddon.Core.Repo, log: false
# No Ecto migrations: the tracker's Flyway migrations own the schema (database/src/main/resources/db/migration)
config :core, ecto_repos: []

# No json column is read or written; should one be, Elixir's own JSON module and not Jason
config :postgrex, :json_library, JSON

# The tests start the gateway's parts themselves, never the whole application (it would wait for a database)
config :gateway, start: config_env() != :test

if config_env() == :test do
  config :logger, level: :warning
end
