import Config

# Read at every start (also a release's), from the environment. The programs' own settings and their checks are
# Randogeddon.Gateway.Config's and Randogeddon.Tracker.Config's, read when their application starts; here only what
# the logger needs before that.

# The level of the programs' own log lines, as logback.xml's `${LOG_LEVEL:-INFO}` for net.eratiem (Logback's names;
# anything else: INFO). The libraries' stay at INFO (Randogeddon.Gateway.Logs, Randogeddon.Tracker.Logs)
log_level =
  case System.get_env("LOG_LEVEL", "") |> String.trim() |> String.upcase() do
    level when level in ["TRACE", "DEBUG", "ALL"] -> :debug
    "WARN" -> :warning
    "WARNING" -> :warning
    "ERROR" -> :error
    "OFF" -> :none
    _ -> :info
  end

config :gateway, log_level: log_level
# The tracker's own lines as the Kotlin tracker's logback.xml has them (the same LOG_LEVEL for net.eratiem)
config :tracker, log_level: log_level
