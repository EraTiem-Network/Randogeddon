defmodule Randogeddon.Tracker.Sessions.SessionIdsTest do
  # SessionIdsTest.kt: what a session ID is, what is typed into its field, what is wrong with one; where a session is
  # (live, finishing, paused, ended); the IDs suggested for a new one
  use ExUnit.Case, async: true

  alias Randogeddon.Core.SessionIds
  alias Randogeddon.Core.Stores.SessionFinish.FinishState
  alias Randogeddon.Core.Stores.Sessions
  alias Randogeddon.Tracker.Accounts.UnwantedWords
  alias Randogeddon.Tracker.Sessions.IdSuggestions
  alias Randogeddon.Tracker.Sessions.SessionStatus

  test "a session ID is a DNS label that starts with a letter" do
    for id <- [String.duplicate("x", 40) | ~w(abc friday-chaos s-12345 a1b2)], do: assert(SessionIds.valid?(id), id)

    for id <- [String.duplicate("x", 41) | ~w(ab 12345 -abc abc- Friday a--b a_b a.b admin inspect)] do
      refute SessionIds.valid?(id), id
    end

    assert SessionIds.problem("friday-chaos") == nil
    assert SessionIds.problem("1abc") == {:id_letter_first, []}
    assert SessionIds.problem("friDay") == {:id_characters, []}
    assert SessionIds.problem("inspect") == {:id_reserved, [id: "inspect"]}
    # The reset page's link (#/reset/<token>)
    assert SessionIds.problem("reset") == {:id_reserved, [id: "reset"]}
    # A seed from before gets an ID that passes too
    assert SessionIds.valid?(Sessions.legacy_session_id("23018521088033805910"))
  end

  test "what is typed into a session ID's field is only what a subdomain allows" do
    assert SessionIds.typed("Friday Chaos") == "friday-chaos"
    assert SessionIds.typed("My_Run.2") == "my-run-2"
    assert SessionIds.typed("a--b") == "a-b"
    assert SessionIds.typed("Grün!? Spiel") == "grn-spiel"
    assert SessionIds.typed("ab-") == "ab-"
    assert SessionIds.trim_end(SessionIds.typed("ab-")) == "ab"
    # Nothing before the first letter
    assert SessionIds.typed("2024 run") == "run"
    assert SessionIds.typed("--x1") == "x1"
    assert SessionIds.typed("123") == ""
    # Typed key by key: the space at the end is its hyphen at once
    assert SessionIds.typed("friday ") == "friday-"
    assert SessionIds.typed(SessionIds.typed("friday ") <> "c") == "friday-c"
    assert String.length(SessionIds.typed(String.duplicate("x", 60))) == SessionIds.max_length()
  end

  test "a suggested ID is free, valid and has no unwanted word" do
    taken =
      Enum.reduce(1..100, [], fn _time, taken ->
        id = IdSuggestions.suggest(&(&1 in taken))
        assert SessionIds.valid?(id), id
        refute UnwantedWords.hit?(id), id
        refute id in taken
        [id | taken]
      end)

    assert length(taken) == 100
    # With every pair taken: numbered
    assert IdSuggestions.suggest(&(not String.starts_with?(&1, "session-"))) == "session-2"
  end

  test "a session is live, finishing, paused or ended" do
    t0 = ~N[2026-11-13 20:00:00]
    assert SessionStatus.status_of(nil, 0.0) == :live
    assert SessionStatus.status_of(finish(nil, nil, nil), 50.0) == :live
    assert SessionStatus.status_of(finish(nil, nil, t0), 100.0) == :finishing
    assert SessionStatus.status_of(finish(t0, "Ada", nil), 99.9) == :paused
    assert SessionStatus.status_of(finish(t0, nil, nil), 100.0) == :ended
    assert SessionStatus.name(:finishing) == "finishing"
  end

  defp finish(finished_at, finished_by, due_at),
    do: %FinishState{finished_at: finished_at, finished_by: finished_by, due_at: due_at, keep: false}
end
