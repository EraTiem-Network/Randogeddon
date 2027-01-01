defmodule Randogeddon.Tracker.Sessions.SlotFormTest do
  # A slot's form as the player YAML it stands for
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Sessions.PlayerYamls
  alias Randogeddon.Tracker.Sessions.SlotForm
  alias Randogeddon.Tracker.Sessions.YamlText

  defp yaml(name, game, options), do: SlotForm.yaml(%SlotForm{name: name, game: game, options: options})

  test "every kind of value is written as YAML has it" do
    options = %{
      "goal" => "the_storm",
      "flowers" => 12,
      "friendly_bees" => true,
      "start_tools" => ["Lamp", "Spade: old"],
      "start_inventory" => %{"Lamp" => 2, "Axe" => 1}
    }

    assert yaml("Ann", "Meadow Quest", options) == """
           name: "Ann"
           game: "Meadow Quest"
           "Meadow Quest":
             "flowers": 12
             "friendly_bees": true
             "goal": "the_storm"
             "start_inventory": {"Axe": 1, "Lamp": 2}
             "start_tools": ["Lamp", "Spade: old"]
           """
  end

  test "all defaults are a game without options" do
    assert yaml("Ann", "Celeste", %{}) == "name: \"Ann\"\ngame: \"Celeste\"\n\"Celeste\": {}\n"
  end

  test "no text breaks out of its quotes, and the slot is read back" do
    for name <- ["a\"b", "x: y", "# no", "ä\\n", "- 1"] do
      yaml = yaml(name, "Celeste", %{"text" => "line\nbreak \u2028 \u0085 \" '", "goal: x" => "y"})
      assert {:ok, {:map, _entries}} = YamlText.read(yaml)
      assert %{problems: [], worlds: [world]} = PlayerYamls.inspect_files([%{file_name: "a.yaml", content: yaml}])
      assert {world.name, world.game} == {name, "Celeste"}
    end
  end

  test "only what an option can be is taken" do
    form = &SlotForm.from_object(%{"name" => "Ann", "game" => "Celeste", "options" => &1})
    assert {:ok, %SlotForm{options: %{"a" => [1, "b"]}}} = form.(%{"a" => [1, "b"]})
    for bad <- [%{"a" => nil}, %{"a" => [[1]]}, %{"a" => %{"b" => []}}, []], do: assert({:error, _why} = form.(bad))
  end
end
