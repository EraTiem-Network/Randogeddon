defmodule Randogeddon.Tracker.Accounts.Base32 do
  @moduledoc """
  RFC 4648 base32 without padding: how authenticator apps take a secret typed in by hand (Totp.kt's `Base32`).
  Decoding takes small letters, padding and spaces too.
  """

  @doc "`bytes` in base32, without padding."
  @spec encode(binary()) :: String.t()
  def encode(bytes), do: Base.encode32(bytes, padding: false)

  @doc "The bytes of `text`; raises `ArgumentError` for a character that isn't base32."
  @spec decode(String.t()) :: binary()
  def decode(text) do
    clean = text |> String.upcase() |> String.replace(~r/[=\s]/u, "")

    case Base.decode32(clean, padding: false) do
      {:ok, bytes} -> bytes
      :error -> raise ArgumentError, "Not base32: #{text}"
    end
  end
end
