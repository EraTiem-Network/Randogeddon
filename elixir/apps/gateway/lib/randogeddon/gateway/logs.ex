defmodule Randogeddon.Gateway.Logs do
  @moduledoc """
  Logging to stdout as the Kotlin gateway's logback.xml does: `2026-12-19 10:00:00.123 INFO  <module> - <message>`,
  in UTC. The gateway's own modules at `LOG_LEVEL` (INFO by default, config/runtime.exs), the libraries' at INFO.
  """

  alias Logger.Formatter

  # The libraries whose lines stay at INFO whatever LOG_LEVEL says (logback.xml: io.ktor INFO, the root INFO)
  @libraries [:bandit, :thousand_island, :plug, :db_connection, :postgrex, :ecto, :ecto_sql]

  @doc "The console's format and the levels, at the gateway's start."
  @spec setup(Logger.level() | :none) :: :ok
  def setup(level \\ Application.get_env(:gateway, :log_level, :info)) do
    formatter = Formatter.new(format: {__MODULE__, :format}, metadata: [:module, :mfa], utc_log: true)
    _ = :logger.update_handler_config(:default, :formatter, formatter)
    # The primary level lets the most through that anyone logs at; each app then its own
    Logger.configure(level: if(level == :debug, do: :debug, else: :info))
    _ = Logger.put_application_level(:gateway, level)
    _ = Logger.put_application_level(:core, level)
    Enum.each(@libraries, fn app -> _ = Logger.put_application_level(app, :info) end)
  end

  @doc "One line: time (UTC), level as Logback names it (5 wide), module, message."
  @spec format(Logger.level(), IO.chardata(), {:calendar.date(), {0..23, 0..59, 0..59, 0..999}}, keyword()) ::
          IO.chardata()
  def format(level, message, {date, time}, metadata) do
    [
      Formatter.format_date(date),
      ?\s,
      Formatter.format_time(time),
      ?\s,
      level_name(level),
      ?\s,
      source(metadata),
      " - ",
      message,
      ?\n
    ]
  end

  defp level_name(:debug), do: "DEBUG"
  defp level_name(level) when level in [:info, :notice], do: "INFO "
  defp level_name(:warning), do: "WARN "
  defp level_name(_level), do: "ERROR"

  defp source(metadata) do
    case {metadata[:module], metadata[:mfa]} do
      {module, _} when is_atom(module) and not is_nil(module) -> inspect(module)
      {_, {module, _function, _arity}} -> inspect(module)
      _ -> "-"
    end
  end
end
