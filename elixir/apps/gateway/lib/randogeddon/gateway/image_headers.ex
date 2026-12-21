defmodule Randogeddon.Gateway.ImageHeaders do
  @moduledoc """
  The kind and size of an image, read from its header by hand (ImageHeaders.kt's `imageInfo`): PNG (its IHDR), JPEG
  (its first SOF), GIF (its logical screen), WebP (VP8, VP8L, VP8X). Told by the bytes, never by a file's name; `nil`:
  none of these, or a header that doesn't hold together.
  """

  defmodule ImageInfo do
    @moduledoc "What an image's first bytes say: its kind (media type, file ending) and its size in pixels."

    defstruct [:type, :ending, :width, :height]

    @type t :: %__MODULE__{
            type: String.t(),
            ending: String.t(),
            width: non_neg_integer(),
            height: non_neg_integer()
          }
  end

  # Kotlin reads sizes as a signed 32-bit Int: a width or height with the top bit set is no image there
  @max_size 0x7FFFFFFF

  @doc "The kind and size of the image in `bytes`; `nil`: not a PNG, JPEG, GIF or WebP, or a broken header."
  @spec info(binary()) :: ImageInfo.t() | nil
  def info(<<0x89, "PNG", 0x0D, 0x0A, 0x1A, 0x0A, _length::32, "IHDR", width::32, height::32, _::binary>>),
    do: sized("image/png", "png", width, height)

  def info(<<0x89, "PNG", 0x0D, 0x0A, 0x1A, 0x0A, _::binary>>), do: nil
  def info(<<0xFF, 0xD8, 0xFF, _::binary>> = bytes), do: jpeg(bytes, 2)

  def info(<<"GIF8", version, "a", width::little-16, height::little-16, _::binary>>) when version in [?7, ?9],
    do: sized("image/gif", "gif", width, height)

  def info(<<"RIFF", _size::32, "WEBP", chunk::binary-size(4), _::binary>> = bytes), do: webp(chunk, bytes)
  def info(bytes) when is_binary(bytes), do: nil

  # The markers after SOI, each `FF xx` with a length (but the few without one), until a start of frame (`C0` to `CF`,
  # not `C4`, `C8`, `CC`): its height, then its width
  defp jpeg(bytes, at) when at + 4 <= byte_size(bytes) do
    case bytes do
      <<_::binary-size(^at), 0xFF, marker, rest::binary>> -> jpeg_marker(bytes, at, marker, rest)
      _ -> nil
    end
  end

  defp jpeg(_bytes, _at), do: nil

  # Fill bytes before a marker
  defp jpeg_marker(bytes, at, 0xFF, _rest), do: jpeg(bytes, at + 1)
  # Markers without a length: TEM, RST0 to RST7, SOI
  defp jpeg_marker(bytes, at, marker, _rest) when marker == 0x01 or marker in 0xD0..0xD8, do: jpeg(bytes, at + 2)
  # The end, or the scan before any frame
  defp jpeg_marker(_bytes, _at, marker, _rest) when marker in [0xD9, 0xDA], do: nil

  defp jpeg_marker(bytes, at, marker, <<length::16, rest::binary>>) when length >= 2 do
    if marker in 0xC0..0xCF and marker not in [0xC4, 0xC8, 0xCC] do
      frame(rest)
    else
      jpeg(bytes, at + 2 + length)
    end
  end

  defp jpeg_marker(_bytes, _at, _marker, _rest), do: nil

  # The frame's precision, then its height and width
  defp frame(<<_precision, height::16, width::16, _::binary>>), do: sized("image/jpeg", "jpg", width, height)
  defp frame(_rest), do: nil

  # The first chunk after `WEBP` says how: lossy (`VP8 `), lossless (`VP8L`) or extended (`VP8X`, the canvas)
  defp webp("VP8 ", bytes) do
    # The frame tag (3 bytes), the start code 9D 01 2A, then 14 bits of width and of height
    case bytes do
      <<_::binary-size(23), 0x9D, 0x01, 0x2A, width::little-16, height::little-16, _::binary>> ->
        sized("image/webp", "webp", Bitwise.band(width, 0x3FFF), Bitwise.band(height, 0x3FFF))

      _ ->
        nil
    end
  end

  defp webp("VP8L", bytes) do
    # The signature 2F, then width - 1 and height - 1 in 14 bits each
    case bytes do
      <<_::binary-size(20), 0x2F, bits::little-32, _::binary>> ->
        width = Bitwise.band(bits, 0x3FFF) + 1
        height = (bits |> Bitwise.bsr(14) |> Bitwise.band(0x3FFF)) + 1
        sized("image/webp", "webp", width, height)

      _ ->
        nil
    end
  end

  defp webp("VP8X", bytes) do
    # Flags (4 bytes), then the canvas's width - 1 and height - 1 in 24 bits each
    case bytes do
      <<_::binary-size(24), width::little-24, height::little-24, _::binary>> ->
        sized("image/webp", "webp", width + 1, height + 1)

      _ ->
        nil
    end
  end

  defp webp(_chunk, _bytes), do: nil

  defp sized(type, ending, width, height)
       when width > 0 and height > 0 and width <= @max_size and height <= @max_size,
       do: %ImageInfo{type: type, ending: ending, width: width, height: height}

  defp sized(_type, _ending, _width, _height), do: nil
end
