defmodule Randogeddon.Tracker.Accounts.EmailAddresses do
  @moduledoc """
  A rough check of an e-mail address (shared Accounts.kt's `EmailAddresses`); whether it works shows when the mail
  arrives. No part of it has an `@` of its own, spaces, control characters, or what SMTP and headers split at.
  """

  alias Randogeddon.Tracker.Accounts.Text

  @max_length 254

  @doc "The longest address."
  @spec max_length() :: pos_integer()
  def max_length, do: @max_length

  @doc "Whether `address` looks like an e-mail address."
  @spec valid?(String.t()) :: boolean()
  def valid?(address) do
    Text.units(address) <= @max_length and
      String.match?(address, ~r/\A[^@\s<>,;"\x00-\x1F\x7F]+@[^@\s<>,;"\x00-\x1F\x7F]+\.[^@\s<>,;"\x00-\x1F\x7F.]+\z/)
  end

  @doc "Compared and stored like this: without spaces around, the domain (from the last `@`) in lower case."
  @spec normalize(String.t()) :: String.t()
  def normalize(address) do
    trimmed = String.trim(address)

    case :binary.matches(trimmed, "@") do
      [] ->
        trimmed

      matches ->
        {at, _length} = List.last(matches)
        binary_part(trimmed, 0, at) <> String.downcase(binary_part(trimmed, at, byte_size(trimmed) - at))
    end
  end
end
