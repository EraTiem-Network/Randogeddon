defmodule Randogeddon.Gateway.ProtocolJsonTest do
  # The protocol's JSON read completely and written back as it came (as kotlinx's JsonElement)
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.ProtocolJson

  test "a frame is written back as it came: the keys' order, the numbers' spelling" do
    numbers = ~s("time":1763577600.1234567,"n":1.50,"big":12345678901234567890,"e":1e3,"f":1.0E+3,"g":-2e-1)
    text = ~s([{"cmd":"RoomInfo",#{numbers},"x":null}])
    assert {:ok, value} = ProtocolJson.decode(text)
    assert ProtocolJson.encode(value) == text
    # Whitespace between the values is dropped, around them allowed
    assert {:ok, spaced} = ProtocolJson.decode(~s( [ {"a" : [1, true, false]} ] \n))
    assert ProtocolJson.encode(spaced) == ~s([{"a":[1,true,false]}])
  end

  test "of a key given twice the last value counts, in the place of the first" do
    {:ok, value} = ProtocolJson.decode(~s({"password":"a","name":"x","password":"b"}))
    assert ProtocolJson.string(value, "password") == "b"
    assert ProtocolJson.encode(value) == ~s({"password":"b","name":"x"})
    # Numbers keep their spelling there too, and a string's digits are no number
    {:ok, value} = ProtocolJson.decode(~s({"n":1E2,"s":"-3e1 \\" 7","m":[2e0,{"n":5}],"n":4e1}))
    assert ProtocolJson.encode(value) == ~s({"n":4e1,"s":"-3e1 \\" 7","m":[2e0,{"n":5}]})
  end

  test "escapes are read, and written as JSON" do
    {:ok, value} = ProtocolJson.decode(~S({"cmd":"\u0043onnect","t":"a\"b\\c\nd","u":"日本"}))
    assert ProtocolJson.string(value, "cmd") == "Connect"
    assert ProtocolJson.string(value, "t") == "a\"b\\c\nd"
    assert ProtocolJson.encode(value) == ~S({"cmd":"Connect","t":"a\"b\\c\nd","u":"日本"})
  end

  test "anything else isn't JSON" do
    for text <- ["", "not json", "[1,]", ~s({"a":1}}), "[1] [2]", "{'a':1}", "NaN"] do
      assert ProtocolJson.decode(text) == :error, text
    end
  end

  test "fields: read, set in place or at the end, removed" do
    {:ok, object} = ProtocolJson.decode(~s({"a":1,"b":"x"}))
    assert ProtocolJson.get(object, "a") == {:number, "1"}
    assert ProtocolJson.get(object, "c") == :missing
    assert ProtocolJson.get([1], "a") == :missing
    assert ProtocolJson.string(object, "a") == nil
    assert ProtocolJson.content(ProtocolJson.get(object, "a")) == "1"
    assert ProtocolJson.encode(ProtocolJson.put(object, "a", true)) == ~s({"a":true,"b":"x"})
    assert ProtocolJson.encode(ProtocolJson.put(object, "c", 1.5)) == ~s({"a":1,"b":"x","c":1.5})
    assert ProtocolJson.encode(ProtocolJson.delete(object, "a")) == ~s({"b":"x"})
  end

  test "values compare as kotlinx's do: an object's order doesn't count, a number is its text" do
    {:ok, one} = ProtocolJson.decode(~s({"a":1,"b":{"c":2}}))
    {:ok, other} = ProtocolJson.decode(~s({"b":{"c":2},"a":1}))
    {:ok, spelled} = ProtocolJson.decode(~s({"a":1.0,"b":{"c":2}}))
    assert ProtocolJson.normalize(one) == ProtocolJson.normalize(other)
    refute ProtocolJson.normalize(one) == ProtocolJson.normalize(spelled)
    refute ProtocolJson.normalize("1") == ProtocolJson.normalize({:number, "1"})
  end
end
