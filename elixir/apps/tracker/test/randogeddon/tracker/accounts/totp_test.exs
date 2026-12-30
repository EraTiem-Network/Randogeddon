defmodule Randogeddon.Tracker.Accounts.TotpTest do
  # Codes, base32, the link and its QR code, sealed secrets, recovery codes, pending logins, keyed hashes
  use ExUnit.Case, async: true

  alias Ecto.UUID
  alias Randogeddon.Tracker.Accounts.Base32
  alias Randogeddon.Tracker.Accounts.PendingLogins
  alias Randogeddon.Tracker.Accounts.Qr
  alias Randogeddon.Tracker.Accounts.RecoveryCodes
  alias Randogeddon.Tracker.Accounts.SecretBox
  alias Randogeddon.Tracker.Accounts.Tokens
  alias Randogeddon.Tracker.Accounts.Totp

  defp key, do: :binary.list_to_bin(Enum.to_list(0..31))

  # RFC 6238, appendix B: the SHA-1 test vectors (8 digits)
  test "codes match the RFC's test vectors" do
    secret = "12345678901234567890"

    for {time, code} <- [{59, "94287082"}, {1_111_111_109, "07081804"}, {1_234_567_890, "89005924"}],
        do: assert(Totp.code(secret, div(time, 30), 8) == code, "at #{time}")

    assert Totp.code(secret, div(20_000_000_000, 30), 8) == "65353130"
    assert Totp.code(secret, div(59, 30)) == "287082"
  end

  test "a code counts for its step and the ones next to it, nothing else" do
    secret = Totp.new_secret()
    now = 1_800_000_000_000
    step = Totp.step(now)
    assert Totp.match(secret, Totp.code(secret, step), now) == step
    assert Totp.match(secret, Totp.code(secret, step - 1), now) == step - 1
    spaced = " " <> (secret |> Totp.code(step + 1) |> String.split_at(3) |> Tuple.to_list() |> Enum.join(" ")) <> " "
    assert Totp.match(secret, spaced, now) == step + 1
    assert Totp.match(secret, Totp.code(secret, step - 2), now) == nil
    assert Totp.match(secret, "12345", now) == nil
    assert Totp.match(secret, "abcdef", now) == nil
  end

  test "base32 as RFC 4648 has it, without padding" do
    assert Base32.encode("foobar") == "MZXW6YTBOI"
    assert Base32.decode("mzxw6ytboi======") == "foobar"
    secret = Totp.new_secret()
    assert Base32.decode(Base32.encode(secret)) == secret
  end

  test "the link authenticator apps scan" do
    uri = Totp.uri("foobar", "Dr. Ünicode")

    assert uri ==
             "otpauth://totp/Randogeddon:Dr.%20%C3%9Cnicode?secret=MZXW6YTBOI&issuer=Randogeddon&algorithm=SHA1" <>
               "&digits=6&period=30"

    code = Qr.of(uri)
    assert String.starts_with?(code.svg, "<svg") and String.contains?(code.svg, "<path d=\"M")
    size = length(code.rows)
    assert size >= 21
    assert Enum.all?(code.rows, &(String.length(&1) == size and &1 =~ ~r/\A[01]+\z/))
  end

  test "secrets are sealed with the key, and a changed one doesn't open" do
    box = SecretBox.new(key())
    secret = Totp.new_secret()
    sealed = SecretBox.seal(box, secret)
    assert sealed != SecretBox.seal(box, secret)
    assert SecretBox.open(box, sealed) == secret
    {head, tail} = String.split_at(sealed, -4)
    tampered = head <> if(tail == "AAAA", do: "BBBB", else: "AAAA")
    assert_raise ArgumentError, fn -> SecretBox.open(box, tampered) end
    assert_raise ArgumentError, fn -> SecretBox.open(SecretBox.new(<<0::256>>), sealed) end
  end

  test "TOTP_KEY is base64 of 32 bytes, and why there is no box without it" do
    {:ok, box} = SecretBox.from(" #{Base.encode64(key())}\n")
    assert SecretBox.open(box, SecretBox.seal(SecretBox.new(key()), "secret")) == "secret"
    assert {:error, "TOTP_KEY is not set" <> _how} = SecretBox.from(" ")
    for wrong <- ["a2V5", "not base64!"], do: assert({:error, "TOTP_KEY is not base64" <> _} = SecretBox.from(wrong))
  end

  test "recovery codes are 10 of xxxx-xxxx, compared without case, spaces or dashes" do
    codes = RecoveryCodes.generate()
    assert length(Enum.uniq(codes)) == 10
    assert Enum.all?(codes, &(&1 =~ ~r/\A[a-z2-9]{4}-[a-z2-9]{4}\z/))
    [code | _] = codes
    typed = " " <> (code |> String.upcase() |> String.replace("-", " ")) <> " "
    assert RecoveryCodes.normalize(code) == RecoveryCodes.normalize(typed)
    assert RecoveryCodes.looks_like?(code)
    refute RecoveryCodes.looks_like?("123456")
  end

  test "a pending login lasts 5 minutes and 5 wrong codes" do
    pending = start_supervised!({PendingLogins, name: nil})
    user = UUID.generate()
    token = PendingLogins.create(pending, user, 0)
    assert PendingLogins.user_of(pending, token, 60_000) == user
    assert PendingLogins.user_of(pending, token, 5 * 60_000) == nil
    other = PendingLogins.create(pending, user, 0)
    for _ <- 1..4, do: PendingLogins.wrong_code(pending, other)
    assert PendingLogins.user_of(pending, other, 1) == user
    PendingLogins.wrong_code(pending, other)
    assert PendingLogins.user_of(pending, other, 1) == nil
    done = PendingLogins.create(pending, user, 0)
    PendingLogins.finish(pending, done)
    assert PendingLogins.user_of(pending, done, 1) == nil
  end

  test "a new password forgets the pending logins of its account only" do
    pending = start_supervised!({PendingLogins, name: nil})
    {user, other} = {UUID.generate(), UUID.generate()}
    first = PendingLogins.create(pending, user, 0)
    second = PendingLogins.create(pending, user, 0)
    others = PendingLogins.create(pending, other, 0)
    PendingLogins.forget(pending, user)
    assert PendingLogins.user_of(pending, first, 1) == nil
    assert PendingLogins.user_of(pending, second, 1) == nil
    assert PendingLogins.user_of(pending, others, 1) == other
  end

  test "a keyed hash needs the key, and differs by purpose" do
    box = SecretBox.new(key())
    hash = SecretBox.mac(box, "recovery codes", "abcdefgh")
    assert String.length(hash) == 64
    assert hash == SecretBox.mac(box, "recovery codes", "abcdefgh")
    # Not the plain hash a database dump could be searched with, another under another key, purpose or text
    assert hash != Tokens.token_hash("abcdefgh")
    assert hash != SecretBox.mac(SecretBox.new(<<0::256>>), "recovery codes", "abcdefgh")
    assert hash != SecretBox.mac(box, "something else", "abcdefgh")
    assert hash != SecretBox.mac(box, "recovery codes", "abcdefgj")
  end
end
