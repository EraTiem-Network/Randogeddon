defmodule Randogeddon.Gateway.PackFiles do
  @moduledoc """
  Made-up tracker packs for the tests (PackReaderTest.kt's `zip`, `png`): a zip built here in memory, byte by byte
  (its names as given, also ones that lead out of it), and an image's header.
  """

  @doc """
  A zip of `files` (`{name, content}`): a text or bytes stored as they are, `{:zeros, mib}` that many MiB of zeros
  deflated (a small zip that unpacks to much).
  """
  @spec zip([{String.t(), binary() | {:zeros, pos_integer()}}]) :: binary()
  def zip(files) do
    {locals, centrals, offset} =
      Enum.reduce(files, {[], [], 0}, fn {name, content}, {locals, centrals, offset} ->
        {method, data, crc, size} = entry(content)
        sizes = <<crc::little-32, byte_size(data)::little-32, size::little-32, byte_size(name)::little-16>>
        local = <<0x04034B50::little-32, 20::little-16, 0::16, method::little-16, 0::32, sizes::binary, 0::16>>

        # Extra field, comment, disk, internal and external attributes: 2 + 2 + 2 + 2 + 4 bytes
        central =
          <<0x02014B50::little-32, 20::little-16, 20::little-16, 0::16, method::little-16, 0::32, sizes::binary, 0::16,
            0::16, 0::16, 0::16, 0::32, offset::little-32, name::binary>>

        local = local <> name <> data
        {[local | locals], [central | centrals], offset + byte_size(local)}
      end)

    directory = centrals |> Enum.reverse() |> IO.iodata_to_binary()
    count = length(files)

    end_record =
      <<0x06054B50::little-32, 0::16, 0::16, count::little-16, count::little-16, byte_size(directory)::little-32,
        offset::little-32, 0::16>>

    IO.iodata_to_binary([Enum.reverse(locals), directory, end_record])
  end

  defp entry({:zeros, mib}) do
    chunk = :binary.copy(<<0>>, 1024 * 1024)
    z = :zlib.open()
    :ok = :zlib.deflateInit(z, :default, :deflated, -15, 8, :default)
    pieces = for _ <- 1..mib, do: :zlib.deflate(z, chunk)
    last = :zlib.deflate(z, <<>>, :finish)
    :ok = :zlib.deflateEnd(z)
    :zlib.close(z)
    crc = Enum.reduce(1..mib, 0, fn _, crc -> :erlang.crc32(crc, chunk) end)
    {8, IO.iodata_to_binary([pieces, last]), crc, mib * 1024 * 1024}
  end

  defp entry(content) when is_binary(content), do: {0, content, :erlang.crc32(content), byte_size(content)}

  @doc "A PNG's signature and IHDR of `width` x `height` (no pixels: only the header is read), then IEND."
  @spec png(non_neg_integer(), non_neg_integer()) :: binary()
  def png(width, height) do
    <<0x89, "PNG", 0x0D, 0x0A, 0x1A, 0x0A, 13::32, "IHDR", width::32, height::32, 8, 6, 0, 0, 0, 0x1F, 0x15, 0xC4, 0x89,
      0::32, "IEND", 0xAE, 0x42, 0x60, 0x82>>
  end

  @doc "A made-up pack's manifest, with comments and trailing commas (PackReaderTest.kt's)."
  @spec manifest() :: String.t()
  def manifest do
    """
    // A made-up pack
    {
      "name": "Meadow Map Pack",
      "game_name": "Meadow Quest",
      "package_uid": "meadow_pack",
      "package_version": "1.2.0",
      /* its variants */
      "variants": {
        "full": {"display_name": "Full map", "flags": ["map"],},
        "items": {"display_name": "Items only", "flags": [],},
      },
    }
    """
  end

  @doc "A made-up maps file: an overworld with its own square size and border, a cave without."
  @spec maps() :: String.t()
  def maps do
    """
    [
      // the overworld
      {"name": "Overworld", "img": "images/overworld.png", "location_size": 20, "location_border_thickness": 2,},
      {"name": "Cave", "img": "images/cave.png"},
    ]
    """
  end
end
