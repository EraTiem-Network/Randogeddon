defmodule Randogeddon.Tracker.Accounts.RecoveryCodes do
  @moduledoc """
  One-time codes for a lost authenticator (Totp.kt's `RecoveryCodes`): 10 of `xxxx-xxxx` (about 41 bits each), shown
  once, stored as a keyed hash (`SecretBox.mac/3`).
  """

  alias Randogeddon.Tracker.Accounts.SecureRandom

  @count 10
  # No 0/o, 1/l/i: easy to read off a printout
  @alphabet "abcdefghjkmnpqrstuvwxyz23456789"

  @doc "How many codes a set has."
  @spec count() :: pos_integer()
  def count, do: @count

  @doc "A new set of codes."
  @spec generate() :: [String.t()]
  def generate do
    Enum.map(1..@count, fn _ ->
      chars = Enum.map_join(1..8, fn _ -> SecureRandom.pick(@alphabet) end)
      String.slice(chars, 0, 4) <> "-" <> String.slice(chars, 4, 4)
    end)
  end

  @doc "How a code typed in is compared: lower case, without spaces or dashes."
  @spec normalize(String.t()) :: String.t()
  def normalize(code) do
    code |> String.downcase() |> String.graphemes() |> Enum.filter(&String.contains?(@alphabet, &1)) |> Enum.join()
  end

  @doc "Looks like a recovery code (not a TOTP code)."
  @spec looks_like?(String.t()) :: boolean()
  def looks_like?(code), do: String.length(normalize(code)) == 8
end
