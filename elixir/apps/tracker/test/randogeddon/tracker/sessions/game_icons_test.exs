defmodule Randogeddon.Tracker.Sessions.GameIconsTest do
  # The games' icons in a real PostgreSQL (without TEST_DATABASE_URL left out), with pictures made by hand: what is
  # taken, replaced and removed
  use ExUnit.Case, async: false

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Models.GameIcon
  alias Randogeddon.Core.Models.GameIconUpload
  alias Randogeddon.Core.Stores.GameIcons, as: Store
  alias Randogeddon.Core.TestImages
  alias Randogeddon.Tracker.Sessions.GameIcons
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database
  @moduletag :capture_log

  setup_all do: SessionHarness.start_database("tracker_game_icons")

  setup do
    _ = Database.transaction(fn -> Database.rows("DELETE FROM game_icons") end)
    :ok
  end

  defp upload(game, bytes), do: GameIcons.upload(%GameIconUpload{game: game, base64: Base.encode64(bytes)})

  test "PNG, JPEG, GIF and WebP are taken, each found by its hash" do
    pictures = [
      {"Hollow Knight", TestImages.png(64, 48)},
      {"celeste", TestImages.jpeg(32, 32)},
      {"Terraria", TestImages.gif(16, 20)},
      {"Ori", TestImages.webp(100, 50)}
    ]

    for {game, bytes} <- pictures do
      result = upload(game, bytes)
      assert result.error == nil, game
      icon = Enum.find(result.icons, &(&1.game == game))
      assert icon.file =~ ~r/^[0-9a-f]{32}\.(png|jpg|gif|webp)$/
      assert {icon.hash, icon.size} == {hd(String.split(icon.file, ".")), byte_size(bytes)}
      assert Store.image(icon.hash) == %{bytes: bytes, type: icon.type, hash: icon.hash}
    end

    listed = Store.all()
    assert Enum.map(listed, & &1.game) == ["celeste", "Hollow Knight", "Ori", "Terraria"]
    assert Enum.map(listed, & &1.type) == ["image/jpeg", "image/png", "image/webp", "image/gif"]
    assert {Enum.at(listed, 1).width, Enum.at(listed, 1).height} == {64, 48}
    assert_in_delta Enum.at(listed, 1).uploaded_at, System.os_time(:millisecond), 60_000
  end

  test "what isn't an image, or not a whole one, or too large or small, isn't taken" do
    svg = ~s{<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>}
    png = TestImages.png(32, 32)
    jpeg = TestImages.jpeg(32, 32)
    gif = TestImages.gif(32, 32)

    refused = %{
      "an SVG" => svg,
      "HTML" => "<html><script>alert(1)</script></html>",
      "a PNG's signature before HTML" => binary_part(png, 0, 16) <> "<script>alert(1)</script>",
      "a PNG cut off" => binary_part(png, 0, byte_size(png) - 5),
      "a PNG with a script after its end" => png <> "<script>alert(1)</script>",
      "a JPEG cut off" => binary_part(jpeg, 0, byte_size(jpeg) - 2),
      "a GIF cut off" => binary_part(gif, 0, byte_size(gif) - 1),
      "a WebP with more than its RIFF size" => TestImages.webp(32, 32, 3),
      "too small" => TestImages.png(15, 64),
      "too large" => TestImages.webp(2049, 100),
      "too large the other way" => TestImages.gif(16, 2049),
      "nothing" => ""
    }

    for {what, bytes} <- refused do
      result = upload("Celeste", bytes)
      assert result.error != nil, what
      assert result.icons == [], what
    end

    assert upload("Celeste", :binary.copy(<<0>>, GameIcon.max_bytes() + 1)).error == "It is larger than 4 MB"
    assert GameIcons.upload(%GameIconUpload{game: "Celeste", base64: "%%%"}).error == "It is not base64"
    # The largest edges are taken
    assert upload("Celeste", TestImages.webp(2048, 16)).error == nil
  end

  test "a game's name must be one" do
    png = TestImages.png(16, 16)
    assert upload("  ", png).error == "Name the game"
    assert upload(String.duplicate("A", 201), png).error != nil
    assert upload("Bad\nName", png).error != nil
    assert [%{game: "Spaced"}] = upload("  Spaced ", png).icons
  end

  test "a new icon replaces a game's, its old picture is gone unless another game has the same" do
    [first] = upload("Celeste", TestImages.png(32, 32)).icons
    [second] = upload("Celeste", TestImages.png(40, 40)).icons
    assert {second.width, Store.image(first.hash)} == {40, nil}
    upload("Celeste Classic", TestImages.png(40, 40))
    assert Store.remove("Celeste")
    assert Store.image(second.hash) != nil
    assert Store.remove("Celeste Classic")
    assert Store.image(second.hash) == nil
    refute Store.remove("Celeste")
  end

  test "an icon's ends: what follows a PNG's IEND, or a chunk longer than the file, isn't whole" do
    png = TestImages.png(16, 16)
    assert GameIcons.complete?(png, "image/png")
    <<head::binary-size(8), _length::32, rest::binary>> = png
    refute GameIcons.complete?(head <> <<0xFFFF_FFFF::32>> <> rest, "image/png")
    refute GameIcons.complete?(png, "image/svg+xml")
  end
end
