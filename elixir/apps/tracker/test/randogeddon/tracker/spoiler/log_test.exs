defmodule Randogeddon.Tracker.Spoiler.LogTest do
  # The parser, the pages and the search, against the start of a real spoiler log of the demo
  # (Archipelago 0.6.8, shortened: test/support/spoiler-sample.txt); how a list is filtered and paged, and a big seed's
  # log
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Spoiler.Lines
  alias Randogeddon.Tracker.Spoiler.Log
  alias Randogeddon.Tracker.Spoiler.Paths
  alias Randogeddon.Tracker.Spoiler.Paths.PathEntry
  alias Randogeddon.Tracker.Spoiler.Placements
  alias Randogeddon.Tracker.Spoiler.Placements.Placement
  alias Randogeddon.Tracker.Spoiler.Playthrough
  alias Randogeddon.Tracker.Spoiler.Playthrough.Sphere
  alias Randogeddon.Tracker.State.IdSet

  @sample File.read!(Path.expand("../../../support/spoiler-sample.txt", __DIR__))

  # How long each step with the big log may take, on a slow machine too
  @limit_ms 5_000

  defp read(text, part), do: "1" |> Log.new(text) |> Log.work_out(part)
  defp text(lines), do: Enum.join(lines, "\n")

  defp placement(location, finder, item, receiver),
    do: %Placement{location: location, finder: finder, item: item, receiver: receiver}

  defp entries(playthrough), do: Enum.map(playthrough.spheres, & &1.entries)
  defp numbers(playthrough), do: Enum.map(playthrough.spheres, & &1.number)

  test "the text by its lines, ended by CR LF, LF or CR" do
    lines = Lines.new("a\r\n\nb\rc\n")
    assert lines.count == 5
    assert Lines.slice(lines, 0, 10) == ["a", "", "b", "c", ""]
    assert Lines.slice(lines, 2, 2) == ["b", "c"]
    assert Lines.slice(lines, 9, 2) == []
    assert Lines.line(Lines.new(""), 0) == ""
    # Bytes that are no text don't fail it
    assert Lines.line(Lines.new(<<"a", 0xFF, "b">>), 0) == "a\uFFFDb"
  end

  test "the playthrough is read sphere by sphere" do
    playthrough = read(@sample, :playthrough)
    assert numbers(playthrough) == [0, 1, 2]
    [start, first, second] = entries(playthrough)
    # Sphere 0 is what everyone starts with: no location
    assert hd(start) == "Air Dash (Alice-Celeste)"
    assert length(first) == 4
    assert Enum.at(first, 2) == "Lifeblood_Cocoon-King's_Pass (Alice-HK): World Key 3 (Locks)"
    # A location name with a colon stays whole
    assert Enum.at(second, 3) == "Lake Desolation: Kitty Boss (Bob-Timespinner): Strawberry (Alice-Celeste)"
    assert playthrough.lines == length(String.split(@sample, "\n"))
    refute @sample =~ "\r"
  end

  test "a playthrough that couldn't be reduced says so, by the log's last line" do
    refute read(@sample, :playthrough).unreduced
    unreduced = read(String.trim_trailing(@sample) <> "\n\n" <> Playthrough.not_reduced() <> "\n", :playthrough)
    assert unreduced.unreduced
    assert numbers(unreduced) == [0, 1, 2]
  end

  test "the slots are named by their numbers, with their games" do
    # As Archipelago 0.6.8 writes the options part (shortened)
    text =
      "Archipelago Version 0.6.8  -  Seed: 1\n\nPlayers:                         3\n\n" <>
        "Player 1: Dave-Timespinner\nGame:                            Timespinner\n" <>
        "Start With Jewelry Box:          Yes\n\n" <>
        "Player 2: Erin Super Metroid\nGame:                            Super Metroid\n\n" <>
        "Player 3: Locks\nGame:                            World Locks\n\nLocations:\n\n" <>
        "Player 9: Nobody (Alice-HK): Mantis Claw (Alice-HK)\n"

    assert read(text, :slots) == [
             %{number: 1, name: "Dave-Timespinner", game: "Timespinner"},
             %{number: 2, name: "Erin Super Metroid", game: "Super Metroid"},
             %{number: 3, name: "Locks", game: "World Locks"}
           ]
  end

  test "what worlds write of their own is shown, wherever it stands" do
    text =
      text([
        "Archipelago Version 0.6.8  -  Seed: 1",
        "",
        "Players:                         2",
        "",
        "Player 1: Ada",
        "Game:                            TUNIC",
        "A line of its world's",
        "",
        "Prices:",
        "",
        "Sword: 5",
        "",
        "Locations:",
        "",
        "Lake (Ada): Sword (Ben)",
        "",
        "Playthrough:",
        "",
        "0: {",
        "  Sword (Ada)",
        "}",
        "",
        "Unreachable Progression Items:",
        "",
        "Key (Ada): Cave (Ben)",
        "",
        "Paths:",
        "",
        "Lake (Ada)",
        "        Menu",
        "",
        "Bosses:",
        "Dragon -> Knight",
        "",
        Playthrough.not_reduced()
      ])

    assert %{slots: [%{options: [{"A line of its world's", ""}]}], sections: sections} = read(text, :settings)

    assert Enum.map(sections, &{&1.title, &1.lines}) == [
             {"Prices", ["Sword: 5"]},
             {"Unreachable Progression Items", ["Key (Ada): Cave (Ben)"]},
             {"Bosses", ["Dragon -> Knight"]}
           ]

    assert read(@sample, :settings).sections == []
  end

  test "the section after the playthrough ends it" do
    text = "Playthrough:\n\n0: {\n  A (X)\n}\n1: {\n  L (X): I (Y)\n}\n\nPaths:\n\n  I (Y): [...]\n"
    playthrough = read(text, :playthrough)
    assert entries(playthrough) == [["A (X)"], ["L (X): I (Y)"]]
    # Where the paths start: their part of the log has a tab of its own
    assert playthrough.paths_from == 9
    assert read("Playthrough:\n\n0: {\n  A (X)\n}\n", :playthrough).paths_from == nil
  end

  test "the settings are the seed's, each slot's options, and what worlds wrote besides" do
    settings =
      [
        "\uFEFFArchipelago Version 0.6.8  -  Seed: 1",
        "",
        "Filling Algorithm:               balanced",
        "Players:                         2",
        "",
        "Player 1: Dave-Timespinner",
        "Game:                            Timespinner",
        "Death Link:                      No",
        "Excluded Locations:              ",
        "",
        "Player 2: Erin-HK",
        "Game:                            Hollow Knight",
        "",
        "",
        "Shop Prices:",
        "Erin-HK",
        "",
        "Sly_1 (Erin-HK): King's_Idol (Erin-HK) costing 3 Geo",
        "",
        "Locations:",
        "",
        "L (Erin-HK): I (Erin-HK)"
      ]
      |> text()
      |> read(:settings)

    assert settings.general == [{"Filling Algorithm", "balanced"}, {"Players", "2"}]
    [dave, erin] = settings.slots
    assert {dave.name, dave.game} == {"Dave-Timespinner", "Timespinner"}
    assert {erin.name, erin.game, erin.options} == {"Erin-HK", "Hollow Knight", []}
    # An option without a value is one still (it is padded behind its colon), not a heading
    assert dave.options == [{"Death Link", "No"}, {"Excluded Locations", ""}]
    lines = ["Erin-HK", "", "Sly_1 (Erin-HK): King's_Idol (Erin-HK) costing 3 Geo"]
    assert settings.sections == [%{title: "Shop Prices", lines: lines, more: false}]
  end

  test "the paths are each location's regions from the start" do
    lines = [
      "Player 1: Bob (2)",
      "Game:   G",
      "",
      "Player 2: X",
      "Game:   G",
      "",
      "Playthrough:",
      "",
      "0: {",
      "  A (X)",
      "}",
      "",
      "Paths:",
      "",
      "Castle Basement: Just an egg (Bob (2))",
      "        Menu -> Tutorial",
      "   =>   Tutorial -> Start Game",
      "   =>   Lake desolation -> Lake desolation -> Lower lake desolation",
      "   =>   Lower lake desolation",
      "Start (X)",
      "        Menu",
      "",
      Playthrough.not_reduced()
    ]

    paths = lines |> text() |> read(:paths)
    regions = ["Menu", "Tutorial", "Lake desolation", "Lower lake desolation"]

    assert [castle, start] = Paths.to_list(paths)
    assert castle == %PathEntry{location: "Castle Basement: Just an egg", slot: "Bob (2)", regions: regions}
    assert start == %PathEntry{location: "Start", slot: "X", regions: ["Menu"]}
    assert Paths.to_list(read("Playthrough:\n\n0: {\n  A (X)\n}\n", :paths)) == []

    # A page of them: a slot's, the ones with a region or a location that contains the question
    assert Paths.page(paths, "X", "", 0, 200) == {1, 0, [start]}
    assert Paths.page(paths, nil, "TUTORIAL", 0, 200) == {1, 0, [castle]}
    assert Paths.page(paths, nil, "", 1, 1) == {2, 1, [start]}
    assert Paths.page(paths, "Nobody", "", 0, 200) == {0, 0, []}
  end

  test "without a playthrough only the text is there" do
    playthrough = read("Archipelago Version 0.6.8\n\nLocations:\n\n  L (X): I (Y)\n", :playthrough)
    assert playthrough.spheres == []
    assert playthrough.paths_from == nil
    assert playthrough.lines == 6
  end

  test "the placements are read, with the seed's slots telling the names apart" do
    text =
      text([
        "Locations:",
        "",
        "Crossroads (Bob-SM64): Mantis Claw (Alice-HK)",
        "Chest (1F) (Alice-HK): Power Star (Bob-SM64)",
        "Lake (Alice-HK): Geo (Alice-HK)",
        "",
        "Playthrough:",
        ""
      ])

    crossroads = placement("Crossroads", "Bob-SM64", "Mantis Claw", "Alice-HK")
    chest = placement("Chest (1F)", "Alice-HK", "Power Star", "Bob-SM64")
    lake = placement("Lake", "Alice-HK", "Geo", "Alice-HK")

    placements = read(text, {:placements, ["Alice-HK", "Bob-SM64"]})
    assert Placements.to_list(placements) == [crossroads, chest, lake]
    assert Placements.count(placements) == 3
    assert Placements.received_by(placements, "Alice-HK") == [crossroads, lake]
    assert Placements.received_by(placements, "Nobody") == []

    # A spoiler log without placements
    assert Placements.to_list(read("Playthrough:\n", {:placements, ["Alice-HK"]})) == []
    # Told apart by other slots
    assert Placements.to_list(read(text, {:placements, ["Alice-HK"]})) == [lake]

    # A page of them: what a slot finds or gets, what contains the question in one of the four names
    assert Placements.page(placements, "Bob-SM64", "", 0, 200) == {2, 0, [crossroads, chest]}
    assert Placements.page(placements, nil, "power st", 0, 200) == {1, 0, [chest]}
    assert Placements.page(placements, nil, "sm64", 0, 200) == {2, 0, [crossroads, chest]}
    assert Placements.page(placements, "Alice-HK", "(1f", 0, 200) == {1, 0, [chest]}
    assert Placements.page(placements, nil, "", 1, 1) == {3, 1, [chest]}
    assert Placements.page(placements, nil, "", 99, 5) == {3, 3, []}
    assert Placements.page(placements, "Nobody", "", 0, 200) == {0, 0, []}
  end

  test "the playthrough's checked steps are marked" do
    steps = [
      "Chest (1F) (Alice-HK): Star (Bob-SM64)",
      "Crossroads (Bob-SM64): Claw (Alice-HK)",
      "Far (Eve-Celeste): Key (Bob-SM64)"
    ]

    spheres = [%Sphere{number: 0, entries: ["Sword (Alice-HK)"]}, %Sphere{number: 1, entries: steps}]
    playthrough = %Playthrough{seed: "1", spheres: spheres}
    checked = fn known -> Enum.map(Playthrough.mark_checked(playthrough, known).spheres, & &1.checked) end

    # Chest (1F) is checked; Crossroads isn't; Eve-Celeste isn't known
    known = %{"Alice-HK" => IdSet.new(["Chest (1F)", "Lake"]), "Bob-SM64" => IdSet.new()}
    assert checked.(known) == [[false], [true, false, false]]
    # A new session, before the tracker has read its slots: nothing is checked
    assert checked.(%{}) == [[false], [false, false, false]]
    assert checked.(%{"Alice-HK" => IdSet.new()}) == [[false], [false, false, false]]
  end

  test "the log is read by pages and searched by line" do
    line = fn n -> "line #{n}" <> if(rem(n, 100) == 7, do: " Master Sword", else: "") end
    log = Log.new("1", Enum.map_join(0..999, "\n", line))
    assert Log.work_out(log, :playthrough).lines == 1000

    page = Log.page(log, 300, 50)
    assert {page.from, page.total, length(page.lines), hd(page.lines)} == {300, 1000, 50, "line 300"}
    # Never more than the most, never past the end
    assert length(Log.page(log, 0, 100_000).lines) == Log.max_lines()
    assert Log.page(log, 999, 50).lines == ["line 999"]
    assert Log.page(log, 5000, 50).lines == []
    assert Log.page(log, -5, 0) == %{from: 0, total: 1000, lines: ["line 0"]}

    # Any case; the lines' numbers
    assert Log.search(log, "master sw") == %{lines: Enum.to_list(7..907//100), more: false}
    many = Log.search(log, "line")
    assert {length(many.lines), many.more} == {Log.max_finds(), true}
    # The question is text, no pattern
    assert Log.search(log, "lin.").lines == []
    assert Log.search(log, "(").lines == []
  end

  test "a log of 300,000 lines is read, paged and searched in time" do
    log = within(fn -> Log.new("1", big_log()) end)
    assert log.lines.count > 300_000

    placements = within(fn -> Log.work_out(log, :placements) end)
    assert Placements.count(placements) == 200_000
    paths = within(fn -> Log.work_out(log, :paths) end)
    assert {20_000, 19_999, [path]} = within(fn -> Paths.page(paths, nil, "", 19_999, 5) end)
    assert path == %PathEntry{location: "Place 20000 (1F)", slot: "Slot 1", regions: ["Menu", "Field"]}
    playthrough = within(fn -> Log.work_out(log, :playthrough) end)
    assert length(playthrough.spheres) == 20
    assert length(within(fn -> Log.work_out(log, :slots) end)) == 50
    assert length(within(fn -> Log.work_out(log, :settings) end).slots) == 50

    # The last page, a slot's with a question, what no line has: a pass over all of it
    assert {200_000, 199_900, last} = within(fn -> Placements.page(placements, nil, "", 199_900, 200) end)
    assert List.last(last).location == "Place 200000 (1F)"
    assert {4, 0, _found} = within(fn -> Placements.page(placements, "Slot 7", "place 1234", 0, 200) end)
    assert length(within(fn -> Placements.received_by(placements, "Slot 8") end)) == 4_000
    assert length(within(fn -> Log.page(log, 299_000, 400) end).lines) == 400
    assert within(fn -> Log.search(log, "nowhere to be found") end) == %{lines: [], more: false}
  end

  defp within(step) do
    {us, result} = :timer.tc(step)
    assert us < @limit_ms * 1_000, "took #{div(us, 1_000)} ms"
    result
  end

  # 50 slots, 200,000 placements, 20 spheres of 2,000 steps, 20,000 paths
  defp big_log do
    slot = fn n -> "Slot #{rem(n, 50) + 1}" end
    slots = for n <- 1..50, do: ["Player #{n}: Slot #{n}\nGame:                            Game #{n}\n\n"]

    placements =
      for n <- 1..200_000, do: ["Place #{n} (1F) (", slot.(n), "): Item #{rem(n, 90)} (", slot.(n + 1), ")\n"]

    spheres = for sphere <- 1..20, do: ["#{sphere}: {\n", steps(sphere, slot), "}\n"]
    paths = for n <- 1..20_000, do: ["Place #{n} (1F) (", slot.(n), ")\n        Menu -> Gate\n   =>   Field\n"]

    IO.iodata_to_binary([
      "Archipelago Version 0.6.8  -  Seed: 1\n\nPlayers:                         50\n\n",
      slots,
      "Locations:\n\n",
      placements,
      "\nPlaythrough:\n\n",
      spheres,
      "\nPaths:\n\n",
      paths
    ])
  end

  defp steps(sphere, slot) do
    for n <- 1..2_000, do: ["  Place #{sphere * n} (1F) (", slot.(sphere * n), "): Item #{n} (Slot 1)\n"]
  end
end
