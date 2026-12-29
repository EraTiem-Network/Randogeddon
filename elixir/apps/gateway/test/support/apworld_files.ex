defmodule Randogeddon.Gateway.Test.ApworldFiles do
  @moduledoc """
  Zips made by hand for the APWorld library's tests: a zip of any entry names (also ones that lead out of it), a world
  with its manifest, one that unpacks to more than a gigabyte (deflated as it is made, never whole in memory).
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
end
