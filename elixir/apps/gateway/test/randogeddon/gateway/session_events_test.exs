defmodule Randogeddon.Gateway.SessionEventsTest do
  # What the gateway hears on each game server and keeps (SessionEventsTest.kt): what is kept of a packet, the stops'
  # order at a shutdown and at the start, and the listener's connection on the path of Randogeddon's own
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.GameServer
  alias Randogeddon.Gateway.ProtocolJson
  alias Randogeddon.Gateway.SessionEvents
  alias Randogeddon.Gateway.Test.StandInMultiServer

  defmodule PathNoting do
    @moduledoc false
    # The stand-in MultiServer, telling the test the path each connection asked for
    @behaviour Plug

    @impl Plug
    def init(opts), do: opts

    @impl Plug
    def call(conn, opts) do
      send(opts[:test], {:path, conn.request_path})
      StandInMultiServer.call(conn, opts)
    end
  end

  defp packet(text) do
    {:ok, packet} = ProtocolJson.decode(text)
    packet
  end

  defp same(a, b), do: ProtocolJson.normalize(a) == ProtocolJson.normalize(b)

  defp events(append) do
    name = :"session_events_test_#{System.unique_integer([:positive])}"
    _ = start_supervised!({SessionEvents, append: append, name: name})
    name
  end

  # Each row written, told to the test (after `delay` ms: a database that takes its time)
  defp rows_to(test, delay \\ 0) do
    fn id, _at_ms, kind, _packet ->
      Process.sleep(delay)
      send(test, {:row, "#{id} #{kind}"})
    end
  end

  defp rows(rows \\ []) do
    receive do
      {:row, row} -> rows([row | rows])
    after
      0 -> Enum.reverse(rows)
    end
  end

  test "a chat line is kept cut" do
    long = String.duplicate("A", ConnectionLimits.client_frame_limit())
    kept = SessionEvents.kept_text()

    chat =
      packet(
        ~s({"cmd":"PrintJSON","data":[{"text":"Alice: #{long}"}],"type":"Chat","team":0,"slot":1,) <>
          ~s("message":"#{long}"})
      )

    assert SessionEvents.kept?(chat)
    stored = SessionEvents.kept_form(chat)
    assert String.length(ProtocolJson.string(stored, "message")) == kept
    [part] = ProtocolJson.get(stored, "data")
    assert ProtocolJson.string(part, "text") == "Alice: " <> String.duplicate("A", kept - 7)
    assert ProtocolJson.content(ProtocolJson.get(stored, "slot")) == "1"
    assert ProtocolJson.string(stored, "type") == "Chat"
    assert byte_size(ProtocolJson.encode(stored)) < 3 * kept
    # A real one as it is
    short = packet(~s({"cmd":"PrintJSON","data":[{"text":"Alice: gg"}],"type":"Chat","team":0,"slot":1,"message":"gg"}))
    assert ProtocolJson.encode(SessionEvents.kept_form(short)) == ProtocolJson.encode(short)
  end

  test "a link's Bounced keeps what the tracker reads, cut" do
    death =
      packet(
        ~s({"cmd":"Bounced","tags":["DeathLink"],) <>
          ~s("data":{"time":1763577600.25,"source":"Alice","cause":"Alice fell"}})
      )

    assert same(SessionEvents.kept_form(death), death)
    junk = String.duplicate("x", ConnectionLimits.client_frame_limit())

    flood =
      packet(
        ~s({"cmd":"Bounced","games":["#{junk}"],"tags":["DeathLink","#{junk}"],"slots":[1],) <>
          ~s("data":{"time":1,"source":"Alice","cause":"#{junk}","extra":"#{junk}","trap_name":7}})
      )

    assert SessionEvents.kept?(flood)
    cause = String.slice(junk, 0, SessionEvents.kept_text())

    expected =
      packet(
        ~s({"cmd":"Bounced","tags":["DeathLink"],) <>
          ~s("data":{"time":1,"source":"Alice","cause":"#{cause}","trap_name":7}})
      )

    assert same(SessionEvents.kept_form(flood), expected)
  end

  test "what MultiServer makes itself is kept as it is" do
    item_send =
      packet(
        ~s({"cmd":"PrintJSON","type":"ItemSend","receiving":2,"item":{"item":1,"location":2,"player":1,"flags":1},) <>
          ~s("data":[{"text":"#{String.duplicate("y", 5000)}"}]})
      )

    assert SessionEvents.kept?(item_send)
    assert ProtocolJson.encode(SessionEvents.kept_form(item_send)) == ProtocolJson.encode(item_send)
    refute SessionEvents.kept?(packet(~s({"cmd":"PrintJSON","type":"Tutorial","data":[]})))
    refute SessionEvents.kept?(packet(~s({"cmd":"Bounced","tags":["EnergyLink"],"data":{}})))
  end

  @tag :tmp_dir
  test "a game server's stop is written before the shutdown goes on, and the start's stops directly", %{tmp_dir: dir} do
    # A database that takes its time
    events = events(rows_to(self(), 200))
    # No room.json: the listener has no slot to connect as and only tries again, nothing is reached
    :ok = SessionEvents.started(events, "brave-otter", 1, Path.join(dir, "room.json"))
    :ok = SessionEvents.ended(events, "brave-otter")
    :ok = SessionEvents.flush(events)
    assert rows() == ["brave-otter stop"]
    # Nothing left to wait for; a stop at the gateway's start is written when it returns
    :ok = SessionEvents.flush(events)
    :ok = SessionEvents.stopped(events, "quiet-fox")
    assert rows() == ["quiet-fox stop"]
  end

  test "the start's stops skip a folder whose session is gone, and are all tried when the database doesn't answer" do
    events = events(rows_to(self()))
    known = fn -> ["brave-otter", "quiet-fox"] end
    :ok = SessionEvents.stopped_all(events, ["brave-otter", "gone-heron", "quiet-fox"], known)
    assert rows() == ["brave-otter stop", "quiet-fox stop"]
    :ok = SessionEvents.stopped_all(events, ["brave-otter", "gone-heron"], fn -> raise "connection refused" end)
    assert rows() == ["brave-otter stop", "gone-heron stop"]
  end

  @tag :tmp_dir
  test "the listener connects on the path of Randogeddon's own connections, which MultiServer doesn't announce",
       %{tmp_dir: dir} do
    multi_server =
      start_supervised!(
        {Bandit, plug: {PathNoting, test: self()}, port: 0, ip: {127, 0, 0, 1}, startup_log: false},
        id: :multi_server
      )

    room = Path.join(dir, "room.json")
    slots = ~s([{"slot": 1, "name": "Alice", "game": "Meadow Quest", "type": 1}])
    File.write!(room, ~s({"seed_name": "111", "slots": #{slots}}))
    events = events(rows_to(self()))
    :ok = SessionEvents.started(events, "brave-otter", StandInMultiServer.port(multi_server), room, fn -> "room" end)
    assert_receive {:path, "/randogeddon-own"}, 10_000
    assert_receive {:multi_server, :seen, connect}, 10_000
    assert connect =~ ~s("name":"Alice") and connect =~ ~s("uuid":"randogeddon-events")
    assert connect =~ ~s("password":"room") and connect =~ ~s("tags":["Tracker","DeathLink","TrapLink"])
    :ok = SessionEvents.await_listening(events, "brave-otter")
    :ok = SessionEvents.ended(events, "brave-otter")
    :ok = SessionEvents.flush(events)
    assert rows() == ["brave-otter start", "brave-otter stop"]
  end

  test "the PopTrackers' and the room capture's connections carry that path too, a player's relayed one none" do
    assert GameServer.own_url(38_281) == "ws://localhost:38281/randogeddon-own"
    assert URI.parse(GameServer.own_url(38_281)).path == "/randogeddon-own"
    assert URI.parse(GameServer.player_url(38_281)).path in [nil, ""]
  end
end
