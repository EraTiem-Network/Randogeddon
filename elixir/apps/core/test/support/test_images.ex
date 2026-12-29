defmodule Randogeddon.Core.TestImages do
  @moduledoc "Small PNG, JPEG, GIF and WebP pictures made by hand, their headers and ends as the real ones'."

  @doc "A PNG of `width` x `height` pixels (RGB, a pattern of colours): its chunks and their CRCs as a real one's."
  @spec png(non_neg_integer(), non_neg_integer()) :: binary()
  def png(width, height) do
    rows = for y <- 0..(height - 1)//1, into: <<>>, do: <<0, row(width, y)::binary>>
    header = <<width::32, height::32, 8, 2, 0, 0, 0>>
    signature = <<0x89, "PNG", 0x0D, 0x0A, 0x1A, 0x0A>>
    signature <> chunk("IHDR", header) <> chunk("IDAT", :zlib.compress(rows)) <> chunk("IEND", "")
  end

  defp row(width, y), do: for(x <- 0..(width - 1)//1, into: <<>>, do: <<rem(x * 7, 256), rem(y * 13, 256), 0x80>>)

  defp chunk(type, data), do: <<byte_size(data)::32, type::binary, data::binary, :erlang.crc32(type <> data)::32>>

  @doc "A JPEG's frame of `width` x `height` (JFIF, a baseline SOF, a scan of nothing) to its EOI marker."
  @spec jpeg(non_neg_integer(), non_neg_integer()) :: binary()
  def jpeg(width, height) do
    app0 = <<0xFF, 0xE0, 16::16, "JFIF", 0, 1, 1, 0, 0, 1, 0, 1, 0, 0>>
    sof = <<0xFF, 0xC0, 17::16, 8, height::16, width::16, 3, 1, 0x22, 0, 2, 0x11, 1, 3, 0x11, 1>>
    scan = <<0xFF, 0xDA, 12::16, 3, 1, 0, 2, 0x11, 3, 0x11, 0, 0x3F, 0, 0x12, 0x34>>
    <<0xFF, 0xD8>> <> app0 <> sof <> scan <> <<0xFF, 0xD9>>
  end

  @doc "A GIF of `width` x `height`: its logical screen, one image of nothing, its trailer."
  @spec gif(non_neg_integer(), non_neg_integer()) :: binary()
  def gif(width, height) do
    screen = <<"GIF89a", width::little-16, height::little-16, 0, 0, 0>>
    image = <<0x2C, 0::16, 0::16, width::little-16, height::little-16, 0, 2, 2, 0x4C, 0x01, 0>>
    screen <> image <> <<0x3B>>
  end

  @doc "A lossless WebP's header (`VP8L`), with as many bytes after it as its RIFF size says (`extra` more beyond)."
  @spec webp(pos_integer(), pos_integer(), non_neg_integer()) :: binary()
  def webp(width, height, extra \\ 0) do
    bits = Bitwise.bor(width - 1, Bitwise.bsl(height - 1, 14))
    chunk = <<0x2F, bits::little-32, 0, 0, 0>>
    body = "WEBP" <> "VP8L" <> <<byte_size(chunk)::little-32>> <> chunk
    "RIFF" <> <<byte_size(body)::little-32>> <> body <> :binary.copy(<<0>>, extra)
  end
end
