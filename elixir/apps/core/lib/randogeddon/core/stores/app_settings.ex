defmodule Randogeddon.Core.Stores.AppSettings do
  @moduledoc """
  What Administrators set for everyone, by key: read by the gateway and the tracker (`get/1`, `game_servers/0`,
  `idle_minutes/0`, `minecraft_idle_minutes/0`, `watch_streams/0`), written by the tracker's admin panel (`set/2`).
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Parsing

  # The keys of the settings the gateway reads, their defaults and their highest values
  @game_servers "game_servers"
  @default_game_servers 8
  @max_game_servers 100
  @idle_minutes "idle_minutes"
  @default_idle_minutes 30
  @max_idle_minutes 24 * 60
  @minecraft_idle_minutes "minecraft_idle_minutes"
  @default_minecraft_idle_minutes 5
  @watch_streams "watch_streams"
  @default_watch_streams 20
  @max_watch_streams 1000

  @set "INSERT INTO app_settings (key, value) VALUES ($1, $2) ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value"

  @doc "The key of how many game servers may run at once."
  @spec game_servers_key() :: String.t()
  def game_servers_key, do: @game_servers

  @doc "The key of how many minutes a game server runs without a player before it sleeps."
  @spec idle_minutes_key() :: String.t()
  def idle_minutes_key, do: @idle_minutes

  @doc "The key of how many minutes a hosted Minecraft server runs without a player before it stops."
  @spec minecraft_idle_minutes_key() :: String.t()
  def minecraft_idle_minutes_key, do: @minecraft_idle_minutes

  @doc "The key of how many live streams of share links one address may have open at once."
  @spec watch_streams_key() :: String.t()
  def watch_streams_key, do: @watch_streams

  @doc "The most game servers the setting takes (MAX_GAME_SERVERS)."
  @spec max_game_servers() :: pos_integer()
  def max_game_servers, do: @max_game_servers

  @doc "The most minutes until a game server sleeps the setting takes (MAX_IDLE_MINUTES)."
  @spec max_idle_minutes() :: pos_integer()
  def max_idle_minutes, do: @max_idle_minutes

  @doc "The most share link streams per address the setting takes (MAX_WATCH_STREAMS)."
  @spec max_watch_streams() :: pos_integer()
  def max_watch_streams, do: @max_watch_streams

  @doc "How many game servers may run at once without a setting (DEFAULT_GAME_SERVERS)."
  @spec default_game_servers() :: pos_integer()
  def default_game_servers, do: @default_game_servers

  @doc "When a game server sleeps without a setting (DEFAULT_IDLE_MINUTES)."
  @spec default_idle_minutes() :: pos_integer()
  def default_idle_minutes, do: @default_idle_minutes

  @doc "When a hosted Minecraft server stops without a setting."
  @spec default_minecraft_idle_minutes() :: pos_integer()
  def default_minecraft_idle_minutes, do: @default_minecraft_idle_minutes

  @doc "The value of `key`; `nil` if it isn't set."
  @spec get(String.t()) :: String.t() | nil
  def get(key) do
    Database.transaction(fn ->
      case Database.rows("SELECT value FROM app_settings WHERE key = $1", [key]) do
        [[value]] -> value
        [] -> nil
      end
    end)
  end

  @doc "Sets `key` to `value` (in one statement: two at once leave one of them)."
  @spec set(String.t(), String.t()) :: :ok
  def set(key, value) do
    Database.transaction(fn ->
      _ = Database.rows(@set, [key, value])
      :ok
    end)
  end

  @doc "How many game servers may run at once, of every session; 0: no limit. Out of range or no number: the default."
  @spec game_servers() :: non_neg_integer()
  def game_servers, do: in_range(get(@game_servers), @max_game_servers, @default_game_servers)

  @doc "How many minutes a game server runs without a player before it sleeps; 0: never. Else as `game_servers/0`."
  @spec idle_minutes() :: non_neg_integer()
  def idle_minutes, do: in_range(get(@idle_minutes), @max_idle_minutes, @default_idle_minutes)

  @doc """
  How many minutes a hosted Minecraft server runs without a player before it stops; 0: never. Else as `idle_minutes/0`.
  """
  @spec minecraft_idle_minutes() :: non_neg_integer()
  def minecraft_idle_minutes,
    do: in_range(get(@minecraft_idle_minutes), @max_idle_minutes, @default_minecraft_idle_minutes)

  @doc """
  How many live streams of share links one address may have open at once (the tracker's watch pages); 0: no limit.
  Else as `game_servers/0` (at most 1000, 20 without a setting).
  """
  @spec watch_streams() :: non_neg_integer()
  def watch_streams, do: in_range(get(@watch_streams), @max_watch_streams, @default_watch_streams)

  defp in_range(value, highest, default) do
    case Parsing.int_or_nil(value) do
      number when is_integer(number) and number >= 0 and number <= highest -> number
      _ -> default
    end
  end
end
