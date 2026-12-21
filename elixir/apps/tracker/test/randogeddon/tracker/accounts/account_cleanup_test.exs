defmodule Randogeddon.Tracker.Accounts.AccountCleanupTest do
  # AccountCleanupTest.kt: when an account is deleted by itself, and the cleanup's step for it
  use ExUnit.Case, async: true

  alias Ecto.UUID
  alias Randogeddon.Core.Stores.Users.Account
  alias Randogeddon.Core.Stores.Users.AccountActivity
  alias Randogeddon.Tracker.Accounts.AccountCleanup

  @signed_up ~U[2026-01-01 12:00:00Z]

  defp days(at, days), do: DateTime.add(at, days * 86_400, :second)

  defp activity(period, options \\ []) do
    account = %Account{
      id: UUID.generate(),
      name: "Alice",
      email: Keyword.get(options, :email, "alice@example.org"),
      administrator: false,
      created_at: @signed_up,
      signed_up_at: @signed_up,
      auto_delete: period
    }

    %AccountActivity{
      user: account,
      last_session_end: options[:last_end],
      playing: Keyword.get(options, :playing, false),
      warned_at: options[:warned_at]
    }
  end

  test "the period counts from the last session's end, or from the sign-up without one" do
    assert AccountCleanup.deletes_at(activity("3m"), @signed_up) == days(@signed_up, 91)
    finished = days(@signed_up, 40)
    assert AccountCleanup.deletes_at(activity("1y", last_end: finished), finished) == days(finished, 365)
  end

  test "never, and a session that runs, mean no deletion" do
    assert AccountCleanup.deletes_at(activity("never")) == nil
    assert AccountCleanup.deletes_at(activity("2w", last_end: @signed_up, playing: true)) == nil
  end

  test "warned 14 days before, deleted when due, and never right after the warning" do
    account = activity("4w")
    due = days(@signed_up, 28)
    assert AccountCleanup.cleanup_step(account, days(due, -15)) == :nothing
    assert AccountCleanup.cleanup_step(account, days(due, -13)) == :warn
    # Warned only now, at the due date: two more days
    late = %{account | warned_at: due}
    assert AccountCleanup.cleanup_step(late, days(due, 1)) == :nothing
    assert AccountCleanup.cleanup_step(late, days(due, 2)) == :delete
  end

  test "the 2-week period is warned right away" do
    assert AccountCleanup.cleanup_step(activity("2w"), days(@signed_up, 1)) == :warn
  end

  test "a warning is taken back when the deletion moved later" do
    # A new session ended since the warning: the deletion is a year away again
    account = activity("1y", last_end: days(@signed_up, 300), warned_at: days(@signed_up, 360))
    assert AccountCleanup.cleanup_step(account, days(@signed_up, 361)) == :unwarn
    playing = activity("1y", playing: true, warned_at: @signed_up)
    assert AccountCleanup.cleanup_step(playing, days(@signed_up, 1)) == :unwarn
  end

  test "without an address there is no warning, only the deletion" do
    account = activity("4w", email: nil)
    due = days(@signed_up, 28)
    assert AccountCleanup.cleanup_step(account, days(due, -1)) == :nothing
    assert AccountCleanup.cleanup_step(account, due) == :delete
  end

  test "the warning's date as the mail gives it, in the account's language" do
    assert AccountCleanup.date(~U[2027-03-05 10:00:00Z], nil, "en") == "5 March 2027"
    assert AccountCleanup.date(~U[2027-03-05 10:00:00Z], nil, "de") == "05.03.2027"
    # In the account's time zone: late in the evening in UTC is the next day further east
    assert AccountCleanup.date(~U[2027-03-05 23:30:00Z], "+02:00", "en") == "6 March 2027"
  end
end
