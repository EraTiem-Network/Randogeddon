defmodule Randogeddon.Gateway.UploadedZip do
  @moduledoc """
  An uploaded seed zip checked and written anew, entry by entry (UploadedSeeds.kt's `cleanSeedZip`): what is kept is
  what was read here, whatever else the upload's directory says (two readers of a crafted zip needn't see the same).
  The entries are read in their order from their local headers, as Java's `ZipInputStream` reads them: only files as
  Archipelago names a seed's (`AP_…`, no folders), each name once (upper and lower case alike), one `.archipelago`, at
  most one spoiler log (of at most 64 MB, `max_spoiler/0`), no more than 1000 files nor 512 MB unpacked, each counted
  as it inflates; its CRC-32 and sizes as its header says. A zip that ends early (an upload that broke off) is refused
  as one that isn't a seed's, also between two entries (its directory at the end is missing).

  Written anew: each entry's data as it was read and checked here (stored as it came, deflated as it came: what
  inflated here to the checked bytes), under a header of the gateway's own (the name, its CRC-32 and sizes, nothing
  else), then a central directory of those. Kotlin deflated each entry again; the bytes a reader gets are the same, and
  a large seed isn't compressed twice.

  An entry whose sizes follow its data (a data descriptor, as some zip programs write) takes its packed size from the
  zip's central directory, then is checked against the descriptor and what it inflated to: its data's end isn't
  otherwise known before it is inflated (Erlang's zlib doesn't say where a stream ended). Only deflated ones, as
  Java's reader allows.
  """

  import Bitwise

  alias Randogeddon.Gateway.ConnectionLimits

  @max_bytes 64 * 1024 * 1024
  @max_unpacked 512 * 1024 * 1024
  @max_files 1000
  @max_spoiler 64 * 1024 * 1024
  # How much is inflated at once
  @piece 64 * 1024
  # The end of the central directory with the longest comment: where its record is looked for
  @tail 22 + 0xFFFF
  # A file name's flag: UTF-8
  @utf8 0x0800

  @typedoc """
  What a seed zip has (UploadedSeeds.kt's `SeedEntries`): its multidata's and spoiler log's names (in lower case, as
  they were compared), and how many files for players.
  """
  @type entries :: %{multidata: String.t(), spoiler: String.t() | nil, files: non_neg_integer()}

  @doc "The largest seed zip taken (bytes)."
  @spec max_bytes() :: pos_integer()
  def max_bytes, do: @max_bytes

  @doc "The most a seed zip may unpack to (bytes)."
  @spec max_unpacked() :: pos_integer()
  def max_unpacked, do: @max_unpacked

  @doc "How many files a seed zip may have."
  @spec max_files() :: pos_integer()
  def max_files, do: @max_files

  @doc "The largest spoiler log taken in a seed zip: it is read whole (bytes)."
  @spec max_spoiler() :: pos_integer()
  def max_spoiler, do: @max_spoiler

  # A file's name as a seed zip of Archipelago has them: AP_…, flat (no directory), nothing a file system reads
  # otherwise (\p{Cntrl}: Java's ASCII control characters)
  defp seed_file, do: ~r/\AAP_[^\/\\:*?"<>|\x00-\x1F\x7F]{1,200}\z/u

  @doc """
  Checks `bytes` (an uploaded seed zip) and writes it anew to `out`; why not, as the upload's form shows it, where it
  isn't taken (nothing is written then).
  """
  @spec clean(binary(), Path.t()) :: {:ok, entries()} | {:error, String.t()}
  def clean(bytes, _out) when byte_size(bytes) > @max_bytes do
    {:error, "it is larger than #{div(@max_bytes, 1024 * 1024)} MB"}
  end

  def clean(bytes, out) do
    start = %{names: MapSet.new(), unpacked: 0, kept: [], directory: nil}

    with {:ok, read} <- read_entries(bytes, 0, start),
         {:ok, entries} <- check(bytes, read) do
      File.write!(out, written(Enum.reverse(read.kept)))
      {:ok, entries}
    end
  end

  defp check(bytes, read) do
    names = MapSet.to_list(read.names)
    multidata = Enum.filter(names, &String.ends_with?(&1, ".archipelago"))
    spoilers = Enum.filter(names, &String.ends_with?(&1, "_spoiler.txt"))

    cond do
      names == [] -> {:error, "it isn't a zip file (the AP_….zip from Archipelago's output folder is)"}
      # Cut off between two entries, the files before read as a whole zip: its directory at the end is missing
      end_record(bytes) == nil -> not_made("it ends early")
      multidata == [] -> {:error, "it has no .archipelago file"}
      length(multidata) > 1 -> {:error, "it has more than one .archipelago file"}
      length(spoilers) > 1 -> {:error, "it has more than one spoiler log"}
      true -> {:ok, entries(multidata, spoilers, names)}
    end
  end

  defp entries([multidata], spoilers, names) do
    %{multidata: multidata, spoiler: List.first(spoilers), files: length(names) - 1 - length(spoilers)}
  end

  defp not_made(why), do: {:error, "it isn't a zip file Archipelago made (#{why})"}

  # The entries from their local headers, until something else follows (the central directory, or the data's end)
  defp read_entries(bytes, at, read) do
    case bytes do
      <<_::binary-size(^at), "PK", 3, 4, _::binary>> -> read_entry(bytes, at, read)
      _ -> {:ok, read}
    end
  end

  defp read_entry(bytes, at, read) do
    with {:ok, header} <- local_header(bytes, at),
         {:ok, read} <- take_name(header.name, read),
         {:ok, header} <- sizes(bytes, at, header, read),
         {:ok, read} <- inflate(%{read | directory: header.directory}, bytes, header) do
      kept = %{header | data: binary_part(bytes, header.start, header.compressed), offset: nil}
      read_entries(bytes, header.next, %{read | kept: [kept | read.kept]})
    end
  end

  defp local_header(bytes, at) do
    case bytes do
      <<_::binary-size(^at), "PK", 3, 4, _version::16, flags::little-16, method::little-16, _time::32, crc::little-32,
        compressed::little-32, size::little-32, name_size::little-16, extra_size::little-16,
        name::binary-size(name_size), extra::binary-size(extra_size), _::binary>> ->
        start = at + 30 + name_size + extra_size
        {size, compressed, zip64} = zip64_sizes(extra, size, compressed)

        {:ok,
         %{
           offset: at,
           flags: flags,
           method: method,
           crc: crc,
           compressed: compressed,
           size: size,
           zip64: zip64,
           name: name,
           start: start,
           next: nil,
           data: nil,
           directory: nil
         }}

      _ ->
        not_made("it ends early")
    end
  end

  # Zip64's extra field (0x0001): the sizes the header marks as too large for it, in this order
  defp zip64_sizes(<<1, 0, length::little-16, data::binary-size(length), _::binary>>, size, compressed) do
    {size, data} = zip64_value(size, data)
    {compressed, _data} = zip64_value(compressed, data)
    {size, compressed, true}
  end

  defp zip64_sizes(<<_id::16, length::little-16, _::binary-size(length), rest::binary>>, size, compressed) do
    zip64_sizes(rest, size, compressed)
  end

  defp zip64_sizes(_extra, size, compressed), do: {size, compressed, false}

  defp zip64_value(0xFFFF_FFFF, <<value::little-64, rest::binary>>), do: {value, rest}
  defp zip64_value(value, data), do: {value, data}

  defp take_name(raw, read) do
    name = if String.valid?(raw), do: raw, else: String.replace_invalid(raw)
    lower = String.downcase(name)

    cond do
      not seed_file?(raw) ->
        {:error,
         "it has #{ConnectionLimits.printable(name)}, which isn't a file of a seed " <>
           "(they are all named AP_…, without folders)"}

      MapSet.member?(read.names, lower) ->
        {:error, "it has #{ConnectionLimits.printable(name)} twice"}

      MapSet.size(read.names) + 1 > @max_files ->
        {:error, "it has more than #{@max_files} files"}

      true ->
        {:ok, %{read | names: MapSet.put(read.names, lower)}}
    end
  end

  defp seed_file?(name) do
    String.valid?(name) and Regex.match?(seed_file(), name) and not String.ends_with?(name, [".", " "])
  end

  # The entry's packed size and where it ends: from its header, or for one with a data descriptor (flag 3) from the
  # central directory, then the descriptor itself
  defp sizes(_bytes, _at, %{flags: flags} = header, _read) when (flags &&& 1) == 1 do
    not_made("#{ConnectionLimits.printable(header.name)} is encrypted")
  end

  defp sizes(bytes, at, %{flags: flags} = header, read) when (flags &&& 8) == 8 do
    with 8 <- header.method,
         {:ok, directory} <- directory(bytes, read.directory),
         {:ok, compressed} <- Map.fetch(directory, at),
         {:ok, header} <- descriptor(bytes, %{header | compressed: compressed}) do
      {:ok, %{header | directory: directory}}
    else
      {:error, _} = error -> error
      _ -> not_made("#{ConnectionLimits.printable(header.name)} has no size")
    end
  end

  defp sizes(bytes, _at, header, read) do
    if header.start + header.compressed <= byte_size(bytes) do
      {:ok, Map.merge(header, %{next: header.start + header.compressed, directory: read.directory})}
    else
      not_made("it ends early")
    end
  end

  # The descriptor after the data: its signature (optional), CRC-32 and sizes (8 bytes each for Zip64)
  defp descriptor(bytes, header) do
    at = header.start + header.compressed
    width = if header.zip64, do: 64, else: 32

    case bytes do
      <<_::binary-size(^at), "PK", 7, 8, crc::little-32, compressed::little-size(^width), size::little-size(^width),
        _::binary>> ->
        described(header, crc, compressed, size, at + 8 + 2 * div(width, 8))

      <<_::binary-size(^at), crc::little-32, compressed::little-size(^width), size::little-size(^width), _::binary>> ->
        described(header, crc, compressed, size, at + 4 + 2 * div(width, 8))

      _ ->
        not_made("it ends early")
    end
  end

  defp described(header, crc, compressed, size, next) do
    if compressed == header.compressed do
      {:ok, %{header | crc: crc, size: size, next: next}}
    else
      not_made("#{ConnectionLimits.printable(header.name)} has two sizes")
    end
  end

  # The central directory's packed sizes by their entries' offsets (read once, for entries with a descriptor)
  defp directory(_bytes, directory) when is_map(directory), do: {:ok, directory}

  defp directory(bytes, nil) do
    with at when is_integer(at) <- end_record(bytes),
         <<_::binary-size(^at), "PK", 5, 6, _disks::32, _here::16, count::little-16, length::little-32,
           offset::little-32, _::binary>> <- bytes,
         <<_::binary-size(^offset), records::binary-size(^length), _::binary>> <- bytes do
      records(records, count, %{})
    else
      _ -> not_made("its directory can't be read")
    end
  end

  defp records(_records, 0, acc), do: {:ok, acc}

  defp records(<<"PK", 1, 2, header::binary-size(42), rest::binary>>, count, acc) do
    <<_versions::32, _flags::16, _method::16, _time_crc::64, compressed::little-32, size::little-32, fixed::binary>> =
      header

    <<name_size::little-16, extra_size::little-16, comment_size::little-16, _disk_attributes::64, offset::little-32>> =
      fixed

    case rest do
      <<_name::binary-size(^name_size), extra::binary-size(^extra_size), _comment::binary-size(^comment_size),
        rest::binary>> ->
        {_size, compressed, offset} = zip64_record(extra, size, compressed, offset)
        records(rest, count - 1, Map.put(acc, offset, compressed))

      _ ->
        not_made("its directory can't be read")
    end
  end

  defp records(_records, _count, _acc), do: not_made("its directory can't be read")

  defp zip64_record(<<1, 0, length::little-16, data::binary-size(length), _::binary>>, size, compressed, offset) do
    {size, data} = zip64_value(size, data)
    {compressed, data} = zip64_value(compressed, data)
    {offset, _data} = zip64_value(offset, data)
    {size, compressed, offset}
  end

  defp zip64_record(<<_id::16, length::little-16, _::binary-size(length), rest::binary>>, size, compressed, offset) do
    zip64_record(rest, size, compressed, offset)
  end

  defp zip64_record(_extra, size, compressed, offset), do: {size, compressed, offset}

  @doc false
  @spec end_record(binary()) :: non_neg_integer() | nil
  # Whether bytes end as a zip does: with the record that closes its directory (PK\5\6, then at most a comment)
  def end_record(bytes) when byte_size(bytes) < 22, do: nil

  def end_record(bytes) do
    from = if byte_size(bytes) > @tail, do: byte_size(bytes) - @tail, else: 0
    tail = binary_part(bytes, from, byte_size(bytes) - from)

    found = tail |> :binary.matches(<<"PK", 5, 6>>) |> Enum.filter(fn {at, _} -> byte_size(tail) - at >= 22 end)

    case Enum.reverse(found) do
      [] -> nil
      [{at, _length} | _] when is_integer(at) -> from + at
    end
  end

  # The entry's data inflated a piece at a time (never whole), each counted: all of them, and a spoiler log's own;
  # its CRC-32 and size as said
  defp inflate(read, bytes, header) do
    data = binary_part(bytes, header.start, header.compressed)
    spoiler = header.name |> String.downcase() |> String.ends_with?("_spoiler.txt")
    count = %{read: read, size: 0, crc: :erlang.crc32(<<>>), spoiler: spoiler}

    with {:ok, count} <- unpack(header.method, data, count),
         :ok <- same(header, count) do
      {:ok, count.read}
    end
  end

  defp unpack(0, data, count), do: stored(data, count)

  defp unpack(8, data, count) do
    z = :zlib.open()

    try do
      # Raw deflate (no zlib header), as in a zip
      :ok = :zlib.inflateInit(z, -15)

      with {:ok, count} <- inflate_pieces(z, data, count),
           :ok <- stream_end(z) do
        {:ok, count}
      end
    after
      :zlib.close(z)
    end
  end

  defp unpack(method, _data, _count), do: not_made("its method #{method} isn't one")

  defp stored(<<>>, count), do: {:ok, count}

  defp stored(data, count) do
    size = min(byte_size(data), @piece)
    <<piece::binary-size(^size), rest::binary>> = data
    with {:ok, count} <- counted(piece, count), do: stored(rest, count)
  end

  defp inflate_pieces(_z, <<>>, count), do: {:ok, count}

  defp inflate_pieces(z, data, count) do
    size = min(byte_size(data), @piece)
    <<piece::binary-size(^size), rest::binary>> = data
    with {:ok, count} <- drain(z, piece, count), do: inflate_pieces(z, rest, count)
  end

  # Inflates the input and what is pending, at most a little at a time (safeInflate), until it needs more input.
  # safeInflate's `:finished` means the input given is used up, not the stream's end
  defp drain(z, input, count) do
    case safe_inflate(z, input) do
      {:finished, output} ->
        counted(IO.iodata_to_binary(output), count)

      {:continue, output} ->
        with {:ok, count} <- counted(IO.iodata_to_binary(output), count), do: drain(z, [], count)

      :error ->
        not_made("its data isn't deflated")
    end
  end

  defp safe_inflate(z, input) do
    case :zlib.safeInflate(z, input) do
      {:need_dictionary, _adler, _output} -> :error
      result -> result
    end
  rescue
    ErlangError -> :error
  end

  # Erlang's zlib says at the inflate's end whether the stream ended (data_error: it didn't)
  defp stream_end(z) do
    :zlib.inflateEnd(z)
    :ok
  rescue
    ErlangError -> not_made("it ends early")
  end

  defp counted(<<>>, count), do: {:ok, count}

  defp counted(data, %{read: read} = count) do
    unpacked = read.unpacked + byte_size(data)
    size = count.size + byte_size(data)

    cond do
      unpacked > @max_unpacked ->
        {:error, "it unpacks to more than #{div(@max_unpacked, 1024 * 1024)} MB"}

      count.spoiler and size > @max_spoiler ->
        {:error, "its spoiler log is larger than #{div(@max_spoiler, 1024 * 1024)} MB"}

      true ->
        {:ok, %{count | read: %{read | unpacked: unpacked}, size: size, crc: :erlang.crc32(count.crc, data)}}
    end
  end

  defp same(header, count) do
    cond do
      count.size != header.size -> not_made("#{ConnectionLimits.printable(header.name)} has another size")
      count.crc != header.crc -> not_made("#{ConnectionLimits.printable(header.name)} has another CRC")
      true -> :ok
    end
  end

  # The zip written anew: each entry under its own header, then the central directory and its end
  defp written(entries) do
    {locals, records, size} =
      Enum.reduce(entries, {[], [], 0}, fn entry, {locals, records, at} ->
        local = [local_header(entry), entry.data]
        {[locals, local], [records, central_record(entry, at)], at + IO.iodata_length(local)}
      end)

    directory_size = IO.iodata_length(records)
    count = length(entries)

    closing =
      <<"PK", 5, 6, 0::32, count::little-16, count::little-16, directory_size::little-32, size::little-32, 0::16>>

    [locals, records, closing]
  end

  # Version 2.0, names in UTF-8, no time (1980-01-01), no extra field
  defp local_header(entry) do
    <<"PK", 3, 4, 20::little-16, @utf8::little-16, entry.method::little-16, 0::little-16, 0x21::little-16,
      entry.crc::little-32, entry.compressed::little-32, entry.size::little-32, byte_size(entry.name)::little-16,
      0::little-16, entry.name::binary>>
  end

  defp central_record(entry, at) do
    <<"PK", 1, 2, 20::little-16, 20::little-16, @utf8::little-16, entry.method::little-16, 0::little-16,
      0x21::little-16, entry.crc::little-32, entry.compressed::little-32, entry.size::little-32,
      byte_size(entry.name)::little-16, 0::little-16, 0::little-16, 0::little-16, 0::little-16, 0::little-32,
      at::little-32, entry.name::binary>>
  end
end
