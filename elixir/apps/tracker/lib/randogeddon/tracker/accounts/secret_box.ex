defmodule Randogeddon.Tracker.Accounts.SecretBox do
  @moduledoc """
  Encrypts the TOTP secrets (AES-256-GCM; base64 of the 12-byte IV, the cipher text and the 16-byte tag, without
  additional data: the stored secrets are in this format): a database dump alone doesn't give anyone's second factor.
  The key is `TOTP_KEY` (base64 of 32 bytes), kept outside the database: without one the tracker doesn't start
  (`from/1`).
  """

  alias Randogeddon.Tracker.Accounts.Tokens

  @enforce_keys [:key]
  defstruct [:key]

  @type t :: %__MODULE__{key: <<_::256>>}

  # Never in a log line or a crash report
  defimpl Inspect do
    @spec inspect(term(), Inspect.Opts.t()) :: String.t()
    def inspect(_box, _options), do: "#SecretBox<>"
  end

  @doc "The box of `key`; it must be 32 bytes."
  @spec new(binary()) :: t()
  def new(key) when byte_size(key) == 32, do: %__MODULE__{key: key}

  def new(_key), do: raise(ArgumentError, "The TOTP key must be 32 bytes (base64 in TOTP_KEY)")

  @doc "The box of `configured`, `TOTP_KEY` as it is set; or why there is none."
  @spec from(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from(configured) do
    case configured |> String.trim() |> Base.decode64() do
      {:ok, <<_key::256>> = key} ->
        {:ok, new(key)}

      {:ok, ""} ->
        {:error,
         "TOTP_KEY is not set (openssl rand -base64 32); one that had a key file until 0.27.5 takes what that holds, " <>
           "else every two-factor login has to be set up again"}

      _other ->
        {:error, "TOTP_KEY is not base64 of 32 bytes (openssl rand -base64 32)"}
    end
  end

  @doc "`plain`, encrypted: base64 of the IV, the cipher text and the tag."
  @spec seal(t(), binary()) :: String.t()
  def seal(%__MODULE__{key: key}, plain) do
    iv = :crypto.strong_rand_bytes(12)
    {cipher, tag} = :crypto.crypto_one_time_aead(:aes_256_gcm, key, iv, plain, "", 16, true)
    Base.encode64(iv <> cipher <> tag)
  end

  @doc "What `sealed` holds; raises `ArgumentError` if it was changed, or sealed with another key."
  @spec open(t(), String.t()) :: binary()
  def open(%__MODULE__{key: key}, sealed) do
    bytes = Base.decode64!(sealed)
    if byte_size(bytes) < 28, do: raise(ArgumentError, "Not a sealed secret")
    cipher_size = byte_size(bytes) - 28
    <<iv::binary-size(12), cipher::binary-size(^cipher_size), tag::binary-size(16)>> = bytes

    case :crypto.crypto_one_time_aead(:aes_256_gcm, key, iv, cipher, "", tag, false) do
      plain when is_binary(plain) -> plain
      :error -> raise ArgumentError, "The secret doesn't open with this key"
    end
  end

  @doc """
  A keyed hash of `text` (HMAC-SHA256, hex) under a key of its own made from this one for `purpose`: what is stored of
  a short secret, which a plain hash would give away to anyone with the database.
  """
  @spec mac(t(), String.t(), String.t()) :: String.t()
  def mac(%__MODULE__{key: key}, purpose, text) do
    own = :crypto.mac(:hmac, :sha256, key, purpose)
    Tokens.hex(:crypto.mac(:hmac, :sha256, own, text))
  end
end
