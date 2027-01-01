defmodule Randogeddon.Gateway.LogicTest do
  # Each session's logic with a shell script as logic_run.py (and `sh` as the interpreter): a session whose name says so
  # is never built, the others are and answer each question, the first one late; one answers what blocks a check (check
  # 11 and item 101 after 1.5 s: longer than the usual wait here, not than the full one). The real APWorld library,
  # registered under its name: the logic holds it while it builds. And the internal API's logic routes and a session's
  # deletion with it
  use ExUnit.Case, async: false

  import Plug.Conn
  import Plug.Test

  alias Randogeddon.Core.Models.AvailableRequest
  alias Randogeddon.Core.Models.AvailableSlot
  alias Randogeddon.Core.Models.BlockedCheck
  alias Randogeddon.Core.Models.BlockedItem
  alias Randogeddon.Core.Models.BlockedItemFound
  alias Randogeddon.Core.Models.BlockedItemRequest
  alias Randogeddon.Core.Models.BlockedRequest
  alias Randogeddon.Core.Models.LocksFound
  alias Randogeddon.Core.Models.LogicProgress
  alias Randogeddon.Gateway.Apworlds
  alias Randogeddon.Gateway.InternalApi
  alias Randogeddon.Gateway.Logic
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.SpoilerStages
  alias Randogeddon.Gateway.SpoilerStages.State

  @moduletag :tmp_dir
  @moduletag :linux
  @moduletag :shared_folder

  # The script's answer of what blocks a check: the claw's check in slot 2 is reachable now (one line in the script)
  @blocked_answer ~S"""
  {"blocked": {"slot": 1, "location": 10, "state": "BLOCKED", "by": "ANY", "needs": [
  {"item": 100, "player": 1, "at": [{"slot": 2, "location": 20, "state": "REACHABLE",
  "by": null, "needs": [], "more": 0, "enough": true, "note": null}], "copies": 1}],
  "more": 0, "enough": true, "note": null}}
  """

  # The script's answer where an item lies: one of its two copies is still to come, in slot 2's reachable check
  @blocked_item_answer ~S"""
  {"blocked_item": {"item": {"item": 100, "player": 1, "at": [{"slot": 2,
  "location": 20, "state": "REACHABLE", "by": null, "needs": [], "more": 0,
  "enough": true, "note": null}], "copies": 1}, "placed": 2}}
  """

  @mismatches ~s({"2": "Chest B: not reachable in sphere 1"})

  @script ~S"""
  case "$1" in *never*) sleep 600;; esac
  case "$1" in *glued*)
    echo '[randogeddon-logic] {"ready": true, "slots": [1, 2], "mismatches": MISMATCHES}'
    while read -r question; do
      echo "$question" >> "$(dirname "$1")/questions"
      echo
      printf 'a world prints dots...'
      echo '[randogeddon-logic] {"available": {"1": [7], "2": [8]}, "finishable": {"1": true, "2": false, "3": null}}'
    done
    exit 0;;
  esac
  case "$1" in *blocked*)
    echo '[randogeddon-logic] {"ready": true, "slots": [1, 2]}'
    while read -r question; do
      echo "$question" >> "$(dirname "$1")/questions"
      case "$question" in
        *'"blocked_item"'*'"item":101'*) sleep 1.5; echo '[randogeddon-logic] BLOCKED_ITEM_ANSWER';;
        *'"blocked_item"'*'"item":404'*) echo '[randogeddon-logic] {"blocked_item": null}';;
        *'"blocked_item"'*) echo '[randogeddon-logic] BLOCKED_ITEM_ANSWER';;
        *'"location":404'*) echo '[randogeddon-logic] {"blocked": null}';;
        *'"location":12'*) read -r stop; echo "$stop" >> "$(dirname "$1")/questions"
          echo '[randogeddon-logic] {"blocked": null}';;
        *'"location":11'*) sleep 1.5; echo '[randogeddon-logic] BLOCKED_ANSWER';;
        *) echo '[randogeddon-logic] BLOCKED_ANSWER';;
      esac
    done
    exit 0;;
  esac
  case "$1" in *broken*) echo 'Traceback (most recent call last):'; exit 3;; esac
  echo '[randogeddon-logic] {"ready": true}'
  n=0
  while read -r question; do
    n=$((n+1))
    [ $n = 1 ] && sleep 1.5
    echo "[randogeddon-logic] {\"available\": {\"1\": [$n]}}"
  done
  """

  @ids ["never-built", "quick-fox", "calm-heron", "glued-fox", "blocked-owl", "broken-elk"]

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "archipelago")
    data = Path.join(tmp, "data")
    home = Path.join(root, "0.6.8")
    File.mkdir_p!(home)
    File.write!(Path.join(home, "MultiServer.py"), "")

    script =
      @script
      |> String.replace("BLOCKED_ITEM_ANSWER", String.replace(@blocked_item_answer, "\n", " "))
      |> String.replace("BLOCKED_ANSWER", String.replace(@blocked_answer, "\n", " "))
      |> String.replace("MISMATCHES", @mismatches)

    File.write!(Path.join(home, "logic_run.py"), script)
    dirs = SessionDirs.new(data)

    for id <- @ids do
      dir = SessionDirs.dir(dirs, id)
      File.mkdir_p!(dir)
      File.write!(Path.join(dir, "AP_1.zip"), "")
      :ok = SpoilerStages.save(dirs, id, %State{seed: 1, release: "0.6.8"})
    end

    temp = Path.join(tmp, "temp")

    start_supervised!(
      {Apworlds,
       ap_root: root,
       library: Path.join(data, "apworlds"),
       manual: nil,
       python: "sh",
       user: nil,
       temp_parent: temp,
       name: Apworlds}
    )

    logic =
      start_supervised!(
        {Logic,
         ap_root: root,
         data_dir: data,
         spawner: {:command, ["sh"]},
         apworlds: Apworlds,
         user: nil,
         temp_parent: temp,
         socket_parent: temp,
         at_once: 1,
         answer_time: 1_000,
         blocked_time: 1_000,
         full_blocked_time: 5_000}
      )

    %{logic: logic, dirs: dirs}
  end

  defp await(what, within \\ 5_000) do
    deadline = System.monotonic_time(:millisecond) + within
    await_until(what, deadline)
  end

  defp await_until(what, deadline) do
    cond do
      what.() ->
        :ok

      System.monotonic_time(:millisecond) > deadline ->
        flunk("not within the time")

      true ->
        Process.sleep(20)
        await_until(what, deadline)
    end
  end

  defp texts(logic, id) do
    case Logic.log(logic, id, 0) do
      nil -> []
      %{lines: lines} -> Enum.map(lines, & &1.text)
    end
  end

  defp logged?(logic, id, text), do: Enum.any?(texts(logic, id), &String.contains?(&1, text))

  defp status(logic, id) do
    case Logic.progress(logic, id) do
      %LogicProgress{status: status} -> status
      nil -> nil
    end
  end

  defp running(logic, id) do
    :ok = Logic.server_running(logic, id)
    await(fn -> status(logic, id) == :running end)
  end

  defp questions(dirs, id), do: dirs |> SessionDirs.dir(id) |> Path.join("questions") |> File.read!()
  defp question_lines(dirs, id), do: dirs |> questions(id) |> String.split("\n", trim: true)

  defp blocked_chain do
    at = [%BlockedCheck{slot: 2, location: 20, state: "REACHABLE"}]

    %BlockedCheck{
      slot: 1,
      location: 10,
      state: "BLOCKED",
      by: "ANY",
      needs: [%BlockedItem{item: 100, player: 1, at: at, copies: 1}]
    }
  end

  defp blocked_item_found do
    at = [%BlockedCheck{slot: 2, location: 20, state: "REACHABLE"}]
    %BlockedItemFound{item: %BlockedItem{item: 100, player: 1, at: at, copies: 1}, placed: 2}
  end

  defp slots, do: [%AvailableSlot{slot: 1, items: [5], checked: []}, %AvailableSlot{slot: 2, items: [], checked: [21]}]

  defp blocked_question do
    %BlockedRequest{slots: slots(), slot: 1, location: 10, locks: %LocksFound{slot: 9, items: [77]}, depth: 3, most: 2}
  end

  defp item_question do
    %BlockedItemRequest{slots: slots(), slot: 1, item: 100, locks: %LocksFound{slot: 9, items: [77]}, depth: 3, most: 2}
  end

  test "ending a logic while it is built frees its build place and the library at once", %{logic: logic} do
    :ok = Logic.server_running(logic, "never-built")
    await(fn -> logged?(logic, "never-built", "Building") end)
    :ok = Logic.stop(logic, "never-built")
    # A change of the library waits for no build any more
    task = Task.async(fn -> Apworlds.sync_all(Apworlds) end)
    assert Task.await(task, 2_000) == :ok
    # The one build place is free: the next session's logic is built
    running(logic, "quick-fox")
  end

  test "after a late answer, each question gets its own", %{logic: logic} do
    running(logic, "calm-heron")
    question = %AvailableRequest{slots: [%AvailableSlot{slot: 1, items: [], checked: []}]}
    # The first answer comes after the wait
    assert Logic.available(logic, "calm-heron", question) == nil
    # The late one is dropped: the second question's answer is the second
    assert Logic.available(logic, "calm-heron", question).locations == %{1 => [2]}
    third = Logic.available(logic, "calm-heron", question)
    assert third.locations == %{1 => [3]}
    assert third.available == %{1 => 1}
    # A logic that doesn't say whether the goals are in reach (before 0.24.4): none is known
    assert third.finishable == %{}
  end

  test "an answer after what a world printed is taken, the mismatches come with every answer, said once", ctx do
    %{logic: logic, dirs: dirs} = ctx
    running(logic, "glued-fox")
    two = [%AvailableSlot{slot: 1, items: [], checked: []}, %AvailableSlot{slot: 2, items: [], checked: []}]
    request = %AvailableRequest{slots: two, locks: %LocksFound{slot: 9, items: [77]}}
    answer = Logic.available(logic, "glued-fox", request)
    assert answer.locations == %{1 => [7], 2 => [8]}
    assert answer.mismatches == %{2 => "Chest B: not reachable in sphere 1"}
    # Whether each goal is in reach; a slot it can't tell for has none
    assert answer.finishable == %{1 => true, 2 => false}
    # Only the asked slots'
    assert Logic.available(logic, "glued-fox", %AvailableRequest{slots: Enum.take(two, 1)}).mismatches == %{}
    log = texts(logic, "glued-fox")
    assert Enum.count(log, &String.contains?(&1, "Chest B")) == 1, inspect(log)
    assert "a world prints dots..." in log, inspect(log)
    refute Enum.any?(log, &(String.trim(&1) == "")), inspect(log)
    # The question as the script reads it: the keys found, and its number
    asked = hd(question_lines(dirs, "glued-fox"))
    assert String.contains?(asked, ~s("locks":{"slot":9,"items":[77]})) and String.contains?(asked, ~s("id":1)), asked
  end

  test "what blocks a check is asked as the script reads it and answered with its chain", ctx do
    %{logic: logic, dirs: dirs} = ctx
    running(logic, "blocked-owl")
    assert Logic.blocked(logic, "blocked-owl", blocked_question()) == blocked_chain()
    # The slots and the keys found as for the available checks, the check and how far to follow it under "blocked"
    expected =
      ~s({"slots":[{"slot":1,"items":[5],"checked":[]},{"slot":2,"items":[],"checked":[21]}],) <>
        ~s("locks":{"slot":9,"items":[77]},) <>
        ~s("blocked":{"slot":1,"location":10,"depth":3,"most":2,"full":false,"nearest":false},"id":1})

    assert hd(question_lines(dirs, "blocked-owl")) == expected
  end

  test "a question resolved fully carries full and waits the longer time", %{logic: logic, dirs: dirs} do
    running(logic, "blocked-owl")
    # The script takes 1.5 s for check 11: longer than the usual wait (1 s here), not than the full one (5 s here)
    slow = %{blocked_question() | location: 11}
    assert Logic.blocked(logic, "blocked-owl", slow) == nil
    # The late answer of the one before is dropped: this one gets its own
    assert Logic.blocked(logic, "blocked-owl", %{slow | full: true}) == blocked_chain()
    # Where an item lies alike
    slow_item = %{item_question() | item: 101}
    assert Logic.blocked_item(logic, "blocked-owl", slow_item) == nil
    assert Logic.blocked_item(logic, "blocked-owl", %{slow_item | full: true}) == blocked_item_found()
    # Asked as the script reads it: whether fully beside how far
    asked = question_lines(dirs, "blocked-owl")
    assert length(asked) == 4, inspect(asked)
    [first, second, _third, fourth] = asked
    how = &~s("depth":3,"most":2,"full":#{&1},"nearest":false})
    assert String.contains?(first, ~s("blocked":{"slot":1,"location":11,) <> how.(false)), first
    assert String.contains?(second, ~s("blocked":{"slot":1,"location":11,) <> how.(true)), second
    assert String.contains?(fourth, ~s("blocked_item":{"slot":1,"item":101,) <> how.(true)), fourth
  end

  test "a chain resolved fully can be stopped, those waiting for their turn with it", %{logic: logic, dirs: dirs} do
    running(logic, "blocked-owl")
    # Check 12 is worked out until the script is told to stop
    endless = %{blocked_question() | location: 12, full: true}
    first = Task.async(fn -> Logic.blocked(logic, "blocked-owl", endless) end)
    await(fn -> File.exists?(Path.join(SessionDirs.dir(dirs, "blocked-owl"), "questions")) end)
    waiting = Task.async(fn -> Logic.blocked_item(logic, "blocked-owl", %{item_question() | full: true}) end)
    usual = Task.async(fn -> Logic.blocked(logic, "blocked-owl", blocked_question()) end)
    Process.sleep(200)
    stop = fn id -> call(options(logic, true), :post, "/internal/sessions/#{id}/logic/stop-full", "").status end
    assert stop.("blocked-owl") == 204
    assert Task.await_many([first, waiting, usual]) == [nil, nil, blocked_chain()]
    assert [asked, ~s({"stop":1}), _usual] = question_lines(dirs, "blocked-owl")
    assert String.ends_with?(asked, ~s("id":1}))
    # Nothing to stop: a usual question isn't; no logic
    assert stop.("blocked-owl") == 204
    assert Logic.blocked(logic, "blocked-owl", blocked_question()) == blocked_chain()
    assert stop.("quick-fox") == 204
  end

  test "a question that waited too long for its turn isn't asked any more", %{logic: logic, dirs: dirs} do
    running(logic, "blocked-owl")
    slow = Task.async(fn -> Logic.blocked(logic, "blocked-owl", %{blocked_question() | location: 11, full: true}) end)
    await(fn -> File.exists?(Path.join(SessionDirs.dir(dirs, "blocked-owl"), "questions")) end)
    # The one before takes 1.5 s, a usual question waits 1 s
    assert Logic.blocked(logic, "blocked-owl", blocked_question()) == nil
    assert Task.await(slow) == blocked_chain()
    assert length(question_lines(dirs, "blocked-owl")) == 1
  end

  test "no chain without an answer for the slot or without a running logic", %{logic: logic} do
    # Not running
    assert Logic.blocked(logic, "blocked-owl", blocked_question()) == nil
    running(logic, "blocked-owl")
    # The logic has no answer for it
    assert Logic.blocked(logic, "blocked-owl", %{blocked_question() | location: 404}) == nil
    # The next question gets its own answer
    assert Logic.blocked(logic, "blocked-owl", blocked_question()) == blocked_chain()
  end

  test "where an item lies is asked as the script reads it and answered with its checks", ctx do
    %{logic: logic, dirs: dirs} = ctx
    running(logic, "blocked-owl")
    assert Logic.blocked_item(logic, "blocked-owl", item_question()) == blocked_item_found()
    # The slots and the keys found as for the available checks, the item and how far to follow its checks under
    # "blocked_item"
    expected =
      ~s({"slots":[{"slot":1,"items":[5],"checked":[]},{"slot":2,"items":[],"checked":[21]}],) <>
        ~s("locks":{"slot":9,"items":[77]},) <>
        ~s("blocked_item":{"slot":1,"item":100,"depth":3,"most":2,"full":false,"nearest":false},"id":1})

    assert hd(question_lines(dirs, "blocked-owl")) == expected
  end

  test "no item's checks without an answer for the slot or without a running logic", %{logic: logic} do
    # Not running
    assert Logic.blocked_item(logic, "blocked-owl", item_question()) == nil
    running(logic, "blocked-owl")
    # The logic has no answer for it
    assert Logic.blocked_item(logic, "blocked-owl", %{item_question() | item: 404}) == nil
    # The next question gets its own answer, a check's question too
    assert Logic.blocked_item(logic, "blocked-owl", item_question()) == blocked_item_found()
    assert Logic.blocked(logic, "blocked-owl", blocked_question()) == blocked_chain()
  end

  test "a failed build stays failed until it is built again, its end in its log", %{logic: logic} do
    :ok = Logic.server_running(logic, "broken-elk")
    await(fn -> status(logic, "broken-elk") == :failed end)
    assert %LogicProgress{problem: "it ended with exit code 3"} = Logic.progress(logic, "broken-elk")
    assert logged?(logic, "broken-elk", "Traceback (most recent call last):")
    assert logged?(logic, "broken-elk", "[gateway] It ended with exit code 3")
    # Its game server again: not built again
    :ok = Logic.server_running(logic, "broken-elk")
    assert status(logic, "broken-elk") == :failed
    # Built again by hand: the log goes on
    assert Logic.rebuild(logic, "broken-elk")
    await(fn -> Enum.count(texts(logic, "broken-elk"), &(&1 == "[gateway] It ended with exit code 3")) == 2 end)
  end

  test "a session without its seed's inputs has no logic, one never started is stopped", ctx do
    %{logic: logic, dirs: dirs} = ctx
    assert Logic.progress(logic, "lone-wolf") == nil
    refute Logic.rebuild(logic, "lone-wolf")
    assert Logic.log(logic, "lone-wolf", 0) == nil
    assert %LogicProgress{status: :stopped} = Logic.progress(logic, "quick-fox")
    # Its seed gone: its build fails with why
    File.rm!(Path.join(SessionDirs.dir(dirs, "quick-fox"), "AP_1.zip"))
    :ok = Logic.server_running(logic, "quick-fox")
    await(fn -> status(logic, "quick-fox") == :failed end)
    assert logged?(logic, "quick-fox", "[gateway] Failed: it has no seed")
  end

  test "it ends a while after its game server, unless that one runs again", %{logic: logic} do
    running(logic, "quick-fox")
    :ok = Logic.server_ended(logic, "quick-fox")
    # Not yet: at least 10 minutes
    assert Logic.sweep(logic, 0) == []
    assert status(logic, "quick-fox") == :running
    # Running again: nothing to end
    :ok = Logic.server_running(logic, "quick-fox")
    assert Logic.sweep(logic, 0) == []
    :ok = Logic.stop(logic, "quick-fox")
    assert status(logic, "quick-fox") == :stopped
    # Forgotten: its log too
    :ok = Logic.forget(logic, "quick-fox")
    assert Logic.log(logic, "quick-fox", 0) == nil
  end

  # The routes

  defp options(logic, removed) do
    test = self()

    InternalApi.init(
      token: fn -> "s3cret" end,
      version: fn -> "0.26.8" end,
      versions: fn -> ["0.6.8"] end,
      logic: logic,
      remove_session: fn id, purge ->
        send(test, {:removed, id, purge})
        removed
      end
    )
  end

  defp call(options, method, path, body \\ nil) do
    method
    |> conn(path, body)
    |> put_req_header("authorization", "Bearer s3cret")
    |> put_req_header("content-type", "application/json")
    |> InternalApi.call(options)
  end

  test "the blocked route answers the chain, or 404", %{logic: logic} do
    running(logic, "blocked-owl")
    options = options(logic, true)
    ask = fn id, request -> call(options, :post, "/internal/sessions/#{id}/logic/blocked", request) end
    answer = ask.("blocked-owl", BlockedRequest.to_json(blocked_question()))
    assert answer.status == 200
    assert BlockedCheck.from_json(answer.resp_body) == {:ok, blocked_chain()}
    # No answer for the slot; a session whose logic isn't running
    missing = ask.("blocked-owl", BlockedRequest.to_json(%{blocked_question() | location: 404}))
    assert missing.status == 404
    assert JSON.decode!(missing.resp_body)["message"] == "No logic's answer for session blocked-owl"
    assert ask.("quick-fox", BlockedRequest.to_json(blocked_question())).status == 404
  end

  test "the blocked-item route answers where the item lies, or 404", %{logic: logic} do
    running(logic, "blocked-owl")
    options = options(logic, true)
    ask = fn id, request -> call(options, :post, "/internal/sessions/#{id}/logic/blocked-item", request) end
    answer = ask.("blocked-owl", BlockedItemRequest.to_json(item_question()))
    assert answer.status == 200
    assert BlockedItemFound.from_json(answer.resp_body) == {:ok, blocked_item_found()}
    # No answer for the slot; a session whose logic isn't running
    assert ask.("blocked-owl", BlockedItemRequest.to_json(%{item_question() | item: 404})).status == 404
    assert ask.("quick-fox", BlockedItemRequest.to_json(item_question())).status == 404
  end

  test "the available route answers, or nothing while it doesn't run", %{logic: logic} do
    options = options(logic, true)
    request = ~s({"slots":[{"slot":1,"items":[],"checked":[]}]})
    assert call(options, :post, "/internal/sessions/glued-fox/logic/available", request).status == 204
    running(logic, "glued-fox")
    answer = call(options, :post, "/internal/sessions/glued-fox/logic/available", request)
    assert answer.status == 200
    json = JSON.decode!(answer.resp_body)
    assert json["locations"] == %{"1" => [7], "2" => [8]}
    assert json["available"] == %{"1" => 1, "2" => 1}
    # A question that isn't one
    assert call(options, :post, "/internal/sessions/glued-fox/logic/available", ~s({"maps":[]})).status == 400
  end

  test "the rebuild and log routes", %{logic: logic} do
    options = options(logic, true)
    assert call(options, :get, "/internal/sessions/quick-fox/logic/log").status == 404
    assert call(options, :post, "/internal/sessions/quick-fox/logic/rebuild").status == 204
    await(fn -> status(logic, "quick-fox") == :running end)
    log = call(options, :get, "/internal/sessions/quick-fox/logic/log?since=0")
    assert log.status == 200
    %{"lines" => lines, "last" => last} = JSON.decode!(log.resp_body)
    assert Enum.any?(lines, &String.contains?(&1["text"], "Running"))
    later = JSON.decode!(call(options, :get, "/internal/sessions/quick-fox/logic/log?since=#{last}").resp_body)
    assert later["lines"] == []
    # A session without its seed's inputs
    assert call(options, :post, "/internal/sessions/lone-wolf/logic/rebuild").status == 404
    assert call(options, :get, "/internal/sessions/quick-fox/logic/rebuild").status == 405
  end

  test "a deleted session's logic ends and its log is forgotten", %{logic: logic} do
    running(logic, "quick-fox")
    assert call(options(logic, true), :delete, "/internal/sessions/quick-fox?purge=true").status == 204
    assert_received {:removed, "quick-fox", true}
    assert status(logic, "quick-fox") == :stopped
    assert Logic.log(logic, "quick-fox", 0) == nil
    # None there: 404
    assert call(options(logic, false), :delete, "/internal/sessions/calm-heron").status == 404
    assert_received {:removed, "calm-heron", false}
  end
end
