defmodule Randogeddon.Gateway.PackSpritesTest do
  # pack_sprites.py's answer as the gateway takes it (PackSpritesTest.kt; the script has its own tests:
  # archipelago/tests)
  use ExUnit.Case, async: true

  import Randogeddon.Gateway.PackFiles

  alias Randogeddon.Gateway.PackSprites

  @keys MapSet.new(["images/a.png", "images/b.png", "images/c.png", "images/d.png"])

  defp sprite(sheet, x, y, width, height, full_width, full_height) do
    %{sheet: sheet, x: x, y: y, width: width, height: height, full_width: full_width, full_height: full_height}
  end

  test "sprites are taken where they lie within a sheet taken, the sheets numbered anew" do
    answer = """
    {"sheets": [{"file": "sheet-0.png", "width": 64, "height": 64}, {"file": "sheet-1.png"}, {"file": "sheet-2.png"}],
     "sprites": {
       "images/a.png": {"sheet": 0, "x": 0, "y": 0, "width": 32, "height": 16, "fullWidth": 300, "fullHeight": 150},
       "images/b.png": {"sheet": 1, "x": 0, "y": 0, "width": 8, "height": 8, "fullWidth": 8, "fullHeight": 8},
       "images/c.png": {"sheet": 2, "x": 4, "y": 4, "width": 8, "height": 8, "fullWidth": 8, "fullHeight": 8},
       "images/d.png": {"sheet": 0, "x": 40, "y": 0, "width": 32, "height": 8, "fullWidth": 32, "fullHeight": 8},
       "elsewhere.png": {"sheet": 0, "x": 0, "y": 0, "width": 8, "height": 8, "fullWidth": 8, "fullHeight": 8}
     },
     "notes": ["images/e.png: not taken (UnidentifiedImageError)"]}
    """

    # Sheet 1 is no PNG: what lies on it goes, and sheet 2 becomes the second
    files = [png(64, 64), "no png", png(16, 16)]
    assert {:ok, sheets} = PackSprites.sprites_of(answer, @keys, &Enum.at(files, &1))
    assert Enum.map(sheets.sheets, &{&1.width, &1.height}) == [{64, 64}, {16, 16}]

    assert sheets.sprites == %{
             "images/a.png" => sprite(0, 0, 0, 32, 16, 300, 150),
             "images/c.png" => sprite(1, 4, 4, 8, 8, 8, 8)
           }

    # d reaches out of its sheet (40 + 32 > 64), b lies on the sheet not taken
    assert Enum.any?(sheets.notes, &(&1 =~ "2 images' places")), inspect(sheets.notes)
    assert Enum.any?(sheets.notes, &(&1 =~ "UnidentifiedImageError")), inspect(sheets.notes)
  end

  test "an answer that doesn't parse is an error, numbers of the wrong kind and sheets too large are refused" do
    assert {:error, "pack_sprites.py's answer doesn't parse"} =
             PackSprites.sprites_of("not json", @keys, fn _ -> nil end)

    notes = Enum.map_join(1..30, ",", &~s("note #{&1}"))

    answer = """
    {"sheets": [{"file": "sheet-0.png"}, {"file": "sheet-1.png"}],
     "sprites": {
       "images/a.png": {"sheet": 0, "x": "0", "y": 0, "width": 8, "height": 8, "fullWidth": 8, "fullHeight": 8},
       "images/b.png": {"sheet": 0, "x": -1, "y": 0, "width": 8, "height": 8, "fullWidth": 8, "fullHeight": 8},
       "images/c.png": {"sheet": 1, "x": 0, "y": 0, "width": 8, "height": 8, "fullWidth": 8, "fullHeight": 8},
       "images/d.png": {"sheet": 0, "x": 0, "y": 0, "width": 8, "height": 8, "fullWidth": 0, "fullHeight": 8}
     },
     "notes": [#{notes}]}
    """

    files = [png(16, 16), png(4096, 16)]
    assert {:ok, sheets} = PackSprites.sprites_of(answer, @keys, &Enum.at(files, &1))
    assert sheets.sprites == %{}
    # No sprite on it: no sheet either
    assert sheets.sheets == []
    assert length(sheets.notes) == 22
    assert Enum.any?(sheets.notes, &(&1 =~ "10 more")), inspect(sheets.notes)
  end

  @tag :tmp_dir
  test "without an image nothing runs, and without a release no sheets are made", %{tmp_dir: dir} do
    config = %{ap_root: Path.join(dir, "no-release"), python: "python3", user: nil, temp_parent: Path.join(dir, "temp")}
    assert {:ok, %{sheets: [], sprites: %{}, notes: []}} = PackSprites.bake(config, "", [])
    image = %{key: "a.png", member: "a.png", width: 0, height: 0}
    assert {:error, "no Archipelago release is installed"} = PackSprites.bake(config, "", [image])
    assert {:error, "no Archipelago release is given to make them"} = PackSprites.none("", [image])
  end
end
