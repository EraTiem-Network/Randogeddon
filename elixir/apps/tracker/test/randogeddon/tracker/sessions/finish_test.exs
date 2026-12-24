defmodule Randogeddon.Tracker.Sessions.FinishTest do
  # When a session finishes by itself, how long it can be reopened and when it is deleted, as FinishTest.kt has it.

  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Sessions.PastSessions
  alias Randogeddon.Tracker.Sessions.SessionLifecycle
  alias Randogeddon.Tracker.Sessions.SessionStatus

  @now ~N[2026-11-13 20:00:00]

  test "a finished session's open invitations go, unless another running session has them" do
    part = ["signed-up", "invited", "invited-elsewhere"]
    invited = ["invited", "invited-elsewhere"]
    assert SessionLifecycle.invitations_to_cancel(part, ["invited-elsewhere"], invited) == ["invited"]
  end

  test "the countdown starts when every slot is done, and finishes when it runs out" do
    assert SessionLifecycle.finish_step(true, nil, false, @now) == :arm
    assert SessionLifecycle.finish_step(true, NaiveDateTime.add(@now, 60), false, @now) == :none
    assert SessionLifecycle.finish_step(true, @now, false, @now) == :finish
    assert SessionLifecycle.finish_step(true, NaiveDateTime.add(@now, -5), false, @now) == :finish
  end

  test "a slot that isn't done any more stops it" do
    assert SessionLifecycle.finish_step(false, NaiveDateTime.add(@now, 60), false, @now) == :disarm
    assert SessionLifecycle.finish_step(false, nil, false, @now) == :none
  end

  test "after an admin cancelled it, it doesn't start again on its own" do
    assert SessionLifecycle.finish_step(true, nil, true, @now) == :none
  end

  test "reopening within 14 days, unless it was completed" do
    assert PastSessions.reopen_until(@now, false) == ~N[2026-11-27 20:00:00]
    assert PastSessions.reopen_until(@now, true) == nil
    assert SessionStatus.completed?(100.0)
    refute SessionStatus.completed?(99.9)
    refute SessionStatus.completed?(nil)
  end

  test "a past session is deleted 90 days after it finished, unless kept or turned off" do
    assert PastSessions.deletes_at(@now, false, 90) == ~N[2027-02-11 20:00:00]
    assert PastSessions.deletes_at(@now, true, 90) == nil
    assert PastSessions.deletes_at(@now, false, 0) == nil
    # Auto-deletion enabled again 10 days later: 90 days from then; a date before the finish doesn't count
    assert PastSessions.deletes_at(@now, false, 90, NaiveDateTime.add(@now, 10, :day)) == ~N[2027-02-21 20:00:00]
    assert PastSessions.deletes_at(@now, false, 90, NaiveDateTime.add(@now, -60)) == ~N[2027-02-11 20:00:00]
  end
end
