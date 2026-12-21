defmodule Randogeddon.Gateway.ImageHeadersTest do
  # An image's kind and size from its header (PackReaderTest.kt's "an image's kind and size come from its header")
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.ImageHeaders
  alias Randogeddon.Gateway.ImageHeaders.ImageInfo
  alias Randogeddon.Gateway.Test.ApworldFiles

  test "an image's kind and size come from its header" do
    png = %ImageInfo{type: "image/png", ending: "png", width: 640, height: 480}
    assert ImageHeaders.info(ApworldFiles.png(640, 480)) == png

    jpeg =
      <<0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, "JFIF", 0, 1, 1, 0, 0, 1, 0, 1, 0, 0>> <>
        <<0xFF, 0xC2, 0x00, 0x11, 0x08, 0x01, 0xE0, 0x02, 0x80, 0x03, 1, 0x22, 0, 2, 0x11, 1, 3, 0x11, 1>>

    assert ImageHeaders.info(jpeg) == %ImageInfo{type: "image/jpeg", ending: "jpg", width: 640, height: 480}
    gif = "GIF89a" <> <<0x2C, 0x01, 0xC8, 0x00, 0, 0, 0>>
    assert ImageHeaders.info(gif) == %ImageInfo{type: "image/gif", ending: "gif", width: 300, height: 200}

    webp = %ImageInfo{type: "image/webp", ending: "webp", width: 640, height: 480}
    vp8x = "RIFF" <> <<30, 0, 0, 0>> <> "WEBPVP8X" <> <<10, 0, 0, 0, 0, 0, 0, 0>> <> <<0x7F, 0x02, 0x00, 0xDF, 0x01, 0>>
    assert ImageHeaders.info(vp8x) == webp
    # Width - 1 (639) and height - 1 (479) in 14 bits each
    bits = Bitwise.bor(639, Bitwise.bsl(479, 14))
    vp8l = "RIFF" <> <<30, 0, 0, 0>> <> "WEBPVP8L" <> <<10, 0, 0, 0, 0x2F, bits::little-32>>
    assert ImageHeaders.info(vp8l) == webp
    vp8 = "RIFF" <> <<30, 0, 0, 0>> <> "WEBPVP8 " <> <<10, 0, 0, 0, 0, 0, 0, 0x9D, 0x01, 0x2A, 0x80, 0x02, 0xE0, 0x01>>
    assert ImageHeaders.info(vp8) == webp
    assert ImageHeaders.info(ApworldFiles.webp(100, 50)) == %{webp | width: 100, height: 50}
    assert %ImageInfo{type: "image/gif", width: 16, height: 20} = ImageHeaders.info(ApworldFiles.gif(16, 20))
    assert %ImageInfo{type: "image/jpeg", width: 32, height: 24} = ImageHeaders.info(ApworldFiles.jpeg(32, 24))
  end

  test "its name says nothing; neither do other bytes, a header cut short, or a size of nothing" do
    assert ImageHeaders.info(~s(<svg xmlns="http://www.w3.org/2000/svg"/>)) == nil
    assert ImageHeaders.info(binary_part(ApworldFiles.png(640, 480), 0, 18)) == nil
    assert ImageHeaders.info(ApworldFiles.png(0, 480)) == nil
    assert ImageHeaders.info(<<0xFF, 0xD8, 0xFF, 0xD9>>) == nil
    assert ImageHeaders.info(<<>>) == nil
    assert ImageHeaders.info("GIF87a" <> <<0, 0, 5, 0>>) == nil
    # A JPEG whose scan comes before any frame, or whose marker isn't one
    assert ImageHeaders.info(<<0xFF, 0xD8, 0xFF, 0xDA, 0, 2, 0, 0>>) == nil
    assert ImageHeaders.info(<<0xFF, 0xD8, 0xFF, 0xE0, 0, 4, 0, 0, 0x12, 0x34, 0, 0>>) == nil
    # A WebP of another chunk, or a VP8 without its start code
    assert ImageHeaders.info("RIFF" <> <<30, 0, 0, 0>> <> "WEBPALPH" <> :binary.copy(<<0>>, 20)) == nil
    assert ImageHeaders.info("RIFF" <> <<30, 0, 0, 0>> <> "WEBPVP8 " <> :binary.copy(<<0>>, 20)) == nil
  end

  test "a JPEG's fill bytes and markers without a length are passed over" do
    jpeg = <<0xFF, 0xD8, 0xFF, 0xFF, 0xD0, 0xFF, 0x01, 0xFF, 0xC0, 0, 17, 8, 0, 20, 0, 30, 3, 1, 0x22, 0>>
    assert %ImageInfo{width: 30, height: 20} = ImageHeaders.info(jpeg)
  end
end
