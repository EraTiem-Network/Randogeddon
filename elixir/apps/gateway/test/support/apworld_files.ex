defmodule Randogeddon.Gateway.Test.ApworldFiles do
  @moduledoc """
  Zips and images made by hand for the APWorld library's and the game icons' tests (Kotlin's made them with
  `ZipOutputStream` and ImageIO): a zip of any entry names (also ones that lead out of it), a world with its manifest,
  one that unpacks to more than a gigabyte (deflated as it is made, never whole in memory), and small PNG, JPEG, GIF
  and WebP pictures whose headers and ends are as the real ones'.
  """

  # A file name's flag: UTF-8
  @utf8 0x0800

  @doc "A zip of `entries` (`{name, content}`), each stored as it is (`:deflate`: deflated)."
  @spec zip([{String.t(), iodata()}], :store | :deflate) :: binary()
  def zip(entries, method \\ :store) do
    entries
    |> Enum.map(fn {name, content} -> entry(name, IO.iodata_to_binary(content), method) end)
    |> archive()
  end

  @doc "An APWorld of `world` whose manifest names `game`: the manifest in the world's folder, or at the `top`."
  @spec world(String.t(), String.t(), keyword()) :: binary()
  def world(world, game, opts \\ []) do
    manifest = if opts[:top], do: "archipelago.json", else: "#{world}/archipelago.json"
    zip([{"#{world}/__init__.py", ""}, {manifest, ~s({"game": "#{game}", "world_version": "1.0.0"})}])
  end

  @doc "An APWorld whose `big/data.bin` unpacks to `mib` MiB of zeros (a few MB packed)."
  @spec big(pos_integer()) :: binary()
  def big(mib) do
    z = :zlib.open()
    :ok = :zlib.deflateInit(z, :default, :deflated, -15, 8, :default)
    chunk = :binary.copy(<<0>>, 1024 * 1024)

    {packed, crc} =
      Enum.reduce(1..mib, {[], :erlang.crc32(<<>>)}, fn _, {packed, crc} ->
        {[packed, :zlib.deflate(z, chunk)], :erlang.crc32(crc, chunk)}
      end)

    packed = IO.iodata_to_binary([packed, :zlib.deflate(z, [], :finish)])
    :ok = :zlib.deflateEnd(z)
    :zlib.close(z)
    data = %{name: "big/data.bin", method: 8, crc: crc, size: mib * 1024 * 1024, data: packed}
    archive([entry("big/__init__.py", "", :store), data])
  end

  defp entry(name, content, :store) do
    %{name: name, method: 0, crc: :erlang.crc32(content), size: byte_size(content), data: content}
  end

  defp entry(name, content, :deflate) do
    z = :zlib.open()
    :ok = :zlib.deflateInit(z, :default, :deflated, -15, 8, :default)
    packed = IO.iodata_to_binary(:zlib.deflate(z, content, :finish))
    :ok = :zlib.deflateEnd(z)
    :zlib.close(z)
    %{name: name, method: 8, crc: :erlang.crc32(content), size: byte_size(content), data: packed}
  end

  # Each entry under its local header, then the central directory and its end
  defp archive(entries) do
    {locals, records, size} =
      Enum.reduce(entries, {[], [], 0}, fn entry, {locals, records, at} ->
        local = [local_header(entry), entry.data]
        {[locals, local], [records, central_record(entry, at)], at + IO.iodata_length(local)}
      end)

    directory = IO.iodata_length(records)
    count = length(entries)
    closing = <<"PK", 5, 6, 0::32, count::little-16, count::little-16, directory::little-32, size::little-32, 0::16>>
    IO.iodata_to_binary([locals, records, closing])
  end

  defp local_header(entry) do
    <<"PK", 3, 4, 20::little-16, @utf8::little-16, entry.method::little-16, 0::little-16, 0x21::little-16,
      entry.crc::little-32, byte_size(entry.data)::little-32, entry.size::little-32, byte_size(entry.name)::little-16,
      0::little-16, entry.name::binary>>
  end

  defp central_record(entry, at) do
    <<"PK", 1, 2, 20::little-16, 20::little-16, @utf8::little-16, entry.method::little-16, 0::little-16,
      0x21::little-16, entry.crc::little-32, byte_size(entry.data)::little-32, entry.size::little-32,
      byte_size(entry.name)::little-16, 0::little-16, 0::little-16, 0::little-16, 0::little-16, 0::little-32,
      at::little-32, entry.name::binary>>
  end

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
