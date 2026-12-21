defmodule Randogeddon.Tracker.Accounts.PasswordsTest do
  # PasswordsTest.kt: generated passwords, Argon2id hashes, tokens
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Accounts.PasswordGenerator
  alias Randogeddon.Tracker.Accounts.PasswordHasher
  alias Randogeddon.Tracker.Accounts.Tokens

  test "generated passwords have every class and only characters game clients accept" do
    for _ <- 1..200 do
      password = PasswordGenerator.generate()
      chars = String.graphemes(password)
      assert String.length(password) == 32
      assert password =~ ~r/[a-z]/, password
      assert password =~ ~r/[A-Z]/, password
      assert password =~ ~r/[0-9]/, password
      assert Enum.any?(chars, &String.contains?(PasswordGenerator.symbols(), &1)), password
      # Printable ASCII without spaces, quotes or backslashes
      assert Enum.all?(chars, fn <<c>> -> c in 0x21..0x7E and <<c>> not in ["\"", "'", "`", "\\"] end), password
    end

    assert PasswordGenerator.generate() != PasswordGenerator.generate()
  end

  test "argon2id hashes verify only the right password" do
    hash = PasswordHasher.hash("correct horse")
    # Today's parameters (Kotlin's were m=19456,t=2: argon2_elixir takes the memory as a power of two)
    assert String.starts_with?(hash, "$argon2id$v=19$m=16384,t=3,p=1$"), hash
    assert PasswordHasher.verify("correct horse", hash)
    refute PasswordHasher.verify("correct horse!", hash)
    # Same password, new salt
    assert hash != PasswordHasher.hash("correct horse")
  end

  test "a hash of the Kotlin tracker's parameters verifies" do
    # RFC 9106's reference implementation's test of Argon2id ("password", salt "somesalt", m=65536, t=2, p=1)
    reference = "$argon2id$v=19$m=65536,t=2,p=1$c29tZXNhbHQ$CTFhFdXPJO1aFaMaO6Mm5c8y7cJHAph8ArZWb2GRPPc"
    assert PasswordHasher.verify("password", reference)
    refute PasswordHasher.verify("passwort", reference)
  end

  test "a hash with the Kotlin tracker's own parameters (m=19456: no power of two) verifies" do
    # Written with m=19456, t=2, p=1, a 16-byte salt and a 32-byte hash, as Kotlin's PasswordHasher writes them (by
    # argon2-cffi, the reference implementation), so the hashes stored by the Kotlin tracker keep working here
    kotlin = "$argon2id$v=19$m=19456,t=2,p=1$E5FYG4PxuhDDN/lFNqPhRw$YhyiB3fi83BTAWkl38cxOerTz1PPAn7PbxrmjNHKRUA"
    assert PasswordHasher.verify("made-up test password", kotlin)
    refute PasswordHasher.verify("made-up test password!", kotlin)
  end

  test "the parameters are read from the hash, other algorithms and broken hashes fail" do
    # Made with other parameters than today's (as before raising them): verify reads them from the string
    older = PasswordHasher.hash("pw", m_cost: 13, t_cost: 1)
    assert String.starts_with?(older, "$argon2id$v=19$m=8192,t=1,p=1$"), older
    assert PasswordHasher.verify("pw", older)
    # The same salt and hash with other numbers don't match
    ["", _type, _version, _params, salt, hash] = String.split(older, "$")
    refute PasswordHasher.verify("pw", "$argon2id$v=19$m=19456,t=2,p=1$#{salt}$#{hash}")
    refute PasswordHasher.verify("pw", "$argon2i$v=19$m=19456,t=2,p=1$#{salt}$#{hash}")
    refute PasswordHasher.verify("pw", "not a hash")
    refute PasswordHasher.verify("pw", "$argon2id$v=19$m=x,t=2,p=1$AAAA$AAAA")
  end

  test "tokens are random and stored only as their hash" do
    token = Tokens.new_token()
    # 32 bytes, base64url without padding
    assert String.length(token) == 43
    assert token != Tokens.new_token()
    assert String.length(Tokens.token_hash(token)) == 64
    assert Tokens.token_hash(token) == Tokens.token_hash(token)
    # SHA-256 in lowercase hex, two digits a byte (as the stored hashes of before)
    assert Tokens.token_hash("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    assert Tokens.hex(<<0, 255, 127, 128>>) == "00ff7f80"
    # A bridge key's 48 bytes
    key = Tokens.new_token(48)
    assert String.length(key) == 64
    assert key =~ ~r/\A[A-Za-z0-9_-]+\z/
  end
end
