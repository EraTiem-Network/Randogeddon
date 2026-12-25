defmodule Randogeddon.Tracker.Web.AvailableByRouteTest do
  # Which logic counts a slot's available checks, through the real endpoint, against a real PostgreSQL (without
  # TEST_DATABASE_URL left out) and a fake gateway (AvailableByRoutesTest.kt): who may choose, what is chosen, what is
  # refused
  use ExUnit.Case, async: false

  import Randogeddon.Tracker.Test.EndpointHarness, only: [json: 1, request: 3, told: 1]

  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.Test.PlayedSession
  alias Randogeddon.Tracker.Test.SessionCast
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database
  @moduletag :tmp_dir

  @done {204, nil}
  @ours %{"by" => "OURS"}
  @pack %{"by" => "PACK"}

  setup_all do: SessionHarness.start_database("tracker_available_by")

  setup %{tmp_dir: root} do
    s = SessionCast.start(root)
    :ok = PlayedSession.play(s.id)
    :ok = PlayedSession.counted_twice(s.id)
    s
  end

  defp path(s, slot), do: "#{s.path}/player/#{slot}/available-by"
  defp choose(s, who, slot, body), do: told(request(:put, path(s, slot), as: Map.fetch!(s, who), json: body))
  defp chosen(s), do: PlayedSession.state(s.id, &SessionState.player(&1, 1).available_by)

  # Piet-HK's panel: its choice, and the checks it lists as available
  defp panel(s) do
    detail = json(request(:get, "#{s.path}/player/1", as: s.piet))
    listed = json(request(:get, "#{s.path}/player/1/checks?list=available", as: s.piet))
    {detail["availableBy"], Enum.sort(listed["checks"])}
  end

  test "who plays the slot, a Session-Manager and an Administrator may choose, for everyone who sees it", s do
    assert panel(s) == {"PACK", ["Lake"]}
    assert choose(s, :piet, 1, @ours) == @done
    assert panel(s) == {"OURS", ["Chest", "Lake"]}
    assert choose(s, :mara, 1, @pack) == @done
    assert panel(s) == {"PACK", ["Lake"]}
    assert choose(s, :ada, 1, @ours) == @done
    assert chosen(s) == :ours
    # The same again changes nothing: no new version for the dashboards
    before = PlayedSession.state(s.id, & &1.version)
    assert choose(s, :piet, 1, @ours) == @done
    assert PlayedSession.state(s.id, & &1.version) == before
  end

  test "each player of a slot open to all may choose", s do
    true = SessionSetup.set_slot_players(s.seed, "Piet-HK", [], true)
    :ok = LiveSessions.refresh()
    assert choose(s, :paul, 1, @ours) == @done
    assert choose(s, :piet, 1, @pack) == @done
    assert chosen(s) == :pack
  end

  test "another player, support and watchers may not choose, nor anyone without a part in the session", s do
    no = {403, "NOT_POSSIBLE"}
    for who <- [:paul, :stu, :wim], do: assert(choose(s, who, 1, @ours) == no, "#{who}")
    # Not told that the body is wrong either
    assert choose(s, :stu, 1, %{"by" => "THEIRS"}) == no
    assert choose(s, :olga, 1, @ours) == {403, "NOT_PART"}
    assert told(request(:put, path(s, 1), json: @ours)) == {401, "NOT_LOGGED_IN"}
    # Nothing to choose by the share link
    assert request(:put, "#{SessionCast.share(s)}/player/1/available-by", json: @ours).status in [404, 405]
    assert chosen(s) == nil
  end

  test "a slot without both counts, no such slot and a wrong body are refused", s do
    assert choose(s, :paul, 2, @ours) == {409, "NOT_POSSIBLE"}
    refused = request(:put, path(s, 9), as: s.piet, json: @ours)
    assert told(refused) == {404, "NO_SLOT"}
    # The lock slot is nobody's
    assert choose(s, :ada, 3, @ours) == {404, "NO_SLOT"}
    assert choose(s, :piet, "x", @ours) == {400, "NOT_POSSIBLE"}
    for body <- [%{"by" => "THEIRS"}, %{}, []], do: assert(choose(s, :piet, 1, body) == {400, "NOT_POSSIBLE"})
    assert chosen(s) == nil
  end

  test "a finished session's stays", s do
    :ok = SessionCast.finish(s)
    for who <- [:piet, :mara, :ada], do: assert(choose(s, who, 1, @ours) == {409, "SESSION_FINISHED"}, "#{who}")
    assert panel(s) == {"PACK", ["Lake"]}
  end
end
