defmodule Randogeddon.Gateway.GameIconsTest do
  # The games' icons (GameIconsTest.kt), with pictures made by hand (Kotlin's were ImageIO's)
  use ExUnit.Case, async: true

  import Bitwise

  alias Randogeddon.Core.Models.GameIcon
  alias Randogeddon.Core.Models.GameIconRemoval
  alias Randogeddon.Core.Models.GameIconUpload
  alias Randogeddon.Gateway.GameIcons
  alias Randogeddon.Gateway.Test.ApworldFiles

  @moduletag :tmp_dir
  @moduletag :linux
  @moduletag :shared_folder

  setup %{tmp_dir: tmp} do
    dir = Path.join([tmp, "data", "gameicons"])
    icons = start_supervised!({GameIcons, dir: dir, clock: fn -> 1_000 end})
    %{dir: dir, icons: icons}
  end

  defp upload(ctx, game, bytes) do
    {:ok, result} = GameIcons.upload(ctx.icons, %GameIconUpload{game: game, base64: Base.encode64(bytes)})
    result
  end

  defp list!(icons) do
    {:ok, index} = GameIcons.list(icons)
    index.icons
  end

  test "PNG, JPEG, GIF and WebP are taken, each named by its hash", ctx do
    pictures = [
      {"Hollow Knight", ApworldFiles.png(64, 48)},
      {"Celeste", ApworldFiles.jpeg(32, 32)},
      {"Terraria", ApworldFiles.gif(16, 20)},
      {"Ori", ApworldFiles.webp(100, 50)}
    ]

    for {game, bytes} <- pictures do
      result = upload(ctx, game, bytes)
      assert result.error == nil, game
      icon = Enum.find(result.icons, &(&1.game == game))
      assert icon.file =~ ~r/^[0-9a-f]{32}\.(png|jpg|gif|webp)$/
      assert File.read!(Path.join(ctx.dir, icon.file)) == bytes
      assert icon.hash == hd(String.split(icon.file, "."))
    end

    listed = list!(ctx.icons)
    assert Enum.map(listed, & &1.game) == ["Celeste", "Hollow Knight", "Ori", "Terraria"]
    assert Enum.map(listed, & &1.type) == ["image/jpeg", "image/png", "image/webp", "image/gif"]
    assert {Enum.at(listed, 1).width, Enum.at(listed, 1).height} == {64, 48}
    assert Enum.at(listed, 1).uploaded_at == 1_000
  end

  test "what isn't an image, or not a whole one, or too large or small, isn't taken", ctx do
    svg = ~s{<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>}
    png = ApworldFiles.png(32, 32)
    jpeg = ApworldFiles.jpeg(32, 32)
    gif = ApworldFiles.gif(32, 32)

    refused = %{
      "an SVG" => svg,
      "HTML" => "<html><script>alert(1)</script></html>",
      "a PNG's signature before HTML" => binary_part(png, 0, 16) <> "<script>alert(1)</script>",
      "a PNG cut off" => binary_part(png, 0, byte_size(png) - 5),
      "a PNG with a script after its end" => png <> "<script>alert(1)</script>",
      "a JPEG cut off" => binary_part(jpeg, 0, byte_size(jpeg) - 2),
      "a GIF cut off" => binary_part(gif, 0, byte_size(gif) - 1),
      "a WebP with more than its RIFF size" => ApworldFiles.webp(32, 32, 3),
      "too small" => ApworldFiles.png(15, 64),
      "too large" => ApworldFiles.webp(2049, 100),
      "too large the other way" => ApworldFiles.gif(16, 2049),
      "nothing" => ""
    }

    for {what, bytes} <- refused do
      result = upload(ctx, "Celeste", bytes)
      assert result.error != nil, what
      assert result.icons == [], what
    end

    assert upload(ctx, "Celeste", :binary.copy(<<0>>, GameIcon.max_bytes() + 1)).error != nil
    not_base64 = %GameIconUpload{game: "Celeste", base64: "%%%"}
    assert {:ok, %{error: "It is not base64"}} = GameIcons.upload(ctx.icons, not_base64)
    # Nothing was written but the empty index
    assert not File.exists?(ctx.dir) or Enum.all?(File.ls!(ctx.dir), &(&1 == "index.json"))
    # The largest edges are taken
    assert upload(ctx, "Celeste", ApworldFiles.webp(2048, 16)).error == nil
  end

  test "a game's name must be one", ctx do
    png = ApworldFiles.png(16, 16)
    assert upload(ctx, "  ", png).error == "Name the game"
    assert upload(ctx, String.duplicate("A", 201), png).error != nil
    assert upload(ctx, "Bad\nName", png).error != nil
    assert [%{game: "Spaced"}] = upload(ctx, "  Spaced ", png).icons
  end

  test "a new icon replaces a game's, and its old file goes", ctx do
    [first] = upload(ctx, "Celeste", ApworldFiles.png(32, 32)).icons
    [second] = upload(ctx, "Celeste", ApworldFiles.png(40, 40)).icons
    assert first.file != second.file
    refute File.exists?(Path.join(ctx.dir, first.file))
    assert File.exists?(Path.join(ctx.dir, second.file))
    assert second.width == 40
  end

  test "two games may have the same picture, replacing or removing one keeps the other's file", ctx do
    png = ApworldFiles.png(32, 32)
    upload(ctx, "Celeste", png)
    shared = ctx |> upload("Celeste Classic", png) |> Map.fetch!(:icons) |> Enum.find(&(&1.game == "Celeste Classic"))
    upload(ctx, "Celeste", ApworldFiles.gif(32, 32))
    assert File.exists?(Path.join(ctx.dir, shared.file))
    {:ok, _index} = GameIcons.remove(ctx.icons, %GameIconRemoval{game: "Celeste"})
    assert File.exists?(Path.join(ctx.dir, shared.file))
  end

  test "an icon is removed with its file, a game without one can't be", ctx do
    [icon] = upload(ctx, "Celeste", ApworldFiles.png(32, 32)).icons
    assert {:ok, %{icons: []}} = GameIcons.remove(ctx.icons, %GameIconRemoval{game: "Celeste"})
    refute File.exists?(Path.join(ctx.dir, icon.file))
    assert {:error, {:refused, "Celeste has no icon"}} = GameIcons.remove(ctx.icons, %GameIconRemoval{game: "Celeste"})
  end

  test "a missing folder is made at the start, the gateway's own, and is no icons", ctx do
    refute File.exists?(ctx.dir)
    assert GameIcons.prepare(ctx.icons) == nil
    assert File.dir?(ctx.dir)
    assert (File.stat!(ctx.dir).mode &&& 0o777) == 0o750
    assert File.stat!(ctx.dir).uid == File.stat!(Path.dirname(ctx.dir)).uid
    assert list!(ctx.icons) == []
  end

  test "an empty folder, a stray file in it or an index that doesn't read are no icons, and an upload still works",
       ctx do
    File.mkdir_p!(ctx.dir)
    assert list!(ctx.icons) == []
    File.write!(Path.join(ctx.dir, "stray.txt"), "left here")
    File.mkdir!(Path.join(ctx.dir, "a folder"))
    File.write!(Path.join(ctx.dir, "index.json"), "{ not json")
    assert list!(ctx.icons) == []
    assert upload(ctx, "Celeste", ApworldFiles.png(32, 32)).error == nil
    assert Enum.map(list!(ctx.icons), & &1.game) == ["Celeste"]
  end

  test "the icons are there again after a restart", ctx do
    upload(ctx, "Celeste", ApworldFiles.png(32, 32))
    again = start_supervised!({GameIcons, dir: ctx.dir}, id: :again)
    assert GameIcons.prepare(again) == nil
    assert Enum.map(list!(again), & &1.game) == ["Celeste"]
  end

  test "a folder that can't be made is reported at the start and fails the list, not quietly empty", ctx do
    File.mkdir_p!(Path.dirname(ctx.dir))
    File.write!(ctx.dir, "a file where the folder should be")
    assert GameIcons.prepare(ctx.icons) =~ "can't be made"
    assert {:error, {:failed, _why}} = GameIcons.list(ctx.icons)
  end

  test "a folder the gateway can't write is reported at the start", ctx do
    File.mkdir_p!(ctx.dir)
    File.chmod!(ctx.dir, 0o550)

    try do
      # Root writes anyway: nothing to report then
      if File.stat!(ctx.dir).access != :read_write do
        assert GameIcons.prepare(ctx.icons) =~ "can't be written"
      end
    after
      File.chmod!(ctx.dir, 0o750)
    end
  end

  test "an icon's ends: what follows a PNG's IEND, or a chunk longer than the file, isn't whole" do
    png = ApworldFiles.png(16, 16)
    assert GameIcons.complete?(png, "image/png")
    <<head::binary-size(8), _length::32, rest::binary>> = png
    refute GameIcons.complete?(head <> <<0xFFFF_FFFF::32>> <> rest, "image/png")
    refute GameIcons.complete?(png, "image/svg+xml")
  end
end
