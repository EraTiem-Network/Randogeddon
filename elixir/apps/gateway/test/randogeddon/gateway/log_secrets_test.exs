defmodule Randogeddon.Gateway.LogSecretsTest do
  # What of a game server's log and console is the gateway's alone (LogSecretsTest.kt)
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.LineReader
  alias Randogeddon.Gateway.LogSecrets
  alias Randogeddon.Gateway.Processes

  import LogSecrets, only: [without_passwords: 1, sets_password?: 1, one_line: 1]

  test "a refused Connect is logged without its password" do
    # As MultiServer logs it: the packet as Python prints a dict
    line =
      "A client connection was refused due to: {'InvalidGame'}, the sent connect information was " <>
        "{'cmd': 'Connect', 'password': 's3cr3t!#x', 'game': 'Wrong', 'name': 'Alice-HK', 'tags': []}."

    shown = without_passwords(line)
    refute shown =~ "s3cr3t"
    assert shown == String.replace(line, "s3cr3t!#x", "***")
    # As JSON, and with the other kind of quotes
    assert without_passwords(~s({"cmd":"Connect","password":"pw","name":"Bob"})) ==
             ~s({"cmd":"Connect","password":"***","name":"Bob"})

    assert without_passwords(~s('password': "it's", 'x': 1)) == ~s('password': "***", 'x': 1)
  end

  test "a line cut inside a password keeps no part of it" do
    password = String.duplicate("s3cr3t", 1000)

    line =
      "A client connection was refused due to: {'InvalidSlot'}, the sent connect information was " <>
        "{'cmd': 'Connect', 'name': 'Alice', 'password': '#{password}', 'game': 'Wrong'}."

    {[], reader} = LineReader.feed(LineReader.new(Processes.max_log_line()), line)
    [cut] = LineReader.finish(reader)
    shown = without_passwords(cut)
    refute shown =~ "s3c"
    assert String.ends_with?(shown, "'password': '***")
    # Cut right after the quote, and a closed one before an open one
    assert without_passwords(~s({"password": ")) == ~s({"password": "***)
    assert without_passwords(~s('password': 'a', 'x': 'password': "bc)) == ~s('password': '***', 'x': 'password': "***)
  end

  test "the console's options are logged without the passwords" do
    assert without_passwords("Set option server_password to hunter2 and more") == "Set option server_password to ***"
    assert without_passwords("Set option password to hunter2") == "Set option password to ***"
    assert without_passwords("Option server_password is set to hunter2") == "Option server_password is set to ***"

    assert without_passwords("[2026-11-16 10:00:00,000]: Option password is set to None") ==
             "[2026-11-16 10:00:00,000]: Option password is set to ***"

    # What a manager typed
    assert without_passwords(~s(> /option server_password "hunter2")) == "> /option server_password ***"
    # Other options stay
    assert without_passwords("Set option hint_cost to 10") == "Set option hint_cost to 10"
    assert without_passwords("Option release_mode is set to auto") == "Option release_mode is set to auto"
  end

  test "a console line is one line, whatever it brings" do
    assert one_line("/say hi\r/exit") == "/say hi /exit"
    assert one_line("/say hi\n/exit") == "/say hi /exit"
    assert one_line("/say a\0b") == "/say a b"
    assert one_line("/say a\u0085b") == "/say a b"
  end

  test "the room password MultiServer names at its start isn't logged" do
    # A save of before holds the room password of its last run: MultiServer names it as it starts listening
    assert without_passwords("[2026-11-22 10:00:00,000]: Hosting game at 0.0.0.0:38282 (Password: 9f2c4e1a)") ==
             "[2026-11-22 10:00:00,000]: Hosting game at 0.0.0.0:38282 (Password: ***)"

    assert without_passwords("Hosting game at 0.0.0.0:38282 (No password)") ==
             "Hosting game at 0.0.0.0:38282 (No password)"

    # Cut inside it
    assert without_passwords("Hosting game at 0.0.0.0:38282 (Password: 9f2c") ==
             "Hosting game at 0.0.0.0:38282 (Password: ***"
  end

  test "a console line that would set a password of MultiServer's is the gateway's alone" do
    assert sets_password?("/option password open")
    assert sets_password?("  /OPTION server_password hunter2")
    # MultiServer's console splits like a shell: quotes and escapes don't hide it
    assert sets_password?(~s("/option" 'password' ""))
    assert sets_password?("/option server_pass\\word x")
    refute sets_password?("/option hint_cost 10")
    refute sets_password?("/say /option password x")
    refute sets_password?("/options")
    refute sets_password?("")
  end

  test "a console line that would turn the item cheat on is the gateway's alone too" do
    assert LogSecrets.sets_item_cheat?("/option item_cheat true")
    assert LogSecrets.sets_item_cheat?(~s(/option "item_cheat" 1))
    refute LogSecrets.sets_item_cheat?("/option hint_cost 10")
  end
end
