defmodule Randogeddon.Tracker.Cheats.Commands do
  @moduledoc """
  The game server's console commands of the cheats (Cheats.kt). A slot, an item or a location goes into the console as
  someone named it, where a quote, a backslash or a line break could end the word or start another command: every name
  goes through `console_word/1` or `console_text/1`, nothing else does. Pure functions.
  """

  alias Randogeddon.Tracker.State.PlayerText
  alias Randogeddon.Tracker.State.Views.FeedEvent

  # At most this many location IDs go in one `/send_locations`: a console line of a few KB
  @locations_a_command 200

  @doc """
  A word for MultiServer's console, which splits most commands like a shell (shlex): in double quotes, `\\` and `"`
  escaped, without control characters (a line break would start another command). `/release` and `/collect` take the
  rest of the line as it is instead, so the name goes there unquoted (`console_text/1`).
  """
  @spec console_word(String.t()) :: String.t()
  def console_word(text) do
    escaped = text |> console_text() |> String.replace("\\", "\\\\") |> String.replace(~s("), ~S(\"))
    ~s("#{escaped}")
  end

  @doc "`text` for the console as it is, without control characters."
  @spec console_text(String.t()) :: String.t()
  def console_text(text), do: PlayerText.without_controls(text)

  @doc """
  The console command of a cheat. For a locked slot's cheats `slot` is the world its key's location is in (*Unlock*
  without the placements is a `/send`: `give/2`).
  """
  @spec command(FeedEvent.cheat_action(), String.t(), String.t() | nil) :: String.t()
  def command(:item, slot, value), do: named("/send", slot, value)
  def command(:release, slot, _value), do: "/release " <> console_text(slot)
  def command(:collect, slot, _value), do: "/collect " <> console_text(slot)
  def command(:hint, slot, value), do: named("/hint", slot, value)
  def command(action, slot, value) when action in [:hint_location, :key_hint], do: named("/hint_location", slot, value)

  def command(action, slot, value) when action in [:location, :key_location, :unlock],
    do: named("/send_location", slot, value)

  defp named(command, slot, nil), do: named(command, slot, "")
  defp named(command, slot, value), do: "#{command} #{console_word(slot)} #{console_word(value)}"

  @doc "`item` given to `slot`."
  @spec give(String.t(), String.t()) :: String.t()
  def give(slot, item), do: named("/send", slot, item)

  @doc """
  The console command of a single location cheat for `name` in `world`: by its `id` where the tracker knows it
  (`locations/2` with that one ID), else `/send_location` by name. Archipelago's `/send_location` joins the name's
  words with single spaces and looks it up by likeness, so a name ending in a space only goes through exactly by its
  ID.
  """
  @spec one_location(String.t(), String.t(), integer() | nil) :: String.t()
  def one_location(world, name, nil), do: command(:location, world, name)
  def one_location(world, _name, id), do: locations(world, [id])

  @doc """
  The console command that checks several of `world`'s locations at once, by their `ids`: the game server's own
  (`archipelago/serve.py`). Archipelago's `/send_location` looks a name up by its likeness to every location name of
  the game, about half a second where a game has many thousands of them, and the console runs the lines waiting for it
  without letting the server do anything else in between: hundreds of them held the server for minutes, and every
  client's connection timed out (0.24.19, 425 locations of one slot).
  """
  @spec locations(String.t(), [integer()]) :: String.t()
  def locations(world, ids), do: "/send_locations #{console_word(world)} #{Enum.join(ids, " ")}"

  @doc "The most locations that go in one command."
  @spec locations_a_command() :: pos_integer()
  def locations_a_command, do: @locations_a_command
end
