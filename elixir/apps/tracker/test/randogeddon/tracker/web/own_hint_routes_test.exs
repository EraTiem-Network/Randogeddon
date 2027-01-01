defmodule Randogeddon.Tracker.Web.OwnHintRoutesTest do
  # A player's own hints through the real endpoint, against a real PostgreSQL (without TEST_DATABASE_URL left out) and a
  # fake gateway: what each may pick, how many at a time, what frees one, that no location is told, how a manager
  # changes the count; and a slot that opens the moment its key is found
  use ExUnit.Case, async: false

  import Randogeddon.Tracker.Test.EndpointHarness, only: [json: 1, request: 3, told: 1]

  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.SlotPasswords
  alias Randogeddon.Core.TestDatabase
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.SessionOptions
  alias Randogeddon.Tracker.Sessions.SlotPasswordsWatch
  alias Randogeddon.Tracker.State.Output
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.Test.FakeGateway
  alias Randogeddon.Tracker.Test.PlayedSession
  alias Randogeddon.Tracker.Test.SessionCast
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database
  @moduletag :capture_log

  @no_part {403, "NOT_POSSIBLE"}

  setup_all do: SessionHarness.start_database("tracker_own_hints")

  setup do
    s = SessionCast.start()
    :ok = FakeGateway.add(s.gateway, s.id, "running")
    :ok = FakeGateway.spoiler(s.gateway, s.id, PlayedSession.log())
    :ok = LiveSessions.refresh()
    :ok = PlayedSession.play(s.id)
    s
  end

  defp picks(s, count) do
    options = SessionOptions.to_json(SessionOptions.with_hint_picks(%SessionOptions{}, count))
    true = SessionSetup.change_options(s.seed, fn _old -> options end)
    :ok = LiveSessions.refresh()
  end

  defp pick(s, as, slot, item \\ nil),
    do: told(request(:post, "#{s.path}/hints", as: s[as], json: %{"slot" => slot, "item" => item}))

  defp view(s, as), do: json(request(:get, "#{s.path}/hints", as: s[as]))
  defp items(s, as, slot), do: request(:get, "#{s.path}/hints/items?slot=#{slot}", as: s[as])

  defp console(s) do
    path = "/internal/sessions/#{s.id}/server/command"
    for {"POST", ^path, body} <- FakeGateway.calls(s.gateway), do: JSON.decode!(body)["line"]
  end

  defp update(s, slot, packet), do: PlayedSession.change(s.id, &SessionState.on_room_update(&1, slot, packet))

  test "a session made without them has none", s do
    assert view(s, :piet)["max"] == 0
    assert pick(s, :piet, "Piet-HK", "Geo") == {409, "NO_OWN_HINTS"}
    count = %{"count" => 3}
    assert told(request(:put, "#{s.path}/manage/hint-picks", as: s.mara, json: count)) == {409, "NO_OWN_HINTS"}
  end

  test "who plays picks for their slots, so many at a time; a found item frees one", s do
    :ok = picks(s, 2)

    assert view(s, :piet) == %{
             "max" => 2,
             "open" => [],
             "slots" => [%{"name" => "Piet-HK", "locked" => false}, %{"name" => "Couch", "locked" => true}]
           }

    assert json(items(s, :piet, "Piet-HK")) == %{"known" => true, "locked" => false, "items" => ["Geo", "Mantis Claw"]}
    # A locked slot has its key alone
    assert json(items(s, :piet, "Couch")) == %{"known" => true, "locked" => true, "items" => []}
    assert pick(s, :piet, "Couch", "Strawberry") == {409, "OWN_HINTS_CHANGED"}
    assert pick(s, :piet, "Piet-HK") == {409, "OWN_HINTS_CHANGED"}
    assert pick(s, :piet, "Piet-HK", "Strawberry") == {400, "NOT_AN_ITEM"}

    assert pick(s, :piet, "Piet-HK", "Geo") == {204, nil}
    assert pick(s, :piet, "Piet-HK", "Geo") == {409, "NO_UNHINTED_COPY"}
    assert pick(s, :piet, "Couch") == {204, nil}
    assert pick(s, :piet, "Piet-HK", "Mantis Claw") == {409, "OWN_HINTS_USED"}
    assert [%{"item" => "Geo", "finder" => "Couch"}, %{"finder" => "Piet-HK"}] = view(s, :piet)["open"]

    assert console(s) == [
             "Hint: Piet-HK's Geo is somewhere in Couch's world.",
             "Hint: the key to Couch is somewhere in Piet-HK's world."
           ]

    # Mara and Paul play Couch too, with hints of their own; its key is hinted already
    assert view(s, :mara)["open"] == []
    assert pick(s, :mara, "Couch") == {409, "NO_UNHINTED_COPY"}

    # Town, where the Geo lies
    :ok = update(s, 2, %{"checked_locations" => [21]})
    assert [%{"finder" => "Piet-HK"}] = view(s, :piet)["open"]
    assert pick(s, :piet, "Piet-HK", "Mantis Claw") == {204, nil}
  end

  test "before the tracker knows the game server, the items aren't known rather than all found", s do
    :ok = picks(s, 2)
    :ok = PlayedSession.change(s.id, &%{&1 | item_names: %{}})
    assert json(items(s, :piet, "Piet-HK")) == %{"known" => false, "locked" => false, "items" => []}
  end

  test "everyone sees the slot, nobody the location; no cheat is shown or logged", s do
    :ok = picks(s, 1)
    assert pick(s, :piet, "Piet-HK", "Geo") == {204, nil}
    assert PlayedSession.feed(s.id) == []
    assert PlayedSession.logged(s.id) == []

    assert [hint] = PlayedSession.state(s.id, &Output.summary(&1, [])).hints
    assert {hint.slot_only, hint.location, hint.location_name} == {true, 0, ""}
    refute json(request(:get, "#{s.path}/hints", as: s.piet))["open"] |> JSON.encode!() =~ "Town"
  end

  test "a hint for a slot at its goal counts no longer, nor does its slot", s do
    :ok = picks(s, 1)
    assert pick(s, :piet, "Piet-HK", "Geo") == {204, nil}
    :ok = PlayedSession.change(s.id, &SessionState.on_set_reply(&1, "_read_client_status_0_1", 30))
    assert %{"open" => [], "slots" => [%{"name" => "Couch"}]} = view(s, :piet)
  end

  test "it is picked while the game server sleeps too", s do
    :ok = picks(s, 1)
    :ok = FakeGateway.add(s.gateway, s.id, "stopped")
    assert pick(s, :piet, "Piet-HK", "Geo") == {204, nil}
    assert [_one] = view(s, :piet)["open"]
  end

  test "only who plays, only their slots, not once it is finished", s do
    :ok = picks(s, 1)
    geo = %{"slot" => "Piet-HK", "item" => "Geo"}
    out = {401, "NOT_LOGGED_IN"}

    assert SessionCast.each(s, :post, "#{s.path}/hints", json: geo) ==
             [@no_part, @no_part, @no_part, {204, nil}, @no_part, @no_part, {403, "NOT_PART"}, out]

    assert view(s, :stu)["slots"] == []
    assert told(items(s, :paul, "Piet-HK")) == @no_part
    assert request(:get, "#{s.path}/hints/items", as: s.piet).status == 400
    assert request(:post, "#{s.path}/hints", as: s.piet, json: %{"item" => "Geo"}).status == 400
    :ok = SessionCast.finish(s)
    assert pick(s, :piet, "Piet-HK", "Mantis Claw") == {409, "SESSION_FINISHED"}
  end

  test "without the spoiler log's placements nothing can be picked", s do
    :ok = picks(s, 1)
    :ok = FakeGateway.spoiler(s.gateway, s.id, "Archipelago Version 0.6.8  -  Seed: 1234\n")
    assert json(items(s, :piet, "Piet-HK")) == %{"known" => false, "locked" => false, "items" => []}
    assert pick(s, :piet, "Piet-HK", "Geo") == {409, "OWN_HINTS_UNKNOWN"}
  end

  test "its managers change how many", s do
    :ok = picks(s, 1)
    path = "#{s.path}/manage/hint-picks"
    only = {403, "ONLY_ROLES"}

    assert SessionCast.each(s, :put, path, json: %{"count" => 3}) ==
             [{204, nil}, {204, nil}, only, only, only, only, {403, "NOT_PART"}, {401, "NOT_LOGGED_IN"}]

    assert view(s, :piet)["max"] == 3
    summary = json(request(:get, "#{s.path}/state", as: s.piet))
    assert %{"pointHints" => false, "picks" => 3} = summary["hintSettings"]
    assert told(request(:put, path, as: s.mara, json: %{"count" => 0})) == {400, "NOT_POSSIBLE"}
    assert request(:put, path, as: s.mara, json: %{"count" => 99}).status == 204
    assert view(s, :piet)["max"] == 20
  end

  test "a slot opens at once when its key is found, without waiting for a round", s do
    slots =
      for {name, n} <- [{"Piet-HK", 1}, {"Couch", 2}], do: %{"slot" => n, "name" => name, "game" => "G", "type" => 1}

    lock = %{"slot" => 3, "name" => "Locks", "game" => "World Locks", "type" => 1}
    :ok = TestDatabase.keep_room(s.id, JSON.encode!(%{"seed_name" => s.seed, "slots" => slots ++ [lock]}))
    _watch = start_supervised!({SlotPasswordsWatch, config: s.config, game_server: s.client, every_ms: 0})
    :ok = SlotPasswordsWatch.look()
    assert SlotPasswords.locked(s.seed) == MapSet.new(["Couch", "Locks"])

    key = %{"item" => 7_400_000, "location" => 12, "player" => 1, "flags" => 1}
    received = %{"index" => 0, "items" => [key]}
    :ok = PlayedSession.change(s.id, &SessionState.on_received_items(&1, 3, received))
    :ok = SlotPasswordsWatch.changed(s.id)
    # Its answer comes after it
    _state = :sys.get_state(SlotPasswordsWatch)
    assert SlotPasswords.locked(s.seed) == MapSet.new(["Locks"])
    assert Enum.any?(FakeGateway.calls(s.gateway), fn {_method, path, _body} -> path =~ "/slots/locks" end)
  end
end
