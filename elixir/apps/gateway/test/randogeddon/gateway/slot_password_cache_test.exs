defmodule Randogeddon.Gateway.SlotPasswordCacheTest do
  # The slots' passwords and locks of the seed in room.json, read at most so often, the locks failing closed
  # (SlotPasswordCacheTest.kt). room.json is read through the shared folders' helper; the database is a stand-in
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.RoomJson
  alias Randogeddon.Gateway.SeedFiles
  alias Randogeddon.Gateway.SlotPasswordCache

  @moduletag :tmp_dir
  @moduletag :linux
  @moduletag :shared_folder
  @moduletag :capture_log

  @passwords %{"Alice-HK" => "s3cr3t!", "Bob-Yacht" => "pw"}

  defp room(dir, seed) do
    path = Path.join(dir, "room.json")
    File.write!(path, ~s({"seed_name":"#{seed}","slots":[]}))
    path
  end

  # A database stand-in that counts its reads of the passwords and fails while told to
  defp store(passwords, locked \\ MapSet.new()) do
    {:ok, store} =
      Agent.start_link(fn ->
        %{passwords: passwords, locked: locked, reads: 0, passwords_fail: false, locks_fail: false}
      end)

    store
  end

  defp set(store, key, value), do: Agent.update(store, &Map.put(&1, key, value))
  defp reads(store), do: Agent.get(store, & &1.reads)

  defp cache(store, room, retry \\ 200) do
    read_passwords = fn _seed ->
      store
      |> Agent.get_and_update(&{&1, %{&1 | reads: &1.reads + 1}})
      |> case do
        %{passwords_fail: true} -> raise "no database"
        %{passwords: passwords} -> passwords
      end
    end

    read_locked = fn _seed ->
      case Agent.get(store, & &1) do
        %{locks_fail: true} -> raise "no database"
        %{locked: locked} -> locked
      end
    end

    options = [room: room, read_passwords: read_passwords, read_locked: read_locked, retry: retry]
    start_supervised!({SlotPasswordCache, options})
  end

  test "locks that can't be read at first lock every slot, until they can", %{tmp_dir: dir} do
    store = store(@passwords, MapSet.new(["Bob-Yacht"]))
    set(store, :locks_fail, true)
    cache = cache(store, room(dir, "111"))
    assert SlotPasswordCache.current(cache) == @passwords
    assert SlotPasswordCache.locked(cache) == MapSet.new(Map.keys(@passwords))
    set(store, :locks_fail, false)
    Process.sleep(300)
    assert SlotPasswordCache.locked(cache) == MapSet.new(["Bob-Yacht"])
    # Read once: a later failure keeps what was read
    set(store, :locks_fail, true)
    :ok = SlotPasswordCache.invalidate(cache)
    assert SlotPasswordCache.locked(cache) == MapSet.new(["Bob-Yacht"])
  end

  test "an unlock the tracker tells of is read at the next look, not 10 s later", %{tmp_dir: dir} do
    store = store(@passwords, MapSet.new(["Alice-HK", "Bob-Yacht"]))
    cache = cache(store, room(dir, "777"))
    assert SlotPasswordCache.locked(cache) == MapSet.new(["Alice-HK", "Bob-Yacht"])
    # Alice-HK's key was found: until the gateway is told, the locks read before hold
    set(store, :locked, MapSet.new(["Bob-Yacht"]))
    assert SlotPasswordCache.locked(cache) == MapSet.new(["Alice-HK", "Bob-Yacht"])
    :ok = SlotPasswordCache.invalidate(cache)
    assert SlotPasswordCache.locked(cache) == MapSet.new(["Bob-Yacht"])
  end

  test "passwords that aren't there yet are asked for at most every so often", %{tmp_dir: dir} do
    store = store(%{})
    cache = cache(store, room(dir, "222"))
    for _ <- 1..100, do: assert(SlotPasswordCache.current(cache) == %{})
    assert reads(store) == 1
    # The tracker made them
    set(store, :passwords, @passwords)
    Process.sleep(300)
    assert SlotPasswordCache.current(cache) == @passwords
    assert reads(store) == 2
    # Then kept for a while, read again at once when one changed
    for _ <- 1..100, do: SlotPasswordCache.current(cache)
    assert reads(store) == 2
    :ok = SlotPasswordCache.invalidate(cache)
    SlotPasswordCache.current(cache)
    assert reads(store) == 3
  end

  test "a database that doesn't answer isn't asked at every Connect", %{tmp_dir: dir} do
    store = store(@passwords)
    set(store, :passwords_fail, true)
    # A long wait: on a busy machine 100 looks take longer than the other tests' 200 ms
    cache = cache(store, room(dir, "333"), 60_000)
    for _ <- 1..100, do: assert(SlotPasswordCache.current(cache) == %{})
    assert reads(store) == 1
  end

  test "a new seed in room.json gets its own passwords", %{tmp_dir: dir} do
    store = store(@passwords)
    file = room(dir, "444")
    cache = cache(store, file)
    assert SlotPasswordCache.current(cache) == @passwords
    set(store, :passwords, %{"Carol-SM" => "x"})
    File.write!(file, ~s({"seed_name":"55555","slots":[]}))
    assert SlotPasswordCache.current(cache) == %{"Carol-SM" => "x"}
    # No room.json: no seed, no passwords, no reads
    File.rm!(file)
    reads = reads(store)
    assert SlotPasswordCache.current(cache) == %{}
    assert reads(store) == reads
  end

  test "room.json is read for its seed and first slot", %{tmp_dir: dir} do
    file = room(dir, "666")

    File.write!(
      file,
      ~s({"seed_name":"666","slots":[{"slot":2,"name":"Bob","type":"1"},{"slot":1,"name":"Alice","type":"1"},) <>
        ~s({"slot":3,"name":"G","type":"2"},{"slot":4,"name":"Carol","game":"Super Metroid","type":1}]})
    )

    room = RoomJson.new(file)
    assert {"666", room} = RoomJson.seed_name(room)
    assert {"Alice", room} = RoomJson.first_slot(room)
    # Only the slots with a number, a name and a game, the players' among them by number
    assert {%RoomJson.Slot{name: "Carol", game: "Super Metroid"}, room} = RoomJson.slot(room, 4)
    assert {nil, _room} = RoomJson.slot(room, 1)
    assert SeedFiles.read_seed_name(file) == "666"
    # A link where room.json is: none read
    File.rm!(file)
    File.ln_s!(Path.join(dir, "elsewhere.json"), file)
    File.write!(Path.join(dir, "elsewhere.json"), ~s({"seed_name":"999"}))
    assert {nil, _room} = RoomJson.seed_name(RoomJson.new(file))
  end
end
