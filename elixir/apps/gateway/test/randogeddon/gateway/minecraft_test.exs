defmodule Randogeddon.Gateway.MinecraftTest do
  # The hosted Minecraft servers: a seed's Minecraft Dig slots from its patches, whether a session is finished, the
  # servers' keys, and the calls to the minecraft service (a stand-in on a free port): its own token, a slot's password
  # only for a server the gateway hosts, what a look at its servers does
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.Minecraft
  alias Randogeddon.Gateway.Minecraft.DigSlots
  alias Randogeddon.Gateway.Minecraft.FinishedSessions
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.Test.StandInMinecraftService

  @moduletag :tmp_dir

  defp zip(files) do
    entries = Enum.map(files, fn {name, bytes} -> {String.to_charlist(name), bytes} end)
    {:ok, {_name, bytes}} = :zip.create(~c"patch.zip", entries, [:memory])
    bytes
  end

  defp seed(dir, files) do
    path = Path.join(dir, "AP_123.zip")
    File.write!(path, zip(files))
    path
  end

  # Data directory with session `id`'s seed, whose only Minecraft Dig slot is `slot` (P`number`)
  defp session(data, id, number, slot) do
    dir = Path.join([data, "sessions", id])
    File.mkdir_p!(dir)
    patch = zip([{"data.json", "{}"}])
    File.write!(Path.join(dir, "AP_seed#{number}.zip"), zip([{"AP_seed#{number}_P#{number}_#{slot}.apmcdig", patch}]))
  end

  defp service(answer) do
    test = self()
    StandInMinecraftService.url(start_supervised!({StandInMinecraftService, test: test, answer: answer}))
  end

  # Every call the stand-in got so far: method, target, Authorization, body
  defp asked(acc \\ []) do
    receive do
      {:minecraft_service, method, target, authorization, body} -> asked([{method, target, authorization, body} | acc])
    after
      200 -> Enum.reverse(acc)
    end
  end

  @tag :linux
  @tag :shared_folder
  test "a seed's Minecraft Dig slots come from its patches, each with its data json", %{tmp_dir: dir} do
    patch = zip([{"data.json", ~s({"player_name":"Erin-Dig","client_version":16})}, {"archipelago.json", "{}"}])

    seed =
      seed(dir, [
        {"AP_123.archipelago", <<1>>},
        {"AP_123_P7_Erin-Dig.apmcdig", patch},
        {"AP_123_P2_Alice_HK.apmcdig", zip([{"data.json", "{}"}])},
        {"AP_123_P3_Bob.apz5", <<2>>},
        # Without its data.json: not a slot to host
        {"AP_123_P4_Broken.apmcdig", zip([{"other.txt", <<3>>}])}
      ])

    assert {:ok, slots} = DigSlots.read(seed)
    assert Enum.map(slots, &{&1.number, &1.name}) == [{2, "Alice_HK"}, {7, "Erin-Dig"}]
    assert List.last(slots).data == ~s({"player_name":"Erin-Dig","client_version":16})
  end

  @tag :linux
  @tag :shared_folder
  test "a patch whose data json is too long is no slot, and isn't read whole", %{tmp_dir: dir} do
    huge = String.duplicate("x", DigSlots.max_dig_data() + 1)
    fits = String.duplicate("y", DigSlots.max_dig_data())

    seed =
      seed(dir, [
        {"AP_123_P1_Huge.apmcdig", zip([{"data.json", huge}])},
        {"AP_123_P2_Fits.apmcdig", zip([{"data.json", fits}])}
      ])

    assert {:ok, [%{name: "Fits", data: ^fits}]} = DigSlots.read(seed)
  end

  @tag :linux
  @tag :shared_folder
  test "a patch is read only up to its limit, and one whose data json lies past it is no slot", %{tmp_dir: dir} do
    # Bytes that don't pack smaller: the patch itself is longer than the limit before its data.json
    filler = :crypto.strong_rand_bytes(DigSlots.max_dig_patch() + 1)

    seed =
      seed(dir, [
        {"AP_123_P1_Late.apmcdig", zip([{"filler.bin", filler}, {"data.json", "{}"}])},
        {"AP_123_P2_Early.apmcdig", zip([{"data.json", ~s({"slot":2})}, {"filler.bin", filler}])},
        {"AP_123_P3_Next.apmcdig", zip([{"data.json", ~s({"slot":3})}])}
      ])

    # The cut patch spoils neither the one with its data.json first nor the ones after it
    assert {:ok, slots} = DigSlots.read(seed)
    assert Enum.map(slots, &{&1.number, &1.data}) == [{2, ~s({"slot":2})}, {3, ~s({"slot":3})}]
  end

  test "a patch's data json, stored or deflated, and none where it is cut off or too long" do
    deflated = zip([{"archipelago.json", "{}"}, {"data.json", ~s({"slot":7})}])
    assert DigSlots.data(deflated) == ~s({"slot":7})
    assert DigSlots.data(binary_part(deflated, 0, 60)) == nil
    assert DigSlots.data(zip([{"other.txt", "x"}])) == nil
    assert DigSlots.data("not a zip") == nil

    # Stored by hand (no compression): its size in the header
    data = ~s({"slot":1})
    size = byte_size(data)

    stored =
      <<"PK", 3, 4, 20::little-16, 0::little-16, 0::little-16, 0::little-32, 0::little-32, size::little-32,
        size::little-32, 9::little-16, 0::little-16, "data.json", data::binary>>

    assert DigSlots.data(stored) == data
    assert DigSlots.data(binary_part(stored, 0, byte_size(stored) - 1)) == nil
    assert DigSlots.data(zip([{"data.json", String.duplicate("x", DigSlots.max_dig_data() + 1)}])) == nil
  end

  test "whether a session is finished is asked again only after a while, unless it was" do
    table = :ets.new(:finished, [:set, :public])
    state = start_supervised!({Agent, fn -> %{ended: [], asked: []} end})

    finished = fn id ->
      Agent.get_and_update(state, fn s -> {id in s.ended, %{s | asked: s.asked ++ [id]}} end)
    end

    of = fn id, now -> FinishedSessions.of(table, id, finished, 30_000, now) end
    asked = fn -> Agent.get(state, & &1.asked) end
    refute of.("brave-otter", 0)
    # Its other servers, and the next looks within the time, don't ask the database
    refute of.("brave-otter", 3_000)
    Agent.update(state, &%{&1 | ended: ["brave-otter"]})
    refute of.("brave-otter", 29_000)
    assert asked.() == ["brave-otter"]
    # Once the time is past it is asked again, and a finished one each time (it may be reopened)
    assert of.("brave-otter", 30_000)
    assert of.("brave-otter", 30_000)
    Agent.update(state, &%{&1 | ended: []})
    refute of.("brave-otter", 30_000)
    assert asked.() == List.duplicate("brave-otter", 4)
    # Each session on its own; a deleted one is asked anew
    refute of.("calm-heron", 30_000)
    :ok = FinishedSessions.forget(table, "brave-otter")
    refute of.("brave-otter", 30_000)
    assert asked.() == List.duplicate("brave-otter", 4) ++ ["calm-heron", "brave-otter"]
  end

  test "a deleted session's servers are its own, not those of a session whose ID starts the same" do
    keys = ["abc-p1", "abc-p12", "abc-party-p2", "abc-p1-p1", "abcd-p1", "abc-p", "xabc-p1"]
    assert Minecraft.server_keys_of("abc", keys) == ["abc-p1", "abc-p12"]
    assert Minecraft.server_keys_of("abc-p1", keys) == ["abc-p1-p1"]
    assert Minecraft.server_keys_of("abc-party", keys) == ["abc-party-p2"]
    assert Minecraft.server_keys_of("ab", keys) == []
  end

  test "a server's session comes from its key" do
    assert Minecraft.session_of_key("abc-p1") == "abc"
    assert Minecraft.session_of_key("abc-p1-p12") == "abc-p1"
    assert Minecraft.session_of_key("abc-party-p2") == "abc-party"
    assert Minecraft.session_of_key("abc-p") == nil
    assert Minecraft.session_of_key("abc") == nil
    assert Minecraft.session_of_key("-p1") == nil
  end

  @tag :linux
  @tag :shared_folder
  test "without its own token the minecraft service is asked nothing, and the panel says why", %{tmp_dir: data} do
    api = service(fn _method, _path, _body -> {200, ~s({"servers":[]})} end)
    session(data, "brave-otter", 7, "Erin-Dig")

    minecraft =
      start_supervised!(
        {Minecraft,
         api: api,
         token: "",
         dirs: SessionDirs.new(data),
         eula: fn -> true end,
         passwords: fn _id -> %{"Erin-Dig" => "pw"} end,
         idle_minutes: fn -> 30 end,
         rules: fn _id -> %{hosted: ["Erin-Dig"], direct: ["Erin-Dig"]} end}
      )

    refute Minecraft.enabled?(minecraft)
    view = Minecraft.servers(minecraft, "brave-otter")
    refute view.hosting
    assert Enum.map(view.servers, & &1.problem) == [Minecraft.no_minecraft_token()]
    assert Minecraft.start(minecraft, "brave-otter", "Erin-Dig") == {:error, Minecraft.no_minecraft_token()}
    assert Enum.all?(Minecraft.log(minecraft, "brave-otter", 0).logs, fn {_slot, log} -> log.lines == [] end)
    # Nothing runs in the background either
    assert asked() == []
  end

  @tag :linux
  @tag :shared_folder
  test "the minecraft service gets its own token, and a slot's password only for a server the gateway hosts",
       %{tmp_dir: data} do
    # Another session's server first, and named as this session's: code in a hosted server could answer anything
    servers = ~s({"servers":[
      {"key":"other-fox-p2","status":"running","players":["Mallory"],"relay":39001,"session":"brave-otter"},
      {"key":"brave-otter-p7","status":"running","players":["Erin"],"relay":39000,"session":"other-fox"}
    ]})

    api =
      service(fn
        "GET", ["servers"], _body -> {200, servers}
        "PUT", ["servers", _key], _body -> {200, "{}"}
        "POST", ["servers", _key, "start"], _body -> {200, "{}"}
        "POST", ["servers", _key, "command"], _body -> {204, ""}
      end)

    session(data, "brave-otter", 7, "Erin-Dig")
    # Its Minecraft Dig slot is hosted, but not here: its Session-Managers run its server
    session(data, "other-fox", 2, "Mal-Dig")
    test = self()

    rules = fn
      "brave-otter" -> %{hosted: ["Erin-Dig"], direct: ["Erin-Dig"]}
      _other -> %{hosted: ["Mal-Dig"]}
    end

    passwords = fn id ->
      send(test, {:passwords_of, id})
      %{"Erin-Dig" => "erin-pw", "Mal-Dig" => "mal-pw"}
    end

    minecraft =
      start_supervised!(
        {Minecraft,
         api: api,
         token: "mc-token",
         dirs: SessionDirs.new(data),
         eula: fn -> true end,
         passwords: passwords,
         idle_minutes: fn -> 30 end,
         rules: rules,
         look_every: nil}
      )

    assert Minecraft.enabled?(minecraft)
    assert Minecraft.start(minecraft, "brave-otter", "Erin-Dig") == :ok
    calls = asked()
    commands = for {"POST", target, _auth, body} <- calls, String.ends_with?(target, "/command"), do: {target, body}
    assert [{"/servers/brave-otter-p7/command", line}] = commands
    assert JSON.decode!(line) == %{"line" => ~s(connect 127.0.0.1 39000 "erin-pw")}

    assert [{"PUT", "/servers/brave-otter-p7", _auth, files} | _rest] = calls
    assert %{"session" => "brave-otter", "slot" => "Erin-Dig", "seed" => "AP_seed7.zip"} = JSON.decode!(files)
    assert %{"data" => "{}", "eula" => true} = JSON.decode!(files)

    assert_received {:passwords_of, "brave-otter"}
    refute_received {:passwords_of, "other-fox"}
    # Every call with the minecraft service's own token
    assert calls != []
    assert Enum.all?(calls, fn {_method, _target, auth, _body} -> auth == "Bearer mc-token" end), inspect(calls)
  end

  test "a look stops the servers of a finished session and puts an empty one to sleep", %{tmp_dir: data} do
    now = System.system_time(:millisecond)

    servers = ~s({"servers":[
      {"key":"brave-otter-p7","status":"running","players":[],"lastPlayer":0},
      {"key":"calm-heron-p1","status":"starting","players":[]},
      {"key":"quiet-fox-p3","status":"running","players":[],"lastPlayer":#{now}},
      {"key":"still-lake-p2","status":"crashed","players":[],"lastPlayer":0}
    ]})

    api =
      service(fn
        "GET", ["servers"], _body -> {200, servers}
        "POST", ["servers", _key, "stop"], _body -> {202, "{}"}
      end)

    minecraft =
      start_supervised!(
        {Minecraft,
         api: api,
         token: "mc-token",
         dirs: SessionDirs.new(data),
         idle_minutes: fn -> 30 end,
         finished: &(&1 == "calm-heron"),
         look_every: nil}
      )

    assert Minecraft.look(minecraft) == :ok
    stopped = for {"POST", target, _auth, _body} <- asked(), do: target
    assert Enum.sort(stopped) == ["/servers/brave-otter-p7/stop", "/servers/calm-heron-p1/stop"]
    # Still ending at the next look: not asked again
    assert Minecraft.look(minecraft) == :ok
    assert for({"POST", target, _auth, _body} <- asked(), do: target) == []
    # The service's states as it said them, for a session without a seed (no Minecraft Dig slot): none of its
    assert Minecraft.servers(minecraft, "brave-otter").servers == []
  end

  test "who plays on a server keeps its session awake, and a server that just got ready waits for its player",
       %{tmp_dir: data} do
    now = System.system_time(:millisecond)

    servers = ~s({"servers":[
      {"key":"brave-otter-p7","status":"running","players":["Erin"],"lastPlayer":0},
      {"key":"calm-heron-p1","status":"running","players":[],"lastPlayer":0,"since":#{now}},
      {"key":"quiet-fox-p3","status":"running","players":[],"lastPlayer":0,"since":0}
    ]})

    api =
      service(fn
        "GET", ["servers"], _body -> {200, servers}
        "POST", ["servers", _key, "stop"], _body -> {202, "{}"}
      end)

    test = self()

    minecraft =
      start_supervised!(
        {Minecraft,
         api: api,
         token: "mc-token",
         dirs: SessionDirs.new(data),
         idle_minutes: fn -> 5 end,
         played: &send(test, {:played, &1}),
         look_every: nil}
      )

    assert Minecraft.look(minecraft) == :ok
    assert_received {:played, "brave-otter"}
    refute_received {:played, _other}
    assert for({"POST", target, _auth, _body} <- asked(), do: target) == ["/servers/quiet-fox-p3/stop"]
  end
end
