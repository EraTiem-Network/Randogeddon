defmodule Randogeddon.Tracker.Sessions.YamlTextTest do
  # The YAML a player's file may hold, read as Generate.py's reader has it; what isn't known is refused, never guessed.

  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Sessions.YamlText

  defp node!(text) do
    assert {:ok, node} = YamlText.read(text)
    node
  end

  test "maps, lists and texts, as blocks and in one line" do
    text = """
    # A comment
    name: Alice   # another
    game:
      APQuest: 1
      "Hollow Knight": 0
    list:
    - one
    - two: 2
      three: 3
    -
      - deep
    flow: {a: 1, b: [x, 'y z'], c}
    nothing:
    last: ~
    """

    assert node!(text) ==
             {:map,
              [
                {"name", {:scalar, "Alice"}},
                {"game", {:map, [{"APQuest", {:scalar, "1"}}, {"Hollow Knight", {:scalar, "0"}}]}},
                {"list",
                 {:list,
                  [
                    {:scalar, "one"},
                    {:map, [{"two", {:scalar, "2"}}, {"three", {:scalar, "3"}}]},
                    {:list, [{:scalar, "deep"}]}
                  ]}},
                {"flow",
                 {:map, [{"a", {:scalar, "1"}}, {"b", {:list, [{:scalar, "x"}, {:scalar, "y z"}]}}, {"c", :null}]}},
                {"nothing", :null},
                {"last", :null}
              ]}
  end

  test "quoted texts with their escapes" do
    assert node!(~S["a\tb\u00e9\x21"]) == {:scalar, "a\tbé!"}
    assert node!("'it''s'") == {:scalar, "it's"}
    assert node!("\"one\n  two\"") == {:scalar, "one two"}
  end

  test "a text over several lines" do
    assert node!("a: one\n  two\nb: 1") == {:map, [{"a", {:scalar, "one two"}}, {"b", {:scalar, "1"}}]}
    assert node!("a: |\n  one\n  two\nb: 1") == {:map, [{"a", {:scalar, "one\ntwo\n"}}, {"b", {:scalar, "1"}}]}
    # A line break at the end only if the last line has one
    assert node!("a: |\n  one\n  two") == {:map, [{"a", {:scalar, "one\ntwo"}}]}
    assert node!("a: |\nb: 1") == {:map, [{"a", {:scalar, ""}}, {"b", {:scalar, "1"}}]}
    assert node!("a: >-\n\n  one\n  two\n") == {:map, [{"a", {:scalar, "\none two"}}]}
    assert node!("a: >-\n  one\n  two\n") == {:map, [{"a", {:scalar, "one two"}}]}
  end

  test "a tag is told, not lost" do
    assert node!("game: !!str APQuest") == {:map, [{"game", {:tagged, {:scalar, "APQuest"}}}]}
  end

  test "what could be read in two ways is refused" do
    refused = [
      # Anchors, aliases and merge keys
      "a: &x 1\nb: *x",
      "<<: {game: APQuest}",
      # A key given twice, in a block and in one line
      "game: APQuest\ngame: DLCQuest",
      "{a: 1, a: 2}",
      # Characters only some readers take as a line's end, and control characters
      "name: A\u2028game: B",
      "name: A\u0085game: B",
      "name: A\u0001",
      # Not closed, a key within a text, something after a node
      "a: [1, 2",
      ~S(a: "open),
      "a: b: c",
      ~S(a: "b" c),
      "a: 1\n  b: 2",
      # A key's mark in a flow collection, which Generate.py's reader takes off the key
      "{name: A, ?triggers: B}",
      "{name: A, trig?gers: B}",
      "[a, ?b]",
      "{name: :x}",
      # Not UTF-8
      <<"name: ", 0xFF>>
    ]

    for text <- refused, do: assert({text, YamlText.read(text)} == {text, :error})
  end

  test "a document nested without end is refused" do
    assert YamlText.read(String.duplicate("[", 10_000)) == :error
    assert YamlText.read(String.duplicate("- ", 10_000) <> "x") == :error
  end
end
