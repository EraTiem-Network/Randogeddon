defmodule Randogeddon.Tracker.Accounts.Totp do
  @moduledoc """
  Time-based one-time passwords (RFC 6238, the way every authenticator app does them; Totp.kt's `Totp`): HMAC-SHA1
  over the number of 30-second steps since 1970, 6 digits. A code of the step before or after counts too (clocks drift
  a little).
  """

  import Bitwise

  alias Randogeddon.Tracker.Accounts.Base32

  @digits 6
  @step_seconds 30

  @doc "How many digits a code has."
  @spec digits() :: pos_integer()
  def digits, do: @digits

  @doc "A new secret: 20 random bytes (160 bits, as RFC 4226 recommends)."
  @spec new_secret() :: binary()
  def new_secret, do: :crypto.strong_rand_bytes(20)

  @doc "The step of the time `epoch_millis`."
  @spec step(integer()) :: integer()
  def step(epoch_millis), do: div(div(epoch_millis, 1000), @step_seconds)

  @doc "The code of `step`."
  @spec code(binary(), integer(), pos_integer()) :: String.t()
  def code(secret, step, digits \\ @digits) do
    hash = :crypto.mac(:hmac, :sha, secret, <<step::signed-64>>)
    offset = :binary.last(hash) &&& 0x0F
    <<_before::binary-size(^offset), binary::unsigned-32, _rest::binary>> = hash
    (binary &&& 0x7FFFFFFF) |> rem(Integer.pow(10, digits)) |> Integer.to_string() |> String.pad_leading(digits, "0")
  end

  @doc "The step `code` belongs to (now, or one before or after), or `nil` if it isn't a valid code."
  @spec match(binary(), String.t(), integer()) :: integer() | nil
  def match(secret, code, epoch_millis) do
    clean = String.replace(code, ~r/\s/u, "")

    if String.length(clean) == @digits and String.match?(clean, ~r/^[0-9]+$/) do
      now = step(epoch_millis)
      Enum.find([now, now - 1, now + 1], &:crypto.hash_equals(code(secret, &1), clean))
    end
  end

  @doc "What authenticator apps scan: `otpauth://totp/Randogeddon:<name>?secret=…&issuer=Randogeddon`."
  @spec uri(binary(), String.t(), String.t()) :: String.t()
  def uri(secret, account, issuer \\ "Randogeddon") do
    "otpauth://totp/#{encode(issuer)}:#{encode(account)}?secret=#{Base32.encode(secret)}&issuer=#{encode(issuer)}" <>
      "&algorithm=SHA1&digits=#{@digits}&period=#{@step_seconds}"
  end

  # Java's URLEncoder (letters, digits and `.-*_` stay, everything else as %XX of its UTF-8), a space as %20
  defp encode(text) do
    URI.encode(text, fn char -> char in ?a..?z or char in ?A..?Z or char in ?0..?9 or char in ~c".-*_" end)
  end
end
