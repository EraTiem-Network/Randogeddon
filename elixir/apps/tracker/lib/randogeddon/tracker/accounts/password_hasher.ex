defmodule Randogeddon.Tracker.Accounts.PasswordHasher do
  @moduledoc """
  Argon2id for the login passwords, stored in the PHC string format (`$argon2id$v=19$m=…,t=…,p=…$salt$hash`), so the
  parameters can be raised later without breaking existing hashes (Passwords.kt's `PasswordHasher`).

  A hash of before (the Kotlin tracker's: 19 MiB, 2 iterations, 1 lane) verifies as it is: the numbers are read from the
  string. A new hash can't have those numbers: argon2_elixir takes the memory as a power of two. It gets 16 MiB and 3
  iterations (OWASP's 12 MiB/3 raised to the next power of two), 1 lane, a salt of 16 bytes and a hash of 32.
  """

  alias Randogeddon.Tracker.Accounts.PasswordGenerator

  # The memory as 2^14 KiB (argon2_elixir's m_cost), the iterations, the lanes
  @memory_power 14
  @iterations 3
  @parallelism 1
  @salt_bytes 16
  @hash_bytes 32

  @doc """
  The hash of `password`. Other parameters than the defaults only for tests (hashes made before the parameters were
  raised): `m_cost` (the memory as a power of two in KiB), `t_cost` (the iterations).
  """
  @spec hash(String.t(), keyword()) :: String.t()
  def hash(password, options \\ []) do
    salt = :crypto.strong_rand_bytes(@salt_bytes)

    settings = [
      t_cost: Keyword.get(options, :t_cost, @iterations),
      m_cost: Keyword.get(options, :m_cost, @memory_power),
      parallelism: @parallelism,
      hashlen: @hash_bytes,
      argon2_type: 2,
      format: :encoded
    ]

    # With `format: :encoded` the PHC string alone (the other formats give the raw hash as well)
    case Argon2.Base.hash_password(password, salt, settings) do
      encoded when is_binary(encoded) -> encoded
    end
  end

  @doc "Checked when the name is unknown, so a failed login takes as long either way."
  @spec dummy_hash() :: String.t()
  def dummy_hash do
    case :persistent_term.get({__MODULE__, :dummy}, nil) do
      nil ->
        hash = hash(PasswordGenerator.generate())
        :persistent_term.put({__MODULE__, :dummy}, hash)
        hash

      hash ->
        hash
    end
  end

  @doc """
  Whether `password` is the one of `phc`: Argon2id of version 19 only, with whole numbers for `m`, `t` and `p` and
  base64 for the salt and the hash (as Kotlin checks them); anything else is `false`.
  """
  @spec verify(String.t(), String.t()) :: boolean()
  def verify(password, phc) do
    well_formed?(phc) and Argon2.verify_pass(password, phc)
  rescue
    _error -> false
  end

  # "", "argon2id", "v=19", "m=…,t=…,p=…", salt, hash
  defp well_formed?(phc) do
    case String.split(phc, "$") do
      ["", "argon2id", "v=19", params, salt, hash] -> numbers?(params) and base64?(salt) and base64?(hash)
      _ -> false
    end
  end

  defp numbers?(params) do
    values =
      params
      |> String.split(",")
      |> Map.new(fn part ->
        [key | value] = String.split(part, "=", parts: 2)
        {key, Enum.join(value)}
      end)

    Enum.all?(["m", "t", "p"], &match?({_number, ""}, Integer.parse(Map.get(values, &1, ""))))
  end

  defp base64?(text), do: text != "" and match?({:ok, _bytes}, Base.decode64(text, padding: false))
end
