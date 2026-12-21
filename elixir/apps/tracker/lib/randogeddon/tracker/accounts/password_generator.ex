defmodule Randogeddon.Tracker.Accounts.PasswordGenerator do
  @moduledoc """
  Generated passwords (logins and game slots), see `.docs/TODO.md`, Conventions: 32 characters with lower- and
  upper-case letters, digits and symbols (Passwords.kt's `PasswordGenerator`). Players type the slot passwords into
  game clients, some of them only into an in-game text field, so the symbols are printable ASCII without spaces, quotes
  or backslashes, which every client accepts and which don't break config files.
  """

  alias Randogeddon.Tracker.Accounts.SecureRandom

  @lower "abcdefghijklmnopqrstuvwxyz"
  @upper "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
  @digits "0123456789"
  @symbols "!#$%&()*+,-./:;<=>?@[]^_{|}~"
  @classes [@lower, @upper, @digits, @symbols]
  @all Enum.join(@classes)
  @class_count length(@classes)

  @doc "The symbols a password may have."
  @spec symbols() :: String.t()
  def symbols, do: @symbols

  @doc "A new password of `size` characters (at least one of each class)."
  @spec generate(pos_integer()) :: String.t()
  def generate(size \\ 32) do
    if size < @class_count, do: raise(ArgumentError, "A password needs at least #{@class_count} characters")
    # One of each class, the rest from all of them, then shuffled so the classes aren't at fixed places
    rest = Enum.map(1..(size - @class_count)//1, fn _ -> SecureRandom.pick(@all) end)
    chars = Enum.map(@classes, &SecureRandom.pick/1) ++ rest
    chars |> SecureRandom.shuffle() |> Enum.join()
  end
end
