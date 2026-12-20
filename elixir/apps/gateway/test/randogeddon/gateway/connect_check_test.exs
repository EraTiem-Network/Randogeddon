defmodule Randogeddon.Gateway.ConnectCheckTest do
  # Every frame of a game client checked before MultiServer sees it (ConnectCheckTest.kt)
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.ConnectCheck
  alias Randogeddon.Gateway.ConnectCheck.Before
  alias Randogeddon.Gateway.ConnectionLimits.Limits

  @passwords %{"Alice-HK" => "s3cr3t!", "Bob-Yacht" => "other"}

  defp connect(name, password) do
    ~s([{"cmd":"Connect","password":"#{password}","game":"","name":"#{name}",) <>
      ~s("uuid":"x","items_handling":7,"tags":[]}])
  end

  # The check after the Connect (no limits), with a fixed password map
  defp check(text, passwords \\ @passwords) do
    {verdict, nil} = ConnectCheck.check(text, fn -> passwords end)
    verdict
  end

  # The check before the client's Connect passed, with what it may still send
  defp check_before(text, before \\ Before.new(32)) do
    ConnectCheck.check(text, fn -> @passwords end, fn -> MapSet.new() end, before)
  end

  defp verdict_before(text), do: text |> check_before() |> elem(0)

  test "a locked slot is refused even with its password, until its key is found" do
    passwords = %{"Alice-HK" => "s3cr3t!", "Bob-Yacht" => "pw"}

    connect_with = fn locked ->
      {verdict, nil} = ConnectCheck.check(connect("Alice-HK", "s3cr3t!"), fn -> passwords end, fn -> locked end)
      verdict
    end

    assert connect_with.(MapSet.new(["Alice-HK"])) == {:refuse, "Alice-HK", :locked}
    assert connect_with.(MapSet.new(["Bob-Yacht"])) == {:join, "Alice-HK"}
    assert connect_with.(MapSet.new()) == {:join, "Alice-HK"}
    # Locks that couldn't be known: every slot is
    assert connect_with.(:all) == {:refuse, "Alice-HK", :locked}
    assert ConnectCheck.answer(:locked) == ~s([{"cmd":"ConnectionRefused","errors":["SlotLocked"]}])
  end

  test "the room asks for a password, so clients that send theirs only then do" do
    room_info =
      ~s([{"cmd":"RoomInfo","password":false,"games":["Brotato"],) <>
        ~s("version":{"major":0,"minor":6,"build":8,"class":"Version"},"time":1763577600.1234567}])

    assert ConnectCheck.asking_for_password(room_info) ==
             ~s([{"cmd":"RoomInfo","password":true,"games":["Brotato"],) <>
               ~s("version":{"major":0,"minor":6,"build":8,"class":"Version"},"time":1763577600.1234567}])

    # Anything else as it is, also a text that only mentions it
    print = ~s([{"cmd":"PrintJSON","data":[{"text":"RoomInfo"}],"type":"Chat",  "slot":1}])
    assert ConnectCheck.asking_for_password(print) == print
    assert ConnectCheck.room_info_asking(print) == :unchanged
    assert ConnectCheck.asking_for_password("not json RoomInfo") == "not json RoomInfo"
    other = ~s([{"cmd":"Connected","slot":1}])
    assert ConnectCheck.asking_for_password(other) == other
  end

  test "the right password passes" do
    assert check(connect("Alice-HK", "s3cr3t!")) == {:join, "Alice-HK"}
  end

  test "a wrong password, another slot's password or none is refused" do
    assert check(connect("Alice-HK", "wrong")) == {:refuse, "Alice-HK", :password}
    assert check(connect("Alice-HK", "other")) == {:refuse, "Alice-HK", :password}
    assert check(connect("Alice-HK", "")) == {:refuse, "Alice-HK", :password}
    assert check(~s([{"cmd":"Connect","name":"Alice-HK","password":12}])) == {:refuse, "Alice-HK", :password}
    assert check(~s([{"cmd":"Connect","name":"Alice-HK"}])) == {:refuse, "Alice-HK", :password}
    assert ConnectCheck.answer(:password) == ~s([{"cmd":"ConnectionRefused","errors":["InvalidPassword"]}])
  end

  test "escaped spellings are checked like plain ones" do
    # MultiServer reads \u0043onnect as Connect and \u0041lice as Alice
    escaped = ~S([{"cmd":"\u0043onnect","name":"\u0041lice-HK","password":"wrong"}])
    assert check(escaped) == {:refuse, "Alice-HK", :password}
  end

  test "a Connect hidden behind other packets is found" do
    assert check(~s([{"cmd":"Sync"},{"cmd":"Connect","name":"Bob-Yacht","password":"s3cr3t!"}])) ==
             {:refuse, "Bob-Yacht", :password}
  end

  test "a name without a password is refused here, whatever MultiServer knows it as" do
    # A typo; but also an item link's group, which MultiServer takes in under its name without any password
    assert check(connect("Typo-HK", "whatever")) == {:refuse, "Typo-HK", :unknown}
    assert check(connect("Everyone", "")) == {:refuse, "Everyone", :unknown}
    tracker = ~s([{"cmd":"Connect","name":"Everyone","password":null,"game":"","tags":["TextOnly"]}])
    assert check(tracker) == {:refuse, "Everyone", :unknown}
    # No name, or one that isn't text
    assert check(~s([{"cmd":"Connect","password":"x"}])) == {:refuse, nil, :unknown}
    assert check(~s([{"cmd":"Connect","name":7}])) == {:refuse, nil, :unknown}
    assert ConnectCheck.answer(:unknown) == ~s([{"cmd":"ConnectionRefused","errors":["InvalidSlot"]}])
  end

  test "one Connect that doesn't pass refuses the frame, also behind one that does" do
    frame =
      ~s([{"cmd":"Connect","name":"Alice-HK","password":"s3cr3t!"},{"cmd":"Connect","name":"Everyone","password":""}])

    assert check(frame) == {:refuse, "Everyone", :unknown}
  end

  test "without known passwords every Connect is refused" do
    assert check(connect("Alice-HK", "s3cr3t!"), %{}) == {:refuse, "Alice-HK", :password}
    # Other packets still pass (MultiServer ignores them before a Connect)
    assert check(~s([{"cmd":"GetDataPackage"}]), %{}) == :forward
  end

  test "passwords are only looked up for a Connect" do
    counter = :counters.new(1, [])

    lookup = fn ->
      :counters.add(counter, 1, 1)
      @passwords
    end

    ConnectCheck.check(~s([{"cmd":"LocationChecks","locations":[1]}]), lookup)
    assert :counters.get(counter, 1) == 0
    ConnectCheck.check(connect("Alice-HK", "s3cr3t!"), lookup)
    assert :counters.get(counter, 1) == 1
  end

  test "other packets pass untouched" do
    assert check(~s([{"cmd":"LocationChecks","locations":[1,2,3]}])) == :forward
    assert check(~s([{"cmd":"Say","text":"Connect me pls"}])) == :forward
  end

  test "anything that isn't a JSON array of packets closes the connection" do
    assert {:close, _} = check(~s({"cmd":"Connect"}))
    assert {:close, _} = check("not json")
    assert {:close, _} = check(~s([{"cmd":"Sync"}] trailing))
  end

  test "a packet that isn't an object with a command closes the connection" do
    # MultiServer would log each whole, then end the connection
    for frame <- [~s([{}]), ~s([[1]]), ~s([1]), ~s([{"cmd":"GetDataPackage"},{"text":"x"}])] do
      assert {{:close, _}, _} = check_before(frame), frame
      assert {:close, _} = check(frame), frame
    end

    # Before the Connect the command is a string; after it, MultiServer answers anything else itself
    assert {:close, _} = verdict_before(~s([{"cmd":5}]))
    assert check(~s([{"cmd":5}])) == :forward
  end

  test "before the Connect only the data package and the Connect go on" do
    assert verdict_before(~s([{"cmd":"GetDataPackage","games":["Hollow Knight"]}])) == :forward
    assert verdict_before("[]") == :forward
    assert verdict_before(~s([{"cmd":"Say","text":"Connect me pls"}])) == {:only, nil}

    mixed = ~s([{"cmd":"LocationChecks","locations":[1]},{"cmd":"GetDataPackage","games":["A"]},{"cmd":"Sync"}])
    assert verdict_before(mixed) == {:only, ~s([{"cmd":"GetDataPackage","games":["A"]}])}

    # A frame with a Connect that passes goes on whole: the packets after it are the slot's
    with_connect =
      ~s([{"cmd":"GetDataPackage"},{"cmd":"Connect","name":"Alice-HK","password":"s3cr3t!"},{"cmd":"Sync"}])

    assert verdict_before(with_connect) == {:join, "Alice-HK"}
    # After the Connect, everything
    assert check(~s([{"cmd":"Say","text":"hi"}])) == :forward
  end

  test "before the Connect the packets are counted over every frame" do
    two = ~s([{"cmd":"GetDataPackage"},{"cmd":"GetDataPackage"}])
    {verdict, before} = check_before(two, Before.new(3))
    assert verdict == :forward
    assert before.packets_left == 1
    assert {{:close, _}, _} = check_before(two, before)
    # One frame full of them
    many = Enum.map_join(1..33, ",", fn _ -> ~s({"cmd":"GetDataPackage"}) end)
    assert {:close, _} = verdict_before("[#{many}]")
  end

  test "real clients' openings pass" do
    # CommonClient: the games it lacks in one request, then the Connect
    packets = %Limits{}.packets_before_connect

    {verdict, before} =
      check_before(~s([{"cmd":"GetDataPackage","games":["Archipelago","Hollow Knight"]}]), Before.new(packets))

    assert verdict == :forward

    connect =
      ~s([{"cmd":"Connect","password":"s3cr3t!","name":"Alice-HK","version":{"major":0,"minor":6,"build":8,) <>
        ~s("class":"Version"},"tags":["AP"],"items_handling":7,"uuid":"6c1f","game":"Hollow Knight","slot_data":true}])

    assert {{:join, "Alice-HK"}, _} = check_before(connect, before)

    # A client asking one game a frame, for a multiworld of twenty games
    one_by_one =
      Enum.reduce(0..19, Before.new(packets), fn i, before ->
        {verdict, before} = check_before(~s([{"cmd":"GetDataPackage","games":["Game #{i}"]}]), before)
        assert verdict == :forward
        before
      end)

    assert {{:join, "Alice-HK"}, _} = check_before(connect, one_by_one)

    # The Connect in the same frame as the request
    same_frame =
      ~s([{"cmd":"GetDataPackage","games":["Hollow Knight"]},) <>
        ~s({"cmd":"Connect","name":"Alice-HK","password":"s3cr3t!","game":""}])

    assert verdict_before(same_frame) == {:join, "Alice-HK"}
  end

  test "the password is compared as a whole, in any script" do
    unicode = %{"Alice-HK" => "pässwörd-日本"}
    assert check(connect("Alice-HK", "pässwörd-日本"), unicode) == {:join, "Alice-HK"}
    assert check(connect("Alice-HK", "pässwörd-日"), unicode) == {:refuse, "Alice-HK", :password}
    assert check(connect("Alice-HK", "pässwörd-日本x"), unicode) == {:refuse, "Alice-HK", :password}
    assert check(connect("Alice-HK", "passwörd-日本"), unicode) == {:refuse, "Alice-HK", :password}
  end

  test "duplicate keys are read like MultiServer reads them" do
    # Python's json.loads keeps the last of duplicate keys, and so does this parser: both see the same password
    assert check(~s([{"cmd":"Connect","name":"Alice-HK","password":"s3cr3t!","password":"x"}])) ==
             {:refuse, "Alice-HK", :password}

    assert check(~s([{"cmd":"Connect","name":"Alice-HK","password":"x","password":"s3cr3t!"}])) ==
             {:join, "Alice-HK"}
  end

  test "MultiServer gets the room's password in place of the slot's, the rest as it came" do
    frame = ~s([{"cmd":"Sync"},{"cmd":"Connect","name":"Bob-Yacht","password":"other","version":{"major":0},"n":1.50}])

    assert ConnectCheck.with_room_password(frame, "r00m") ==
             ~s([{"cmd":"Sync"},{"cmd":"Connect","name":"Bob-Yacht","password":"r00m","version":{"major":0},"n":1.50}])

    # Of a key given twice, the last, in the place of the first
    assert ConnectCheck.with_room_password(~s([{"cmd":"Connect","password":"a","name":"x","password":"b"}]), "r") ==
             ~s([{"cmd":"Connect","password":"r","name":"x"}])
  end
end
