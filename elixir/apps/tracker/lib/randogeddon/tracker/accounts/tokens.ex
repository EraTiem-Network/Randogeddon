defmodule Randogeddon.Tracker.Accounts.Tokens do
  @moduledoc """
  Random tokens and what is stored of them (Passwords.kt's `newToken` and `tokenHash`): a login token for the session
  cookie (256 bits), a bridge key, a link's token; only its SHA-256 goes into the database, so a leak of it doesn't
  hand out logins.
  """

  @doc "A random token of `bytes` bytes, URL-safe base64 without padding."
  @spec new_token(pos_integer()) :: String.t()
  def new_token(bytes \\ 32), do: bytes |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)

  @doc "What is stored of a token: its SHA-256 in lowercase hex."
  @spec token_hash(String.t()) :: String.t()
  def token_hash(token), do: :sha256 |> :crypto.hash(token) |> hex()

  @doc "Bytes in lowercase hex, two digits a byte (util/Crypto.kt's `hex`)."
  @spec hex(binary()) :: String.t()
  def hex(bytes), do: Base.encode16(bytes, case: :lower)
end
