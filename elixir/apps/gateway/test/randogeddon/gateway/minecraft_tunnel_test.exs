defmodule Randogeddon.Gateway.MinecraftTunnelTest do
  # Randogeddon Bridge's tunnel to a Minecraft Dig slot's server (MinecraftTunnelTest.kt): the packets as Minecraft has
  # them, the handshake, the answers while the server sleeps, the tunnel's path and key; then whole tunnels through the
  # relay's Bandit, with a stand-in minecraft service and a stand-in Minecraft server (a TCP socket of the test's)
  use ExUnit.Case, async: true

  alias Randogeddon.Core.TunnelKeys
  alias Randogeddon.Gateway.Minecraft
  alias Randogeddon.Gateway.MinecraftTunnel
  alias Randogeddon.Gateway.MinecraftTunnel.Packet
  alias Randogeddon.Gateway.Relay
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.Test.Client
  alias Randogeddon.Gateway.Test.StandInMinecraftService

  # A 1.19.4 client's handshake: protocol 762, the address it typed, its port, the next state
  defp handshake(next) do
    body =
      MinecraftTunnel.write_var_int(762) <>
        MinecraftTunnel.mc_string("localhost") <> <<0x63, 0xDD>> <> MinecraftTunnel.write_var_int(next)

    MinecraftTunnel.packet(0x00, body)
  end

  defp login, do: MinecraftTunnel.packet(0x00, MinecraftTunnel.mc_string("Erin") <> <<0>>)

  defp packet!(bytes) do
    {:ok, packet, ""} = MinecraftTunnel.take_packet(bytes)
    packet
  end

  test "VarInts are written and read as Minecraft has them" do
    for value <- [0, 1, 127, 128, 255, 25_565, 2_097_151, 2_147_483_647, -1] do
      bytes = MinecraftTunnel.write_var_int(value)
      assert MinecraftTunnel.read_var_int(bytes, 0) == {value, byte_size(bytes)}, "#{value}"
    end

    assert MinecraftTunnel.write_var_int(25_565) == <<0xDD, 0xC7, 0x01>>
    assert byte_size(MinecraftTunnel.write_var_int(-1)) == 5
  end

  test "the handshake tells a look at the server list from a join" do
    assert MinecraftTunnel.next_state(packet!(handshake(1))) == 1
    assert MinecraftTunnel.next_state(packet!(handshake(2))) == 2
    assert MinecraftTunnel.next_state(%Packet{raw: "", id: 0x05, body: ""}) == nil
  end

  test "packets come whole however the messages cut them, and what follows is kept" do
    join = handshake(2)
    all = join <> login() <> <<9, 9>>

    # Each cut before the first packet's end waits for more
    for cut <- 0..(byte_size(join) - 1) do
      assert MinecraftTunnel.take_packet(binary_part(all, 0, cut)) == :more, "#{cut}"
    end

    assert {:ok, first, rest} = MinecraftTunnel.take_packet(all)
    assert {first.raw, first.id} == {join, 0x00}
    assert {:ok, second, <<9, 9>>} = MinecraftTunnel.take_packet(rest)
    assert second.raw == login()
  end

  test "a tunnel that ends or sends too much is let go" do
    # Cut off: more is awaited (the tunnel's end ends it)
    assert MinecraftTunnel.take_packet(binary_part(handshake(2), 0, 4)) == :more
    assert {:error, _why} = MinecraftTunnel.take_packet(MinecraftTunnel.write_var_int(Bitwise.bsl(1, 20)))
    assert {:error, _why} = MinecraftTunnel.take_packet(MinecraftTunnel.write_var_int(0))
  end

  test "a handshake that leads out of itself is let go too" do
    # An address of 2 000 000 000 bytes in a handshake of a few
    huge =
      MinecraftTunnel.write_var_int(762) <>
        MinecraftTunnel.write_var_int(2_000_000_000) <> MinecraftTunnel.mc_string("x")

    assert_raise ArgumentError, fn -> MinecraftTunnel.next_state(packet!(MinecraftTunnel.packet(0x00, huge))) end
    # A body of one byte that says more follows
    assert_raise ArgumentError, fn -> MinecraftTunnel.next_state(%Packet{raw: "", id: 0x00, body: <<0x80>>}) end
    # A packet whose ID is cut off
    assert {:error, _why} = MinecraftTunnel.take_packet(MinecraftTunnel.write_var_int(1) <> <<0x80>>)
    # A VarInt longer than five bytes
    assert_raise ArgumentError, fn -> MinecraftTunnel.read_var_int(:binary.copy(<<0x80>>, 6), 0) end
  end

  test "the answers the client gets while it waits" do
    asleep = packet!(MinecraftTunnel.status_response("Randogeddon: asleep"))
    assert asleep.id == 0x00
    {length, at} = MinecraftTunnel.read_var_int(asleep.body, 0)
    json = binary_part(asleep.body, at, length)
    assert String.contains?(json, ~s("protocol":762)) and String.contains?(json, ~s("text":"Randogeddon: asleep")), json

    waiting = packet!(MinecraftTunnel.keep_waiting(3))
    assert waiting.id == 0x04
    assert MinecraftTunnel.read_var_int(waiting.body, 0) == {3, 1}
    assert String.contains?(waiting.body, "randogeddon:starting")

    assert packet!(MinecraftTunnel.login_disconnect("x")).id == 0x00
  end

  test "a tunnel's path is the session's path, minecraft and the slot" do
    assert MinecraftTunnel.minecraft_path(["minecraft", "Erin-Dig"]) == {[], "Erin-Dig"}
    assert MinecraftTunnel.minecraft_path(["friday", "minecraft", "Erin Dig"]) == {["friday"], "Erin Dig"}
    assert MinecraftTunnel.minecraft_path(["minecraft", "minecraft", "x"]) == {["minecraft"], "x"}
    assert MinecraftTunnel.minecraft_path(["friday"]) == nil
    assert MinecraftTunnel.minecraft_path(["minecraft"]) == nil
    assert MinecraftTunnel.minecraft_path(["friday", "minecraft", "x", "more"]) == nil
  end

  test "only the slot's tunnel key lets a tunnel in, while it is hosted directly and not locked" do
    passwords = fn -> %{"Erin-Dig" => "secret", "Erin-HK" => "other"} end
    key = TunnelKeys.minecraft_tunnel_key("secret", "Erin-Dig")
    direct = fn -> ["Erin-Dig"] end
    none = fn -> [] end
    assert MinecraftTunnel.tunnel_allowed?(key, "Erin-Dig", passwords, none, direct)
    # Not the password itself, nor another slot's key
    refute MinecraftTunnel.tunnel_allowed?("secret", "Erin-Dig", passwords, none, direct)
    other = TunnelKeys.minecraft_tunnel_key("other", "Erin-HK")
    refute MinecraftTunnel.tunnel_allowed?(other, "Erin-Dig", passwords, none, direct)
    refute MinecraftTunnel.tunnel_allowed?(nil, "Erin-Dig", passwords, none, direct)
    refute MinecraftTunnel.tunnel_allowed?(key, "Nobody", passwords, none, direct)
    refute MinecraftTunnel.tunnel_allowed?(key, "Erin-Dig", passwords, fn -> ["Erin-Dig"] end, direct)
    # Its server not hosted here
    refute MinecraftTunnel.tunnel_allowed?(key, "Erin-Dig", passwords, none, none)
  end

  defp tunnel_session(locked) do
    fn
      "brave-otter" ->
        %{
          id: "brave-otter",
          passwords: fn -> %{"Erin-Dig" => "erin-pw"} end,
          locked: fn -> locked end,
          direct: fn -> ["Erin-Dig"] end
        }

      _other ->
        nil
    end
  end

  @tag :tmp_dir
  test "a tunnel is let in only to a running session, with Minecraft hosted and the slot's key", %{tmp_dir: data} do
    hosted = [api: "http://127.0.0.1:1", dirs: SessionDirs.new(data), look_every: nil]
    minecraft = start_supervised!({Minecraft, [{:token, "mc-token"} | hosted]}, id: :hosted)
    without_token = start_supervised!({Minecraft, [{:token, ""} | hosted]}, id: :without_token)
    key = TunnelKeys.minecraft_tunnel_key("erin-pw", "Erin-Dig")
    request = %{host: nil, path: ["brave-otter"], slot: "Erin-Dig", key: key, address: "192.0.2.7"}
    options = %{minecraft: minecraft, session: tunnel_session([])}

    assert {:ok, %{minecraft: ^minecraft, id: "brave-otter"}} = MinecraftTunnel.admit(request, options)
    no_server = {:refused, 1013, "No Minecraft server here"}
    assert MinecraftTunnel.admit(%{request | path: ["calm-heron"]}, options) == no_server
    assert MinecraftTunnel.admit(%{request | path: []}, options) == no_server
    assert MinecraftTunnel.admit(request, %{options | minecraft: without_token}) == no_server
    refused = {:refused, 1008, "Wrong key, a locked slot, or not hosted here"}
    assert MinecraftTunnel.admit(%{request | key: "erin-pw"}, options) == refused
    assert MinecraftTunnel.admit(request, %{options | session: tunnel_session(["Erin-Dig"])}) == refused
    # By the host behind Traefik too
    by_host = %{request | host: "brave-otter.example.org", path: []}
    assert {:ok, _tunnel} = MinecraftTunnel.admit(by_host, Map.put(options, :base_domain, "example.org"))
  end

  # The minecraft service: its one server as the agent has it (nil: none yet), started on request
  defp answer(host, server_port) do
    fn
      "GET", ["servers"], _body ->
        case Agent.get(host, & &1.status) do
          nil -> {200, ~s({"servers":[]})}
          status -> {200, JSON.encode!(%{"servers" => [server(status, server_port)]})}
        end

      "PUT", ["servers", "brave-otter-p7"], _body ->
        {200, "{}"}

      "POST", ["servers", "brave-otter-p7", "start"], _body ->
        :ok = Agent.update(host, &%{&1 | status: "starting"})
        {200, "{}"}

      _method, _path, _body ->
        {404, "{}"}
    end
  end

  defp server(status, port) do
    %{"key" => "brave-otter-p7", "status" => status, "port" => port, "relay" => 39_000, "players" => []}
  end

  defp open(url, key \\ TunnelKeys.minecraft_tunnel_key("erin-pw", "Erin-Dig")) do
    Client.open(url, headers: [{"x-randogeddon-tunnel-key", key}])
  end

  defp send_binary(client, data), do: :ok = GenServer.call(client, {:send, {:binary, data}})

  defp recv_exactly(socket, count, acc \\ "") do
    if byte_size(acc) >= count do
      acc
    else
      {:ok, data} = :gen_tcp.recv(socket, 0, 5_000)
      recv_exactly(socket, count, acc <> data)
    end
  end

  describe "a tunnel through the relay" do
    @describetag :tmp_dir
    @describetag :linux
    @describetag :shared_folder

    setup %{tmp_dir: data} do
      dir = Path.join([data, "sessions", "brave-otter"])
      File.mkdir_p!(dir)
      {:ok, {_name, patch}} = :zip.create(~c"patch.zip", [{~c"data.json", "{}"}], [:memory])
      {:ok, {_name, seed}} = :zip.create(~c"seed.zip", [{~c"AP_seed7_P7_Erin-Dig.apmcdig", patch}], [:memory])
      File.write!(Path.join(dir, "AP_seed7.zip"), seed)

      {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}])
      {:ok, server_port} = :inet.port(listen)
      host = start_supervised!({Agent, fn -> %{status: nil, eula: true} end})
      service = start_supervised!({StandInMinecraftService, test: self(), answer: answer(host, server_port)})
      api = StandInMinecraftService.url(service)

      minecraft =
        start_supervised!(
          {Minecraft,
           api: api,
           token: "mc-token",
           dirs: SessionDirs.new(data),
           eula: fn -> Agent.get(host, & &1.eula) end,
           passwords: fn _id -> %{"Erin-Dig" => "erin-pw"} end,
           idle_minutes: fn -> 30 end,
           rules: fn _id -> %{hosted: ["Erin-Dig"], direct: ["Erin-Dig"]} end,
           look_every: 50}
        )

      timings = %{look_every: 50, keep_waiting: 10_000, start_wait: 5_000, status_wait: 1_000}
      admit = &MinecraftTunnel.admit(&1, %{minecraft: minecraft, session: tunnel_session([]), timings: timings})
      route = fn _request -> {:error, "No game client here"} end
      relay = [route: route, connections: self(), minecraft_tunnel: admit]
      bandit = start_supervised!({Bandit, Relay.bandit_options(0, relay, ip: {127, 0, 0, 1})})
      {:ok, {_ip, port}} = ThousandIsland.listener_info(bandit)
      url = "ws://127.0.0.1:#{port}/brave-otter/minecraft/Erin-Dig"
      %{host: host, listen: listen, url: url}
    end

    test "a join starts the server, waits for it, then passes every byte both ways", context do
      client = open(context.url)
      send_binary(client, handshake(2) <> login())
      # Kept waiting at once, while the server starts
      assert Client.next(client) == {:binary, MinecraftTunnel.keep_waiting(1)}
      assert_receive {:minecraft_service, "POST", "/servers/brave-otter-p7/start", "Bearer mc-token", _body}, 5_000
      :ok = Agent.update(context.host, &%{&1 | status: "running"})
      # The client's answer to the request (not understood), dropped, then the server takes over
      send_binary(client, MinecraftTunnel.packet(0x02, MinecraftTunnel.write_var_int(1) <> <<0>>))
      {:ok, socket} = :gen_tcp.accept(context.listen, 5_000)
      expected = handshake(2) <> login()
      assert recv_exactly(socket, byte_size(expected)) == expected
      :ok = :gen_tcp.send(socket, "from the server")
      assert Client.next(client) == {:binary, "from the server"}
      send_binary(client, "from the client")
      assert recv_exactly(socket, 15) == "from the client"
      # The server ends: so does the tunnel
      :ok = :gen_tcp.close(socket)
      assert Client.closed(client) == {1000, ""}
    end

    test "the server list's look is answered while the server sleeps, its ping too", context do
      client = open(context.url)
      send_binary(client, handshake(1) <> MinecraftTunnel.packet(0x00, ""))
      assert Client.next(client) == {:binary, MinecraftTunnel.status_response("Randogeddon: asleep, join to wake it")}
      ping = MinecraftTunnel.packet(0x01, <<0, 0, 0, 0, 0, 0, 0, 42>>)
      send_binary(client, ping)
      assert Client.next(client) == {:binary, ping}
      assert Client.closed(client) == {1000, ""}
      # Nothing was started for it
      refute_received {:minecraft_service, "POST", _target, _auth, _body}
    end

    test "a join the server can't start for is told why", context do
      :ok = Agent.update(context.host, &%{&1 | eula: false})
      client = open(context.url)
      send_binary(client, handshake(2) <> login())
      why = "Randogeddon: Mojang's EULA isn't accepted (the operator's MINECRAFT_EULA)"
      assert Client.next(client) == {:binary, MinecraftTunnel.login_disconnect(why)}
      assert Client.closed(client) == {1000, ""}
    end

    test "a wrong key is closed", context do
      client = open(context.url, "not-the-key")
      assert Client.closed(client) == {1008, "Wrong key, a locked slot, or not hosted here"}
    end
  end
end
