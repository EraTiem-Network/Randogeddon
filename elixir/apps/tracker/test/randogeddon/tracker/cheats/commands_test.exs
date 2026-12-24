defmodule Randogeddon.Tracker.Cheats.CommandsTest do
  # CheatsTest.kt's cases of the console commands (hostile names too), a name looked up in its list, and what the log
  # and the feed say of a cheat
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Cheats.Commands
  alias Randogeddon.Tracker.Cheats.KnownNames
  alias Randogeddon.Tracker.Cheats.Texts
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.State.Feed
  alias Randogeddon.Tracker.State.PlayerText

  # Elden Ring's location names may end in a space (so may any game's)
  @seedtree "LL/RVV: Golden Seed - seedtree to SW "

  defp find(value, names), do: names |> KnownNames.new() |> KnownNames.find(value)
  defp one_line?(text), do: not (text |> String.to_charlist() |> Enum.any?(&PlayerText.control?/1))

  test "names go to the console in double quotes, with quotes and backslashes escaped" do
    assert Commands.console_word("Mantis Claw") == ~S("Mantis Claw")
    assert Commands.console_word("Queen's Gardens") == ~S("Queen's Gardens")
    assert Commands.console_word(~S(A "B" C)) == ~S("A \"B\" C")
    assert Commands.console_word("back\\slash") == ~S("back\\slash")
  end

  test "no control character reaches the console" do
    # A line break would start a command of its own
    assert Commands.console_word("Mantis Claw\n/release Bob") == ~S("Mantis Claw/release Bob")
    assert Commands.command(:release, "Bob-Yacht\r\n/collect Ann", nil) == "/release Bob-Yacht/collect Ann"

    client = GameServerClient.new("http://localhost:1", "")
    # Refused before the gateway is asked (there is none here)
    line = ~s(/send "A" "B"\n/release C)
    refused = assert_raise SessionProblemError, fn -> GameServerClient.command(client, "brave-otter", line) end
    assert refused.refusal.problem == :command_control
  end

  test "a name can't end its word or start another command, whatever it is" do
    # A quote or a backslash at the end, both, a line break of every kind, a null
    for name <- ["A\"", "A\\", "A\\\"", "\"", "\\\\", "A\u0085/exit", "A\n/exit", "A\r/exit", "A\0", "\" \"/exit"] do
      for action <- [:item, :location, :hint, :hint_location, :key_location, :key_hint, :unlock],
          command <- [Commands.command(action, name, name), Commands.give(name, name)] do
        assert one_line?(command), inspect(command)
        assert [_command, word, word] = words(command)
        assert word == Commands.console_text(name)
      end

      for action <- [:release, :collect], do: assert(one_line?(Commands.command(action, name, nil)))
      assert ["/send_locations", _world, "1", "2"] = words(Commands.locations(name, [1, 2]))
    end
  end

  # `command` split as shlex splits it: words between spaces, a quoted one with its escapes (each word and the ones
  # before it, the newest first)
  defp words(command), do: command |> String.to_charlist() |> split(:none, [], [])

  defp split([], :none, word, words), do: Enum.reverse(with_word(word, words))
  defp split([?\s | rest], :none, word, words), do: split(rest, :none, [], with_word(word, words))
  defp split([?" | rest], :none, word, words), do: split(rest, :quoted, word, words)
  defp split([?" | rest], :quoted, word, words), do: split(rest, :none, word, words)

  defp split([?\\, char | rest], :quoted, word, words) when char in [?", ?\\],
    do: split(rest, :quoted, [char | word], words)

  defp split([char | rest], state, word, words), do: split(rest, state, [char | word], words)

  defp with_word(word, words), do: [word |> Enum.reverse() |> List.to_string() | words]

  test "each cheat is its server command" do
    assert Commands.command(:item, "Alice-HK", "Mantis Claw") == ~S(/send "Alice-HK" "Mantis Claw")

    assert Commands.command(:location, "Team-RoR2", "Titanic Plains: Chest 1") ==
             ~S(/send_location "Team-RoR2" "Titanic Plains: Chest 1")

    # These two take the rest of the line as the name, quotes included
    assert Commands.command(:release, "Bob's Yacht", nil) == "/release Bob's Yacht"
    assert Commands.command(:collect, "Bob-Yacht", nil) == "/collect Bob-Yacht"
    assert Commands.command(:hint, "Alice-HK", "Mantis Claw") == ~S(/hint "Alice-HK" "Mantis Claw")

    assert Commands.command(:hint_location, "Alice-HK", "King's Pass") == ~S(/hint_location "Alice-HK" "King's Pass")
    # A locked slot: its key's location in the world it is in, checked (Unlock) or hinted
    assert Commands.command(:unlock, "Bob", "Chest B") == ~S(/send_location "Bob" "Chest B")
    assert Commands.command(:key_hint, "Bob", "Chest B") == ~S(/hint_location "Bob" "Chest B")
    assert Commands.command(:key_location, "Bob", "Chest B") == ~S(/send_location "Bob" "Chest B")
  end

  test "a single location goes by its ID where the tracker knows it, else by its name" do
    assert Commands.one_location("Alice-ER", @seedtree, 7_000_894) == ~S(/send_locations "Alice-ER" 7000894)

    assert Commands.one_location("Alice-ER", "Church of Elleh", nil) ==
             ~S(/send_location "Alice-ER" "Church of Elleh")

    # One checked to the slot goes in the world that holds it
    assert Commands.one_location("Bob", "Cellar ", 70) == ~S(/send_locations "Bob" 70)
    assert Commands.one_location("Bob", "Cellar ", nil) == Commands.command(:location, "Bob", "Cellar ")
  end

  test "the server message of a hint of only the slot is one line and never a command" do
    line = Feed.slot_hint_line("Alice-HK", "Mantis Claw", "Bob-LttP")
    assert line == "Hint: Alice-HK's Mantis Claw is somewhere in Bob-LttP's world."
    line = Feed.slot_hint_line("/release Ann\n", "Dash\r\n/collect Bob", "Bob\0")
    assert line == "Hint: /release Ann's Dash/collect Bob is somewhere in Bob's world."
    assert one_line?(line)
  end

  test "the server message of a key hint of only the slot names every world it opens and never a location" do
    assert Feed.key_hint_line(["Alice-Locked"], "Bob") == "Hint: the key to Alice-Locked is somewhere in Bob's world."

    assert Feed.key_hint_line(["Carol", "Dave"], "Bob") ==
             "Hint: the key to Carol and Dave is somewhere in Bob's world."

    line = Feed.key_hint_line(["Carol\n/release Ann"], "Bob\r\n")
    assert String.starts_with?(line, "Hint: ") and one_line?(line)
  end

  test "the feed says who did what" do
    at = "Chest B (in Bob)"
    assert Texts.cheat("Ada", :item, "Alice-HK", "Mantis Claw") == "Ada gave Mantis Claw to Alice-HK"
    assert Texts.cheat("Ada", :release, "Bob-Yacht", nil) == "Ada released Bob-Yacht"
    assert Texts.cheat("Ada", :unlock, "Alice-Locked", nil) == "Ada unlocked Alice-Locked"
    assert Texts.cheat("Ada", :unlock, "Alice-Locked", at) == "Ada unlocked Alice-Locked (its key at Chest B (in Bob))"

    assert Texts.cheat("Ada", :key_hint, "Alice-Locked", at) ==
             "Ada hinted where the key to Alice-Locked is: Chest B (in Bob)"

    # Only the slot: the world, never the location
    assert Texts.cheat("Ada", :key_hint, "Alice-Locked", "in Bob") ==
             "Ada hinted where the key to Alice-Locked is: in Bob"

    assert Texts.cheat("Ada", :key_location, "Alice-Locked", at) ==
             "Ada checked the key to Alice-Locked at Chest B (in Bob)"

    # Anyone but an Administrator with their role
    assert Texts.cheat("Bob", :item, "Alice-HK", "Mantis Claw", "support") ==
             "Bob (support) gave Mantis Claw to Alice-HK"

    assert Texts.cheat("Sam", :hint, "Alice-HK", "Dash", "manager") == "Sam (Session-Manager) hinted Dash for Alice-HK"
  end

  test "a single name ending in a space is found with and without its space, as the game has it" do
    items = ["Golden Seed ", "Flask"]
    locations = [@seedtree, "Church of Elleh"]
    trimmed = String.trim(@seedtree)
    for asked <- [@seedtree, trimmed, " #{trimmed}  "], do: assert(find(asked, locations) == @seedtree)
    assert find("Golden Seed", items) == "Golden Seed "
    assert find("Golden Seed ", items) == "Golden Seed "
    # A name without a space at its end as before, also asked with spaces around it
    assert find(" Flask ", items) == "Flask"
    assert find("Church of Elleh", locations) == "Church of Elleh"
    # Nothing for no value, a blank one, or a name the list doesn't have
    for asked <- [nil, "", "   ", "Golden Seed"], do: assert(find(asked, locations) == nil)
    # The log's and the feed's line name it as the game does
    assert Texts.cheat("Ada", :location, "Alice-ER", find(trimmed, locations)) == "Ada checked #{@seedtree} in Alice-ER"
  end

  test "two names that differ only by their end spaces are found exactly" do
    twins = ["Chest ", "Chest  "]
    assert find("Chest ", twins) == "Chest "
    assert find("Chest  ", twins) == "Chest  "
    for asked <- ["Chest", " Chest", "Chest   "], do: assert(find(asked, twins) == nil)
  end
end
