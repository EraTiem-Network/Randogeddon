defmodule Randogeddon.Tracker.Sessions.PlayerYamlsTest do
  # The slots of the uploaded player YAMLs and what is wrong with them, as PlayerYamlsTest.kt has them.

  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Sessions.PlayerYamls
  alias Randogeddon.Tracker.Web.Refusals

  defp yaml(file, content), do: %{file_name: file, content: content}

  defp named(file, name), do: yaml("#{file}.yaml", "name: #{name}\ngame: APQuest")

  defp problems(result), do: Enum.map(result.problems, &{&1.args["file"], &1.problem})

  defp names(result), do: Enum.map(result.worlds, & &1.name)

  test "names and games of plain, weighted and multi-document YAMLs" do
    result =
      PlayerYamls.inspect_files([
        yaml("alice.yaml", "name: Alice-HK\ngame: Hollow Knight\nHollow Knight:\n  start_location: king's_pass\n"),
        yaml("bob.yaml", "name: Bob\ngame:\n  Celeste 64: 1\n  DLCQuest: 1\n"),
        yaml("two.yaml", "name: Carol-A\ngame: APQuest\n---\nname: Carol-B\ngame: APQuest\n")
      ])

    assert result.problems == []
    assert result.invalid == []

    assert Enum.map(result.worlds, &{&1.name, &1.game}) == [
             {"Alice-HK", "Hollow Knight"},
             {"Bob", "Celeste 64 / DLCQuest"},
             {"Carol-A", "APQuest"},
             {"Carol-B", "APQuest"}
           ]
  end

  test "a slot's name is no path step and one line without direction controls" do
    result =
      PlayerYamls.inspect_files([
        named("up", "'..'"),
        named("dot", "'.'"),
        named("turned", ~S["Bob\u202e"]),
        named("lines", ~S["A\nB"]),
        # Dots inside a name are fine
        named("fine", "A.B")
      ])

    assert problems(result) == for(file <- ~w[up dot turned lines], do: {"#{file}.yaml", :yaml_name_characters})
    assert names(result) == ["A.B"]
  end

  test "a name Archipelago would change is refused, too long or with a placeholder" do
    result =
      PlayerYamls.inspect_files([
        # 17 characters: Archipelago cuts it to 16
        named("long", "Christopher-Celes"),
        named("number", "Player{number}"),
        named("upper", "P{PLAYER}"),
        named("percent", "P%number%"),
        named("brace", ~S["A{"]),
        named("closing", ~S["A}"]),
        named("empty", ~S["A{}"]),
        named("double", ~S["A{{B"]),
        named("format", ~S["A{x!r}"]),
        named("attribute", ~S["A{x.y}"]),
        named("player", ~S["A%player%"]),
        named("percents", ~S["100%%"]),
        # 16 characters (code points: an emoji is one) is kept as it is
        named("sixteen", "Dave-Timespinner"),
        named("emoji", ~S["Dave-Timespinne😀"]),
        # A lone % and the placeholders in another case are kept as they are by Archipelago
        named("lone", ~S["100%"]),
        named("apart", ~S["A%B%C"]),
        named("cased", ~S["A%PLAYER%"])
      ])

    placeholders = ~w[number upper percent brace closing empty double format attribute player percents]

    assert problems(result) ==
             [{"long.yaml", :yaml_name_too_long}] ++
               for(file <- placeholders, do: {"#{file}.yaml", :yaml_name_placeholder})

    assert hd(result.problems).args["max"] == "16"
    assert names(result) == ["Dave-Timespinner", "Dave-Timespinne😀", "100%", "A%B%C", "A%PLAYER%"]
  end

  test "a slot named like the locks' slot is a problem only while the session uses locks" do
    files = [named("locks", "locks"), named("other", "Locksmith")]
    # Without locks it is a slot like any other
    assert PlayerYamls.inspect_files(files).problems == []

    result = PlayerYamls.inspect_files(files, true)
    assert problems(result) == [{"locks.yaml", :yaml_locks_slot}]
    assert hd(result.problems).args["name"] == "locks"
    assert Refusals.english(hd(result.problems)) =~ "the locks' slot's"
    # A player YAML all the same: the locks may be switched off again
    assert result.invalid == []
    assert names(result) == ["locks", "Locksmith"]
    assert PlayerYamls.locks_slot?("LOCKS")
  end

  test "a slot named Lockageddon is the locks' slot's too, in any case" do
    assert PlayerYamls.locks_slot?("Lockageddon")
    assert PlayerYamls.locks_slot?("LOCKAGEDDON")
    refute PlayerYamls.locks_slot?("Lockageddon2")
    small = PlayerYamls.inspect_files([named("l", "lockageddon")], true)
    assert problems(small) == [{"l.yaml", :yaml_locks_slot}]
  end

  test "a YAML that could roll a lock game in any form is refused" do
    trigger = "  - option_name: game\n    option_result: APQuest\n    options:\n      \"\":\n        game: "
    linked = "  - name: switch\n    percentage: 50\n    options:\n      \"\":\n        game:\n          "

    for lock_game <- ["Lockageddon", "World Locks"] do
      result =
        PlayerYamls.inspect_files([
          yaml("plain.yaml", "name: P1\ngame: #{lock_game}"),
          # A weighted game, whatever the weight (0 too), and its case
          yaml("weighted.yaml", "name: P2\ngame:\n  #{lock_game}: 1\n  A Link to the Past: 0\n"),
          yaml("zero.yaml", "name: P3\ngame:\n  APQuest: 1\n  #{lock_game}: 0\n"),
          yaml("case.yaml", "name: P4\ngame: #{String.upcase(lock_game)}"),
          yaml("list.yaml", "name: P5\ngame: [APQuest, #{lock_game}]"),
          yaml("tagged.yaml", "name: P6\ngame: !!str #{lock_game}"),
          # A trigger or a linked option can set the root's game
          yaml("trigger.yaml", "name: P7\ngame: APQuest\ntriggers:\n#{trigger}#{lock_game}\n"),
          yaml("linked.yaml", "name: P8\ngame: APQuest\nlinked_options:\n#{linked}#{lock_game}: 1\n"),
          # Its own game's options may name it as a value: not a way to become it
          yaml("fine.yaml", "name: P9\ngame: APQuest\nAPQuest:\n  note: #{lock_game}\n")
        ])

      refused = ~w[plain weighted zero case list tagged trigger linked]
      assert problems(result) == for(file <- refused, do: {"#{file}.yaml", :yaml_world_locks})
      assert names(result) == ["P9"]
    end
  end

  test "broken files, missing names, duplicates and World Locks YAMLs are problems" do
    result =
      PlayerYamls.inspect_files([
        yaml("broken.yaml", "name: [unclosed"),
        yaml("noname.yaml", "game: APQuest"),
        named("a", "Same"),
        named("b", "same"),
        yaml("locks.yaml", "name: Locks\ngame: World Locks"),
        yaml("empty.yaml", "  \n"),
        yaml("notes.txt", "name: Txt\ngame: APQuest"),
        # One good document doesn't save the file
        yaml("half.yaml", "name: Good\ngame: APQuest\n---\njust text")
      ])

    texts = Enum.map_join(result.problems, "\n", &Refusals.english/1)
    assert {"notes.txt", :yaml_file} in problems(result)
    assert texts =~ "notes.txt: not a .yaml or .yml file"

    assert Enum.sort(result.invalid) ==
             Enum.sort(["broken.yaml", "noname.yaml", "locks.yaml", "empty.yaml", "notes.txt", "half.yaml"])

    # Duplicate names are a problem, but the files themselves are player YAMLs
    assert names(result) == ["Same", "same"]
    assert texts =~ "broken.yaml: not a player YAML"
    assert texts =~ "noname.yaml: no name"
    assert texts =~ "2 slots are called Same"
    assert texts =~ "World Locks"
    assert texts =~ "empty.yaml: empty"
    assert Enum.any?(result.problems, &(&1.problem == :yaml_duplicate and &1.args["n"] == "2"))
  end

  test "a session takes only so many files and slots" do
    files = for n <- 1..(PlayerYamls.max_files() + 1), do: named("p#{n}", "P#{n}")
    # Too many files aren't even read
    result = PlayerYamls.inspect_files(files)
    assert Enum.map(result.problems, & &1.problem) == [:too_many_yamls]
    assert result.worlds == []
    assert PlayerYamls.inspect_files(tl(files)).problems == []

    # Few files, many slots in them
    documents = Enum.map_join(1..(PlayerYamls.max_slots() + 1), "---\n", &"name: S#{&1}\ngame: APQuest\n")
    slots = PlayerYamls.inspect_files([yaml("all.yaml", documents)])
    assert Enum.map(slots.problems, & &1.problem) == [:too_many_slots]
  end

  test "the games a release lacks, each game of a weighted one on its own" do
    worlds = [
      %{file_name: "a.yaml", name: "A", game: "APQuest / DLCQuest"},
      %{file_name: "b.yaml", name: "B", game: "DLCQuest"}
    ]

    assert PlayerYamls.missing_games(worlds, ["APQuest"]) == ["DLCQuest"]
    assert PlayerYamls.missing_games(worlds, ["APQuest", "DLCQuest"]) == []
  end
end
