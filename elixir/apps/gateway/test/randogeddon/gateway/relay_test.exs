defmodule Randogeddon.Gateway.RelayTest do
  # The game clients' way in, over real sockets: the relay's Bandit in front of a stand-in MultiServer, real clients
  # (Mint) against it (RelayTest.kt)
  use ExUnit.Case, async: true

  alias Randogeddon.Core.AddressRange
  alias Randogeddon.Gateway.ConnectCheck
  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.ConnectionLimits.Limits
  alias Randogeddon.Gateway.Relay
  alias Randogeddon.Gateway.Relay.Session
  alias Randogeddon.Gateway.Relay.SlotClients
  alias Randogeddon.Gateway.Test.Client
  alias Randogeddon.Gateway.Test.StandInMultiServer

  @moduletag :capture_log

  @passwords %{"Alice-HK" => "s3cr3t!", "Bob-Yacht" => "pw"}
  @room_info ~s([{"cmd":"RoomInfo","password":true}])
  @connected ~s([{"cmd":"Connected"}])

  defp connect(name, password),
    do: ~s([{"cmd":"Connect","name":"#{name}","password":"#{password}","game":"","tags":["TextOnly"]}])

  # The relay on a port of its own, relaying to a stand-in MultiServer that takes everyone in (as it does a group).
  # `wake` runs before MultiServer's address is known (a sleeping game server starts); `clients`, `joined` and
  # `room_password` as the gateway gives them
  defp gateway(opts \\ []) do
    multi_server =
      start_supervised!(StandInMultiServer.child_spec([test: self()] ++ Keyword.get(opts, :multi_server, [])))

    upstream = "ws://127.0.0.1:#{StandInMultiServer.port(multi_server)}"
    connections = start_supervised!({ConnectionLimits, limits: Keyword.get(opts, :limits, %Limits{})})
    wake = Keyword.get(opts, :wake, fn -> :ok end)
    room_password = Keyword.get(opts, :room_password)

    session = %Session{
      id: "brave-otter",
      upstream: fn ->
        wake.()
        {:ok, upstream}
      end,
      passwords: fn -> @passwords end,
      room_password: fn -> room_password end,
      joined: Keyword.get(opts, :joined, fn _slot -> nil end),
      clients: Keyword.get(opts, :clients)
    }

    relay_options = [
      route: fn _request -> {:ok, session} end,
      connections: connections,
      trusted_proxies: Keyword.get(opts, :trusted, [])
    ]

    bandit = Relay.bandit_options(0, relay_options, ip: {127, 0, 0, 1})
    relay = start_supervised!(Supervisor.child_spec({Bandit, bandit}, id: :relay))
    "ws://127.0.0.1:#{StandInMultiServer.port(relay)}/"
  end

  # The stand-in MultiServer has seen exactly `n` frames: waits for them (they come through two sockets, a moment
  # after the client sent them), then a little longer for one too many
  defp seen(n) do
    frames =
      for _ <- 1..n//1 do
        assert_receive {:multi_server, :seen, text}, 5_000
        text
      end

    refute_receive {:multi_server, :seen, _text}, 150
    frames
  end

  defp code(client) do
    case Client.closed(client) do
      {code, _reason} -> code
      other -> other
    end
  end

  test "an item link's group gets no further than the gateway" do
    url = gateway()
    client = Client.open(url)
    assert Client.next(client) == @room_info
    # MultiServer would take this in: a group's name, no password, no game
    :ok = Client.send_text(client, connect("Everyone", ""))
    assert Client.next(client) == ConnectCheck.refusal_unknown()
    # A slot with its password still gets in
    :ok = Client.send_text(client, connect("Alice-HK", "s3cr3t!"))
    assert Client.next(client) == @connected
    assert seen(1) == [connect("Alice-HK", "s3cr3t!")]
  end

  test "MultiServer gets the room's password in each Connect that passed, never a slot's" do
    room = "r00m-9f2c4e1a"
    url = gateway(room_password: room)
    client = Client.open(url)
    Client.next(client)
    # Refused here, with the wrong slot password: MultiServer sees nothing of it
    :ok = Client.send_text(client, connect("Alice-HK", "typo"))
    assert Client.next(client) == ConnectCheck.refusal()
    :ok = Client.send_text(client, connect("Alice-HK", "s3cr3t!"))
    assert Client.next(client) == @connected
    # Another slot's Connect later, in a frame with more: that one too, the rest as it came
    batch = fn password -> ~s([{"cmd":"Sync"},) <> String.trim_leading(connect("Bob-Yacht", password), "[") end
    :ok = Client.send_text(client, batch.("pw"))
    assert Client.next(client) == @connected
    seen = seen(2)
    assert seen == [connect("Alice-HK", room), batch.(room)]
    refute Enum.any?(seen, &(&1 =~ "s3cr3t!" or &1 =~ ~s("pw")))
  end

  test "a frame larger than a client may send closes the connection" do
    url = gateway()
    client = Client.open(url)
    _ = Client.send_text(client, "[" <> String.duplicate(" ", 2 * ConnectionLimits.client_frame_limit()) <> "]")
    # Closed (1009); a client still sending may see only the connection's end
    assert code(client) in [1009, :closed]
    seen(0)
  end

  test "an uncompressed message of up to 1 MiB passes, one just over it is closed" do
    url = gateway()
    client = Client.open(url)
    assert Client.next(client) == @room_info
    :ok = Client.send_text(client, connect("Alice-HK", "s3cr3t!"))
    assert Client.next(client) == @connected
    # Bandit counts a frame's header (14 bytes from a client, with its mask) into its 1 MiB
    say = fn size -> ~s([{"cmd":"Say","text":") <> String.duplicate(" ", size - 25) <> ~s("}]) end
    just_under = say.(ConnectionLimits.client_frame_limit() - 14)
    assert byte_size(just_under) == ConnectionLimits.client_frame_limit() - 14
    :ok = Client.send_text(client, just_under)
    assert seen(2) == [connect("Alice-HK", "s3cr3t!"), just_under]
    _ = Client.send_text(client, say.(ConnectionLimits.client_frame_limit() + 1))
    assert code(client) in [1009, :closed]
    seen(0)
  end

  test "a compressed message that would unpack past 1 MiB is closed" do
    url = gateway()
    client = Client.open(url, extensions: [Mint.WebSocket.PerMessageDeflate])
    # 16 MiB of spaces: about 16 KB on the wire. Bandit unpacks at most 25 times that (about 400 KB, and one of
    # zlib's chunks) before it gives up with 1009; a message within that budget is closed by the connection's own
    # check once it unpacked to more than 1 MiB
    :ok = Client.send_text(client, "[" <> String.duplicate(" ", 16 * ConnectionLimits.client_frame_limit()) <> "]")
    assert code(client) == 1009
    seen(0)
  end

  test "the relay compresses toward MultiServer, which warns its players otherwise" do
    # Long enough that a frame spans many of zlib's windows, in both directions, and one after the other: each is
    # unpacked with what came before it
    long = String.duplicate(~s({"cmd":"PrintJSON","text":"Größe"},), 20_000)
    room_info = "[" <> long <> ~s({"cmd":"RoomInfo"}])
    url = gateway(multi_server: [compress: true, room_info: room_info])
    client = Client.open(url)
    # As every RoomInfo, it says a password is needed
    assert Client.next(client) == "[" <> long <> ~s({"cmd":"RoomInfo","password":true}])
    :ok = Client.send_text(client, connect("Alice-HK", "s3cr3t!"))
    assert Client.next(client) == @connected
    assert_receive {:multi_server, :offered, ["permessage-deflate" <> _]}

    says = for n <- 1..20, do: ~s([{"cmd":"Say","text":"#{n} #{String.duplicate("héllo #{n} ", 1_000)}"}])
    for say <- says, do: :ok = Client.send_text(client, say)
    assert seen(21) == [connect("Alice-HK", "s3cr3t!") | says]
    :ok = Client.send_text(client, connect("Alice-HK", "s3cr3t!"))
    assert Client.next(client) == @connected
  end

  test "a connection without a Connect doesn't stay" do
    url = gateway(limits: %Limits{connect_within: 1_000})
    assert code(Client.open(url)) == 1013
    # In a slot, it stays
    client = Client.open(url)
    Client.next(client)
    :ok = Client.send_text(client, connect("Alice-HK", "s3cr3t!"))
    assert Client.next(client) == @connected
    # Well past the time a connection without a Connect gets
    Process.sleep(1_500)
    :ok = Client.send_text(client, ~s([{"cmd":"Sync"}]))
    assert List.last(seen(2)) == ~s([{"cmd":"Sync"}])
    assert Client.closed(client, 100) == :timeout
  end

  test "only a few frames come before the Connect, any number after it" do
    url = gateway(limits: %Limits{frames_before_connect: 3})
    client = Client.open(url)
    # Once MultiServer is there (frames that wait for a waking game server aren't passed on when the client is closed)
    Client.next(client)
    for _ <- 1..4, do: :ok = Client.send_text(client, ~s([{"cmd":"GetDataPackage"}]))
    assert code(client) == 1008
    seen(3)
    client = Client.open(url)
    Client.next(client)
    :ok = Client.send_text(client, connect("Alice-HK", "s3cr3t!"))
    assert Client.next(client) == @connected
    for _ <- 1..10, do: :ok = Client.send_text(client, ~s([{"cmd":"Sync"}]))
    seen(11)
    assert Client.closed(client, 100) == :timeout
  end

  test "before the Connect only what a client needs then reaches MultiServer" do
    url = gateway()
    client = Client.open(url)
    Client.next(client)
    # MultiServer ignores these from a client outside a slot: they don't get there at all
    :ok = Client.send_text(client, ~s([{"cmd":"Say","text":"hello"}]))

    asks = ~s([{"cmd":"GetDataPackage","games":["Hollow Knight"]},{"cmd":"LocationChecks","locations":[1]}])
    :ok = Client.send_text(client, asks)

    :ok = Client.send_text(client, connect("Alice-HK", "s3cr3t!"))
    assert Client.next(client) == @connected
    # In the slot, everything
    :ok = Client.send_text(client, ~s([{"cmd":"Say","text":"hello"}]))

    assert seen(3) == [
             ~s([{"cmd":"GetDataPackage","games":["Hollow Knight"]}]),
             connect("Alice-HK", "s3cr3t!"),
             ~s([{"cmd":"Say","text":"hello"}])
           ]
  end

  test "a packet without a command, or a frame full of data package requests, closes before MultiServer sees it" do
    url = gateway()
    client = Client.open(url)
    Client.next(client)
    # MultiServer would log it whole
    :ok = Client.send_text(client, ~s([{"a":"#{String.duplicate("A", 1000)}"}]))
    assert code(client) == 1003
    client = Client.open(url)
    Client.next(client)
    # Each one the whole data package, encoded by MultiServer
    :ok = Client.send_text(client, "[" <> Enum.map_join(1..1000, ",", fn _ -> ~s({"cmd":"GetDataPackage"}) end) <> "]")
    assert code(client) == 1003
    seen(0)
  end

  test "a binary frame closes the connection" do
    url = gateway()
    client = Client.open(url)
    Client.next(client)
    assert :ok = GenServer.call(client, {:send, {:binary, "[]"}})
    assert code(client) == 1003
    seen(0)
  end

  test "a real client's opening passes as it is" do
    url = gateway()
    # Archipelago's CommonClient: the data package of the games it lacks, then its Connect with the version
    data_package = ~s([{"cmd":"GetDataPackage","games":["Archipelago","Hollow Knight"]}])

    connect =
      ~s([{"cmd":"Connect","password":"s3cr3t!","name":"Alice-HK","version":{"major":0,"minor":6,"build":8,) <>
        ~s("class":"Version"},"tags":["AP"],"items_handling":7,"uuid":"6c1f","game":"Hollow Knight","slot_data":true}])

    client = Client.open(url)
    assert Client.next(client) == @room_info
    :ok = Client.send_text(client, data_package)
    # A client that typed a wrong password first
    :ok = Client.send_text(client, String.replace(connect, "s3cr3t!", "typo"))
    assert Client.next(client) == ConnectCheck.refusal()
    :ok = Client.send_text(client, connect)
    assert Client.next(client) == @connected
    :ok = Client.send_text(client, ~s([{"cmd":"Sync"},{"cmd":"LocationChecks","locations":[1,2]}]))
    assert seen(3) == [data_package, connect, ~s([{"cmd":"Sync"},{"cmd":"LocationChecks","locations":[1,2]}])]
  end

  test "taking someone off a slot closes them, also under a slot they were in before" do
    clients = start_supervised!(SlotClients)
    url = gateway(clients: clients)
    client = Client.open(url)
    Client.next(client)
    :ok = Client.send_text(client, connect("Alice-HK", "s3cr3t!"))
    assert Client.next(client) == @connected
    # A Connect for another slot: MultiServer may refuse it and keep the client in the first
    :ok = Client.send_text(client, connect("Bob-Yacht", "pw"))
    assert Client.next(client) == @connected
    assert SlotClients.close(clients, "Alice-HK", "Your access to this slot changed") == 1
    assert Client.closed(client) == {1008, "Your access to this slot changed"}
  end

  test "taking someone off a slot while they connect closes them too" do
    clients = start_supervised!(SlotClients)

    # Between the check and the filing: the gateway asks the database what the slot is
    joined = fn slot ->
      SlotClients.close(clients, slot, "Your access to this slot changed")
      nil
    end

    url = gateway(clients: clients, joined: joined)
    client = Client.open(url)
    Client.next(client)
    :ok = Client.send_text(client, connect("Alice-HK", "s3cr3t!"))
    assert code(client) == 1008
    seen(0)
  end

  test "a player's join is heard of, and its end once it leaves" do
    test = self()

    joined = fn slot ->
      send(test, {:joined, slot})
      fn -> send(test, {:left, slot}) end
    end

    url = gateway(joined: joined)
    client = Client.open(url)
    Client.next(client)
    :ok = Client.send_text(client, connect("Alice-HK", "s3cr3t!"))
    assert Client.next(client) == @connected
    assert_received {:joined, "Alice-HK"}
    # Connecting again: the slot before is left
    :ok = Client.send_text(client, connect("Bob-Yacht", "pw"))
    assert Client.next(client) == @connected
    assert_receive {:left, "Alice-HK"}
    Client.close(client)
    assert_receive {:left, "Bob-Yacht"}, 5_000
  end

  test "a connection that waits for its game server to wake counts as waiting" do
    test = self()

    wake = fn ->
      send(test, {:waking, self()})

      receive do
        :awake -> :ok
      end
    end

    url = gateway(limits: %Limits{waiting: 1}, wake: wake)
    client = Client.open(url)
    # Its place is taken while the game server starts
    assert_receive {:waking, waking}, 5_000
    assert code(Client.open(url)) == 1013
    send(waking, :awake)
    assert Client.next(client) == @room_info
  end

  test "only so many connections wait for their Connect at once" do
    url = gateway(limits: %Limits{waiting: 1})
    client = Client.open(url)
    Client.next(client)
    # A second one, while this one isn't in a slot
    assert code(Client.open(url)) == 1013
    :ok = Client.send_text(client, connect("Alice-HK", "s3cr3t!"))
    assert Client.next(client) == @connected
    # In its slot, it makes room
    assert Client.next(Client.open(url)) == @room_info
  end

  # A connection as if through Traefik, for a client at `address`
  defp from(url, address), do: Client.open(url, headers: [{"x-forwarded-for", address}])

  # Refused for its address: closed before anything else
  defp refused_for_its_address(client) do
    assert {1013, reason} = Client.closed(client)
    assert reason =~ "your address"
  end

  test "one address holds only so many places before its Connect, an IPv6 network as one" do
    # The test's own connections come from here: the proxy, whose forwarded address is believed
    {:ok, trusted} = AddressRange.trusted_proxies("127.0.0.1, ::1")
    url = gateway(limits: %Limits{per_address: 2}, trusted: trusted)
    first = from(url, "203.0.113.7")
    Client.next(first)
    second = from(url, "203.0.113.7")
    Client.next(second)
    refused_for_its_address(from(url, "203.0.113.7"))
    # Another address is still served
    assert Client.next(from(url, "203.0.113.8")) == @room_info
    # In its slot, one makes room for the next one from there
    :ok = Client.send_text(second, connect("Alice-HK", "s3cr3t!"))
    assert Client.next(second) == @connected
    assert Client.next(from(url, "203.0.113.7")) == @room_info

    six = from(url, "2001:db8:1:2::1")
    Client.next(six)
    Client.next(from(url, "2001:db8:1:2::2"))
    refused_for_its_address(from(url, "2001:db8:1:2:ffff::3"))
    assert Client.next(from(url, "2001:db8:1:3::1")) == @room_info
  end

  test "the forwarded address counts only from a trusted proxy" do
    # Not the test's own address: what it forwards is made up, and every connection is the peer's
    {:ok, trusted} = AddressRange.trusted_proxies("10.0.0.0/8")
    url = gateway(limits: %Limits{per_address: 2}, trusted: trusted)
    Client.next(from(url, "203.0.113.7"))
    Client.next(from(url, "203.0.113.8"))
    refused_for_its_address(from(url, "203.0.113.9"))
  end

  test "a connection without a session is closed with the reason" do
    connections = start_supervised!(ConnectionLimits)
    route = fn %{path: path} -> {:error, "Session #{Enum.join(path, "/")} isn't running"} end
    bandit = Relay.bandit_options(0, [route: route, connections: connections], ip: {127, 0, 0, 1})
    relay = start_supervised!(Supervisor.child_spec({Bandit, bandit}, id: :relay))
    url = "ws://127.0.0.1:#{StandInMultiServer.port(relay)}/friday-chaos"
    assert Client.closed(Client.open(url)) == {1013, "Session friday-chaos isn't running"}
  end

  test "the session a client wants: by its host behind the proxy, else by the path" do
    assert Relay.session_id_of("brave-otter.games.example:443", [], "games.example") == "brave-otter"
    assert Relay.session_id_of("Brave-Otter.Games.Example", [], "games.example") == "brave-otter"
    # Not a session's label: the path decides
    assert Relay.session_id_of("a.b.games.example", ["friday-chaos"], "games.example") == "friday-chaos"
    assert Relay.session_id_of("games.example", ["", "Friday-Chaos", "x"], "games.example") == "friday-chaos"
    assert Relay.session_id_of("localhost:38281", ["friday-chaos"], "") == "friday-chaos"
    assert Relay.session_id_of(nil, ["admin"], "games.example") == nil
    assert Relay.session_id_of("localhost", [], "") == nil
  end

  test "the host a client connected to: forwarded only by a trusted proxy" do
    {:ok, traefik} = AddressRange.trusted_proxies("172.16.0.0/12")
    forwarded = ["brave-otter.games.example"]
    assert Relay.host("gateway:38281", forwarded, "172.18.0.2", traefik) == "brave-otter.games.example"
    assert Relay.host("gateway:38281", forwarded, "192.0.2.50", traefik) == "gateway"
    assert Relay.host("gateway", [], "172.18.0.2", traefik) == "gateway"
  end
end
