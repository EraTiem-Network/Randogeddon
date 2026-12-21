defmodule Randogeddon.Tracker.Accounts.LimitsTest do
  # LimitsTest.kt: wrong logins, mails, the counts under them, how long a login lasts
  use ExUnit.Case, async: true

  alias Ecto.UUID
  alias Randogeddon.Tracker.Accounts.AccountProblemError
  alias Randogeddon.Tracker.Accounts.Counts
  alias Randogeddon.Tracker.Accounts.LoginAttempts
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Accounts.MailLimits

  @minute 60_000
  @day 24 * 60 * @minute

  test "ten wrong tries hold an account's login up until the oldest is ten minutes old" do
    attempts = start_supervised!({LoginAttempts, name: nil})
    alice = LoginAttempts.password(" Alice ")
    for n <- 0..(LoginAttempts.max() - 2), do: LoginAttempts.failed(attempts, alice, n * 1000)
    refute LoginAttempts.blocked?(attempts, alice, 10_000)
    LoginAttempts.failed(attempts, alice, 10_000)
    assert LoginAttempts.blocked?(attempts, alice, 11_000)
    # The name as typed, whatever its case; another account isn't touched, nor are its codes
    assert LoginAttempts.blocked?(attempts, LoginAttempts.password("ALICE"), 11_000)
    refute LoginAttempts.blocked?(attempts, LoginAttempts.password("bob"), 11_000)
    refute LoginAttempts.blocked?(attempts, LoginAttempts.code("alice"), 11_000)
    refute LoginAttempts.blocked?(attempts, LoginAttempts.account_password(UUID.generate()), 11_000)
    # Still held just before the first try is ten minutes old, free right after
    assert LoginAttempts.blocked?(attempts, alice, 10 * @minute - 1)
    refute LoginAttempts.blocked?(attempts, alice, 10 * @minute + 1)
  end

  test "an account sends only so many mails in ten minutes, and in a day" do
    mails = start_supervised!({MailLimits, name: nil})
    # By the account, not its name: a new name doesn't start afresh
    {alice, bob} = {UUID.generate(), UUID.generate()}
    for n <- 0..(MailLimits.soon() - 1), do: MailLimits.count(mails, alice, n * 1000)
    refused = assert_raise AccountProblemError, fn -> MailLimits.count(mails, alice, 60_000) end
    assert refused.status == 429
    assert refused.refusal.problem == :too_many_mails
    # Someone else still sends; Alice again after ten minutes
    MailLimits.count(mails, bob, 60_000)
    MailLimits.count(mails, alice, 11 * @minute)
    # Over the day: 10 every 11 minutes, until the day's limit
    sent = MailLimits.soon() + 1

    now =
      Enum.reduce(sent..(MailLimits.daily() - 1)//1, 22 * @minute, fn _sent, now ->
        MailLimits.count(mails, alice, now)
        now + 2 * @minute
      end)

    assert_raise AccountProblemError, fn -> MailLimits.count(mails, alice, now + 11 * @minute) end
    # The next day she sends again
    assert MailLimits.count(mails, alice, now + @day + @minute) == :ok
  end

  defp count(counts, key, now), do: counts |> Counts.of(key, now) |> elem(0)

  test "counts forget what is older than their window" do
    counts = (10 * @minute) |> Counts.new() |> Counts.add("k", 0) |> Counts.add("k", 5 * @minute)
    assert count(counts, "k", 9 * @minute) == 2
    assert count(counts, "k", 12 * @minute) == 1
    assert count(counts, "k", 16 * @minute) == 0
    assert count(counts, "other", 0) == 0
  end

  test "many keys are tidied now and then, and what is recent still counts" do
    counts = Enum.reduce(0..24_999, Counts.new(10 * @minute), &Counts.add(&2, "old-#{&1}", 0))
    counts = Enum.reduce(0..24_999, counts, &Counts.add(&2, "new-#{&1}", 11 * @minute))
    assert count(counts, "old-1", 11 * @minute) == 0
    assert count(counts, "new-24999", 11 * @minute) == 1
    counts = Counts.add(counts, "new-0", 12 * @minute)
    assert count(counts, "new-0", 12 * @minute) == 2
  end

  test "a login through the provider lasts a day, a password login a month" do
    assert LoginService.login_duration(LoginService.method(:oidc)) == @day
    assert LoginService.login_duration(LoginService.method(:link)) == @day
    assert LoginService.login_duration(LoginService.method(:password)) == 30 * @day
    assert LoginService.login_duration(LoginService.method(:bridge)) == 30 * @day
  end
end
