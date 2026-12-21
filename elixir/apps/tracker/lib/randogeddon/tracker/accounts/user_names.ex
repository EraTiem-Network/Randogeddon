defmodule Randogeddon.Tracker.Accounts.UserNames do
  @moduledoc """
  A user's name (the display name, and what they log in with besides their e-mail address; shared Accounts.kt's
  `UserNames`): 3 to 32 characters, letters without accents, digits and the underscore. Unique among active accounts
  without regard to case; the store checks that.
  """

  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Accounts.Text

  @min_length 3
  @max_length 32

  # Names that would pass for Randogeddon itself or for someone with a say here: no one may be named so (any case)
  @reserved MapSet.new(~w(
    hosted admin admins administrator administrators moderator moderators mod mods support supporter system root staff
    owner official randogeddon archipelago server everyone anonymous guest bot null undefined
  ))

  @doc "The shortest name."
  @spec min_length() :: pos_integer()
  def min_length, do: @min_length

  @doc "The longest name."
  @spec max_length() :: pos_integer()
  def max_length, do: @max_length

  @doc "A hosted slot's \"player\" (no account): no one may be named so, in any case."
  @spec hosted() :: String.t()
  def hosted, do: "Hosted"

  @doc "The \"player\" of the slots open to all of a session's players (no account; the name is reserved)."
  @spec everyone() :: String.t()
  def everyone, do: "Everyone"

  @doc "Whether `name` is a valid name (maybe taken)."
  @spec valid?(String.t()) :: boolean()
  def valid?(name), do: problem(name) == nil

  @doc "What's wrong with `name`; `nil`: nothing (except maybe being taken)."
  @spec problem(String.t()) :: Refusal.t() | nil
  def problem(name) do
    cond do
      Text.units(name) < @min_length -> Refusal.of(:name_too_short)
      Text.units(name) > @max_length -> Refusal.of(:name_too_long)
      not String.match?(name, ~r/\A[A-Za-z0-9_]*\z/) -> Refusal.of(:name_characters)
      MapSet.member?(@reserved, String.downcase(name)) -> Refusal.of(:name_reserved)
      true -> nil
    end
  end
end
