defmodule Randogeddon.Tracker.Accounts.KeptOutTest do
  # KeptOutTest.kt; the problems' words (ProblemTexts) come with the routes: here the refusals' values
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Stores.Users.Block
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Accounts.Mails
  alias Randogeddon.Tracker.Accounts.MailTexts

  @now ~U[2026-11-17 10:00:00Z]

  defp bob(block \\ nil), do: %User{id: "b0b", name: "bob", password_hash: "hash", block: block}

  defp block(until, reason), do: %Block{at: @now, until: until, reason: reason, by: "admin"}

  test "someone timed out is told until when and why, someone suspended that they are" do
    assert LoginService.kept_out_refusal(bob(), @now) == nil
    timed_out = LoginService.kept_out_refusal(bob(block(DateTime.add(@now, 86_400), "Spam in the chat")), @now)
    assert timed_out.problem == :account_timed_out
    assert timed_out.args == %{"until" => "2026-11-18 10:00 UTC", "reason" => "Spam in the chat"}
    # Without a reason nothing stands in its place
    suspended = LoginService.kept_out_refusal(bob(block(nil, nil)), @now)
    assert suspended.problem == :account_suspended
    assert suspended.args == %{}
    # A time-out that ran out keeps nobody out
    assert LoginService.kept_out_refusal(bob(block(DateTime.add(@now, 60), nil)), DateTime.add(@now, 61)) == nil
  end

  test "the mails say until when and the reason, or leave them out" do
    for language <- ["en", "de"] do
      timed_out = Mails.kept_out("bob@example.org", "bob", "2026-11-18 10:00 UTC", "Spam", language)
      assert timed_out.subject == MailTexts.subject(language, :timed_out)

      assert String.contains?(timed_out.text, "bob") and String.contains?(timed_out.text, "2026-11-18 10:00 UTC") and
               String.contains?(timed_out.text, "Spam"),
             timed_out.text

      suspended = Mails.kept_out("bob@example.org", "bob", nil, nil, language)
      assert suspended.subject == MailTexts.subject(language, :suspended)

      mails = [
        timed_out,
        suspended,
        Mails.let_in("bob@example.org", "bob", language),
        Mails.removed("bob@example.org", "bob", nil, language)
      ]

      for mail <- mails do
        # No margin mark or "null" left in the text, no line of blanks
        refute String.contains?(mail.text, "|") or String.contains?(mail.text, "null"), mail.text
        refute mail.text |> String.split("\n") |> Enum.any?(&(&1 != "" and String.trim(&1) == "")), mail.text
      end

      assert String.contains?(Mails.removed("bob@example.org", "bob", "Spam", language).text, "Spam")
    end
  end
end
