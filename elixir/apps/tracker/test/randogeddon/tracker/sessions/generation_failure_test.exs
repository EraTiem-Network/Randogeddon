defmodule Randogeddon.Tracker.Sessions.GenerationFailureTest do
  # What the admin is told when Generate.py made no seed, as SessionAdminTest.kt has it.

  use ExUnit.Case, async: true

  alias Randogeddon.Core.Models.GenerateResult
  alias Randogeddon.Tracker.Sessions.GenerationFailure
  alias Randogeddon.Tracker.Web.Refusals

  test "a failure names the suspects before the log" do
    celeste = %{game: "Celeste", reason: "named in the error", apworld: "celeste.apworld", from: "0.6.7"}
    refusal = GenerationFailure.refusal(%GenerateResult{log: ["KeyError: 'Dash'"], suspects: [celeste]})
    assert refusal.problem == :generation_suspects
    assert refusal.args["suspects"] == "• Celeste (celeste.apworld, Archipelago 0.6.7): named in the error"
    assert refusal.detail == "KeyError: 'Dash'"

    message = Refusals.english(refusal)
    assert String.starts_with?(message, "Generation failed, possibly because of:\n• Celeste")
    assert String.ends_with?(message, "Generate.py said:\nKeyError: 'Dash'")

    assert GenerationFailure.refusal(%GenerateResult{log: ["boom"]}).problem == :generation_failed
  end

  test "stopped for its time: that is the reason, not a game" do
    log = ["Current fill step (Progression) at 4000/5086 items placed."]
    stopped = GenerationFailure.refusal(%GenerateResult{log: log, stopped_after_minutes: 60})
    assert stopped.problem == :generation_too_long
    assert String.starts_with?(Refusals.english(stopped), "Generating took longer than 60 minutes and was stopped")
  end

  test "World Locks' refusals are said in plain words, before the suspects" do
    suspects = [%{game: "World Locks", reason: "named in the error", apworld: nil, from: nil}]

    log = [
      "Traceback (most recent call last):",
      "Options.OptionError: Not enough filler items in the multiworld to make room for 3 world keys"
    ]

    fillers = GenerationFailure.refusal(%GenerateResult{log: log, suspects: suspects})
    assert fillers.problem == :generation_lock_fillers

    assert String.starts_with?(
             Refusals.english(fillers),
             "Generation failed: the other worlds have too few filler items"
           )

    assert String.ends_with?(fillers.detail, "3 world keys")

    log = ["Options.OptionError: Locks: no world would stay open"]
    assert GenerationFailure.refusal(%GenerateResult{log: log, suspects: suspects}).problem == :generation_all_locked
    open = ["OptionError: at least one world must stay open"]
    assert GenerationFailure.world_locks_refusal(open) == :generation_all_locked
    # Other failures as before
    others = ["Game appears as unbeatable. Aborting.", "No more spots to place"]
    assert GenerationFailure.world_locks_refusal(others) == nil
  end
end
