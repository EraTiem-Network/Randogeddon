defmodule Randogeddon.Gateway.Settings do
  @moduledoc """
  How many game servers may run at once, when one sleeps and when a hosted Minecraft server stops (the
  Administrators' settings), read at most every 30 s; the default when the database doesn't answer.
  """

  alias Randogeddon.Core.Cached
  alias Randogeddon.Core.Stores.AppSettings

  @max_age 30_000

  @doc "The three caches, for a supervisor."
  @spec child_specs() :: [Supervisor.child_spec()]
  def child_specs do
    [
      cache(__MODULE__.GameServers, &game_servers_or_default/0),
      cache(__MODULE__.IdleMinutes, &idle_minutes_or_default/0),
      cache(__MODULE__.MinecraftIdleMinutes, &minecraft_idle_minutes_or_default/0)
    ]
  end

  @doc "How many game servers may run at once, of every session; 0: no limit."
  @spec game_servers() :: non_neg_integer()
  def game_servers, do: Cached.get(__MODULE__.GameServers)

  @doc "How many minutes a game server runs without a player before it sleeps; 0: never."
  @spec idle_minutes() :: non_neg_integer()
  def idle_minutes, do: Cached.get(__MODULE__.IdleMinutes)

  @doc "How many minutes a hosted Minecraft server runs without a player before it stops; 0: never."
  @spec minecraft_idle_minutes() :: non_neg_integer()
  def minecraft_idle_minutes, do: Cached.get(__MODULE__.MinecraftIdleMinutes)

  defp cache(name, load), do: Supervisor.child_spec({Cached, name: name, max_age: @max_age, load: load}, id: name)

  defp game_servers_or_default do
    AppSettings.game_servers()
  rescue
    _error -> AppSettings.default_game_servers()
  end

  defp idle_minutes_or_default do
    AppSettings.idle_minutes()
  rescue
    _error -> AppSettings.default_idle_minutes()
  end

  defp minecraft_idle_minutes_or_default do
    AppSettings.minecraft_idle_minutes()
  rescue
    _error -> AppSettings.default_minecraft_idle_minutes()
  end
end
