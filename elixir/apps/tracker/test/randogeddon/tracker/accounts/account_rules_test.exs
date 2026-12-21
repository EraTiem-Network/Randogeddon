defmodule Randogeddon.Tracker.Accounts.AccountRulesTest do
  # AccountRulesTest.kt: the rules the web app and the server share (shared's Accounts.kt)
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Accounts.AutoDelete
  alias Randogeddon.Tracker.Accounts.EmailAddresses
  alias Randogeddon.Tracker.Accounts.PasswordRules
  alias Randogeddon.Tracker.Accounts.UserNames

  test "names have 3 to 32 characters, no @ and no spaces around" do
    assert UserNames.valid?("Bob")
    assert UserNames.valid?("Dark_Lord_42")
    # Letters without accents, digits and _ only
    for name <- ["Dr. Ünicode 42", "Ada Lovelace", "ada-l", "Zoë", "a.b.c", "tab\tbed", "名前名前"],
        do: refute(UserNames.valid?(name), name)

    # Names that would pass for someone with a say here
    for name <- ~w(Admin ADMINISTRATOR moderator Support root Randogeddon system),
        do: refute(UserNames.valid?(name), name)

    assert UserNames.valid?("Administrator_Ada")
    refute UserNames.valid?("Al")
    refute UserNames.valid?(String.duplicate("x", 33))
    refute UserNames.valid?("alice@example.org")
    refute UserNames.valid?(" Alice")
    # Reserved for hosted slots, in any case
    refute UserNames.valid?("Hosted")
    refute UserNames.valid?("hosted")
    assert UserNames.valid?("Hostess")
    refute UserNames.valid?("Al\nice")
  end

  test "addresses are checked roughly and their domain lower-cased" do
    assert EmailAddresses.valid?("alice@example.org")
    refute EmailAddresses.valid?("alice@localhost")
    refute EmailAddresses.valid?("alice example.org")
    assert EmailAddresses.normalize("  Alice.B@Example.ORG ") == "Alice.B@example.org"
    assert EmailAddresses.valid?("alice.b+tracker@mail.example.org")
    # What SMTP or a header would split at, and control characters: such an address never worked
    unsendable = [
      "a<b@example.org",
      "alice@example.org>",
      "a,b@example.org",
      "a;b@example.org",
      "\"a\"@example.org",
      "a\u0000b@example.org",
      "alice@exa\u007Fmple.org",
      "a\u001Bb@example.org"
    ]

    for address <- unsendable, do: refute(EmailAddresses.valid?(address), inspect(address))
  end

  test "passwords need 12 characters" do
    assert PasswordRules.problem("correct horse") == nil
    assert PasswordRules.problem("short").problem == :password_too_short
  end

  # `password` as Bob (bob.builder@example.org) sets it
  defp bobs(password) do
    case PasswordRules.problem(password, "Bobby", "Bob.Builder@example.org") do
      nil -> nil
      refusal -> refusal.problem
    end
  end

  test "without a name or address only the length is checked, the pages' own check" do
    assert PasswordRules.problem("password1234") == nil
    assert PasswordRules.problem("aaaaaaaaaaaa") == nil
    assert PasswordRules.problem("Bobby", "Bobby", nil).problem == :password_too_short
  end

  test "a new password with the account's name or the address's first part in it is refused, in any case" do
    for password <- ["bobby-likes-trains", "ilove BOBBY so much", "my bob.builder thing", "xxBob.Builderxx"],
        do: assert(bobs(password) == :password_has_name, password)

    # A part shorter than 4 characters is in too many words to count
    assert PasswordRules.problem("Alfred builds trains", "Al", "al@example.org") == nil
    # Only what is given: the domain isn't the person's
    assert bobs("example-trains-and-boats") == nil
  end

  test "a repeat, a run or a common word with digits around it is refused" do
    simple = [
      # Repeats: one character, a unit of up to 4, the last time cut short
      "aaaaaaaaaaaa",
      "abcabcabcabc",
      "121212121212",
      "abcdabcdabcdab",
      "XyXyXyXyXyXy",
      # Runs: digits and letters either way, keyboards' rows (QWERTY, QWERTZ), round past the end
      "123456789012",
      "987654321098",
      "abcdefghijkl",
      "zyxwvutsrqpo",
      "qwertzuiopas",
      "qwertyuiopasdf",
      "poiuytrewqmn",
      "xyzabcdefghi",
      # A common word with digits, symbols, spaces or itself again
      "password1234",
      "Password1234!",
      "passwordpassword",
      "Welcome2026!!",
      "randogeddon123",
      "P@ssw0rd2026",
      "123 archipelago 456",
      "Passw0rd-Passw0rd",
      "!!sommer2026!!",
      "L3tm31n123456"
    ]

    for password <- simple, do: assert(bobs(password) == :password_too_simple, password)
  end

  test "a long random password, a phrase of words, and a common word among other words pass" do
    fine = [
      "Kx9#vQ2!mZ7pL4@w",
      "correct horse battery staple",
      "my-password-is-very-long-indeed",
      "sommer regen und tee",
      "password manager forever",
      "abcabcabcabd",
      "1234567890ab",
      "trains2026boats",
      "qwerty is a keyboard"
    ]

    for password <- fine, do: assert(bobs(password) == nil, password)
  end

  test "deletion periods are stored by their code" do
    assert AutoDelete.codes() == ["2w", "4w", "3m", "6m", "1y", "never"]
    assert AutoDelete.of("6m") == "6m"
    assert AutoDelete.of("something else") == "never"
  end
end
