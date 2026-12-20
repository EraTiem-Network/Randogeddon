defmodule Randogeddon.Gateway.GenerationTest do
  # What a generation is made of, without running it (GeneratorTest.kt's and GeneratorSettingsTest.kt's pure cases)
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Models.GenerateRequest
  alias Randogeddon.Core.Models.GenerationProgress
  alias Randogeddon.Gateway.Generation

  defp request(fields \\ []), do: struct!(GenerateRequest, [yamls: [], ap_version: "0.6.8"] ++ fields)

  test "Generate.py's lines tell its stage and about how far it is" do
    assert Generation.progress("[INFO] Creating MultiWorld.") == %GenerationProgress{stage: "CREATING", percent: 5}
    assert Generation.progress("Filling the multiworld with 742 items.").stage == "FILLING"

    assert Generation.progress("Current fill step (Progression) at 1000/2000 items placed.") ==
             %GenerationProgress{stage: "FILLING", percent: 40}

    assert Generation.progress("Balancing multiworld progression for 6 Players.").stage == "BALANCING"
    assert Generation.progress("Generating output files (1/2).") == %GenerationProgress{stage: "OUTPUT", percent: 62}
    # The playthrough says nothing on its way: it gets the bar's last third
    assert Generation.progress("Calculating playthrough.") == %GenerationProgress{stage: "PLAYTHROUGH", percent: 66}
    assert Generation.progress("Done. Enjoy. Total Time: 12.3") == %GenerationProgress{stage: "DONE", percent: 100}
    assert Generation.progress(" Hollow Knight : v0.6.8 | Items: 300") == nil
    # A player's YAML can put any text into a line (an option's name Generate.py repeats): no exception, no stage
    assert Generation.progress("Current fill step (x) at 99999999999999999999999/1 items placed") == nil

    assert Generation.progress("Current fill step (x) at 99999999999/1 items placed") ==
             %GenerationProgress{stage: "FILLING", percent: 50}
  end

  test "the settings become Generate.py's arguments, the plando modules always said" do
    assert Generation.arguments(request()) == ["--plando", "bosses, connections, texts"]
    # None: said too, or Generate.py would take its own default
    assert Generation.arguments(request(plando: [])) == ["--plando", ""]

    assert Generation.arguments(request(plando: ["items", "bosses"], skip_balancing: true)) ==
             ["--plando", "bosses, items", "--skip_prog_balancing"]
  end

  test "Lockageddon's YAML carries every setting, names as JSON strings" do
    yaml =
      Generation.lockageddon_yaml(
        request(
          locked: ["Al\"ice", "Bö\\b"],
          early_keys: true,
          sync_locks: [["Carol", "Dä: ve"], ["Eve", "Fay"]],
          keys: %{min: 1, max: 3},
          keys_per_slot: %{"Bö\\b" => %{min: 2, max: 2}, "Carol" => %{min: 1, max: 2}}
        )
      )

    assert yaml == ~S"""
           name: Lockageddon
           game: Lockageddon
           Lockageddon:
             locked_worlds: ["Al\"ice", "Bö\\b"]
             sync_locks: [["Carol", "Dä: ve"], ["Eve", "Fay"]]
             keys_min: 1
             keys_max: 3
             keys_per_slot:
               "Bö\\b": "2"
               "Carol": "1-2"
             early_keys: true
             progression_balancing: 50
             accessibility: full
           """

    set = Generation.lockageddon_yaml(request(progression_balancing: 0, accessibility: "minimal"))
    assert set =~ "  progression_balancing: 0\n  accessibility: minimal\n"
    # Only SyncLocks: the locked list is empty but the request still has locks
    only = request(sync_locks: [["A", "B"]])
    assert Generation.locks?(only)
    refute Generation.locks?(request())
    assert Generation.lockageddon_yaml(only) =~ "locked_worlds: []"
    assert Generation.lockageddon_yaml(only) =~ "keys_per_slot: {}"
  end

  test "the YAMLs' file names are made safe and numbered" do
    assert Generation.file_name("../Alice HK.yaml", 0) == "000-Alice_HK.yaml"
    assert Generation.file_name("../evil.yml", 1) == "001-evil.yaml"
    assert Generation.file_name("", 12) == "012-player.yaml"
  end

  test "a killed Generate.py gets a hint, any other end none" do
    assert Generation.killed_hint(137) =~ "GENERATIONS_AT_ONCE"
    assert Generation.killed_hint(1) == ""
  end

  test "the games a failed generation may blame, the likeliest first" do
    release = %{
      version: "0.6.8",
      games: [
        %{game: "Hollow Knight", apworld: nil, module: "worlds.hk"},
        %{game: "Celeste 64", apworld: "celeste64.apworld", module: "worlds.celeste64"}
      ],
      error: nil
    }

    files = [%{file: "celeste64.apworld", release: "0.6.8", from: "0.6.2"}]
    log = ["Hollow Knight : v1", "Traceback (most recent call last):", ~s(  File "worlds/hk/__init__.py"), "boom"]
    suspects = Generation.suspects(["Hollow Knight", "Celeste", "Celeste 64"], log, release, files)

    assert Enum.map(suspects, &{&1.game, &1.reason}) == [
             {"Celeste", "Archipelago 0.6.8 has no APWorld for it"},
             {"Hollow Knight", "named in the error"},
             {"Celeste 64", "its APWorld is from Archipelago 0.6.2, untested here"}
           ]

    # A release whose games can't be listed blames none for not being there
    assert Generation.suspects(["Celeste"], log, %{release | games: [], error: "no list"}, []) == []
  end
end
