defmodule Randogeddon.Gateway.SeedZip do
  @moduledoc """
  A seed zip's entries, read in pieces through `Randogeddon.Gateway.SharedFolder` (Kotlin's `ZipFile` in SeedFiles.kt):
  its central directory for the list, one entry's bytes as they are inflated, never the whole entry (a slot's mod, a
  spoiler log of dozens of MB) nor the archive in memory, nothing unpacked to disk.

  Not Erlang's `:zip`: it reads an entry only whole (`zip_get/2`, `foldl/3`), and it opens the archive by its path,
  following a link Archipelago's user put there (or waiting on a FIFO). Here the archive is the regular file the helper
  opened without following one, read at its offsets (`SharedFolder.pread/3`). Stored and deflated entries (all
  Archipelago and Python's zipfile write), Zip64 too; an entry inflates to its listed size exactly (a longer or a
  shorter one is `:bad_zip`, after what came before was handed on), encrypted ones are refused.
  """

  import Bitwise

  alias Randogeddon.Gateway.SharedFolder

  # The end of the central directory with the longest comment: where its record is looked for
  @tail 22 + 0xFFFF
  # The largest central directory read (a seed has some hundred entries, a few KB)
  @max_directory 64 * 1024 * 1024
  # The most one read takes (SharedFolder.chunk_size/0)
  @chunk 256 * 1024

  @typedoc "An entry of the archive: `size` its bytes inflated, `offset` its local header's."
  @type entry :: %{
          name: String.t(),
          size: non_neg_integer(),
          compressed_size: non_neg_integer(),
          method: non_neg_integer(),
          offset: non_neg_integer(),
          encrypted: boolean(),
          directory: boolean()
        }

  @doc "The entries of the zip `name` in folder `root`, in the central directory's order."
  @spec entries(Path.t(), String.t()) :: {:ok, [entry()]} | {:error, SharedFolder.reason()}
  def entries(root, name) do
    with_open(root, name, &directory/2)
  end

  @doc """
  The entry `entry` of the zip `name` handed to `fun` in pieces as it is inflated; `:enoent` where it isn't in the
  archive (or is a folder).
  """
  @spec copy_entry(Path.t(), String.t(), String.t(), (binary() -> any())) :: :ok | {:error, SharedFolder.reason()}
  def copy_entry(root, name, entry, fun) when is_function(fun, 1) do
    copy = fn data, acc ->
      _ = fun.(data)
      acc
    end

    case reduce_entry(root, name, entry, nil, copy) do
      {:ok, _acc} -> :ok
      {:error, _reason} = error -> error
    end
  end

  @doc "The entry `entry` read in pieces into `acc` by `fun` (`fun.(piece, acc)`), as `copy_entry/4` hands them on."
  @spec reduce_entry(Path.t(), String.t(), String.t(), acc, (binary(), acc -> acc)) ::
          {:ok, acc} | {:error, SharedFolder.reason()}
        when acc: term()
  def reduce_entry(root, name, entry, acc, fun) when is_function(fun, 2) do
    with_open(root, name, &find_and_read(&1, &2, entry, acc, fun))
  end

  defp find_and_read(handle, size, entry, acc, fun) do
    with {:ok, entries} <- directory(handle, size) do
      case Enum.find(entries, &(&1.name == entry and not &1.directory)) do
        nil -> {:error, :enoent}
        found -> read_entry(handle, found, acc, fun)
      end
    end
  end

  defp with_open(root, name, fun) do
    with {:ok, handle, size} <- SharedFolder.open(root, name) do
      try do
        fun.(handle, size)
      after
        SharedFolder.close(handle)
      end
    end
  end

  # The central directory: found from the record at its end (Zip64's where the record says so)
  defp directory(handle, size) do
    tail_size = min(size, @tail)

    with {:ok, tail} <- read_exactly(handle, size - tail_size, tail_size),
         {:ok, at} <- end_record(tail),
         {:ok, count, length, offset} <- directory_place(handle, tail, at),
         true <- length <= @max_directory or {:error, :too_large},
         {:ok, records} <- read_exactly(handle, offset, length) do
      parse_records(records, count, [])
    end
  end

  defp end_record(tail) do
    case tail |> :binary.matches(<<"PK", 5, 6>>) |> Enum.filter(fn {at, _} -> byte_size(tail) - at >= 22 end) do
      [] -> {:error, :bad_zip}
      found -> {:ok, found |> List.last() |> elem(0)}
    end
  end

  defp directory_place(handle, tail, at) do
    <<_::binary-size(^at), record::binary-size(22), _::binary>> = tail
    <<"PK", 5, 6, _disks::32, _here::16, count::little-16, length::little-32, offset::little-32, _::16>> = record

    if count == 0xFFFF or length == 0xFFFF_FFFF or offset == 0xFFFF_FFFF do
      zip64_place(handle, tail, at)
    else
      {:ok, count, length, offset}
    end
  end

  defp zip64_place(handle, tail, at) when at >= 20 do
    with <<_::binary-size(^at - 20), "PK", 6, 7, _disk::32, place::little-64, _::binary>> <- tail,
         {:ok, record} <- read_exactly(handle, place, 56),
         <<"PK", 6, 6, _::binary-size(28), count::little-64, length::little-64, offset::little-64>> <- record do
      {:ok, count, length, offset}
    else
      {:error, _} = error -> error
      _ -> {:error, :bad_zip}
    end
  end

  defp zip64_place(_handle, _tail, _at), do: {:error, :bad_zip}

  defp parse_records(_records, 0, acc), do: {:ok, Enum.reverse(acc)}

  # A record: 46 bytes, then the name, the extra fields and the comment
  defp parse_records(<<"PK", 1, 2, header::binary-size(42), records::binary>>, count, acc) do
    <<_versions::32, flags::little-16, method::little-16, _time_crc::64, compressed::little-32, fixed::binary>> = header
    <<size::little-32, name_size::little-16, extra_size::little-16, comment_size::little-16, fixed::binary>> = fixed
    <<_disk_attributes::64, offset::little-32>> = fixed

    case records do
      <<name::binary-size(^name_size), extra::binary-size(^extra_size), _::binary-size(^comment_size), rest::binary>> ->
        {size, compressed, offset} = zip64_sizes(extra, size, compressed, offset)

        entry = %{
          name: name,
          size: size,
          compressed_size: compressed,
          method: method,
          offset: offset,
          encrypted: (flags &&& 1) == 1,
          directory: String.ends_with?(name, "/")
        }

        parse_records(rest, count - 1, [entry | acc])

      _ ->
        {:error, :bad_zip}
    end
  end

  defp parse_records(_records, _count, _acc), do: {:error, :bad_zip}

  # Zip64's extra field (0x0001): the sizes and the offset the record marks as too large for it, in this order
  defp zip64_sizes(<<1, 0, length::little-16, data::binary-size(length), _::binary>>, size, compressed, offset) do
    {size, data} = zip64_value(size, data)
    {compressed, data} = zip64_value(compressed, data)
    {offset, _data} = zip64_value(offset, data)
    {size, compressed, offset}
  end

  defp zip64_sizes(<<_id::16, length::little-16, _::binary-size(length), rest::binary>>, size, compressed, offset) do
    zip64_sizes(rest, size, compressed, offset)
  end

  defp zip64_sizes(_extra, size, compressed, offset), do: {size, compressed, offset}

  defp zip64_value(0xFFFF_FFFF, <<value::little-64, rest::binary>>), do: {value, rest}
  defp zip64_value(value, data), do: {value, data}

  defp read_entry(_handle, %{encrypted: true}, _acc, _fun), do: {:error, :encrypted}

  defp read_entry(handle, entry, acc, fun) do
    with {:ok, header} <- read_exactly(handle, entry.offset, 30),
         <<"PK", 3, 4, _::binary-size(22), name_size::little-16, extra_size::little-16>> <- header do
      start = entry.offset + 30 + name_size + extra_size

      case entry.method do
        0 when entry.compressed_size == entry.size -> read_stored(handle, start, entry.size, acc, fun)
        8 -> inflate(handle, start, entry, acc, fun)
        _ -> {:error, :bad_zip}
      end
    else
      {:error, _} = error -> error
      _header -> {:error, :bad_zip}
    end
  end

  defp read_stored(_handle, _at, 0, acc, _fun), do: {:ok, acc}

  defp read_stored(handle, at, left, acc, fun) do
    piece = min(left, SharedFolder.chunk_size())

    with {:ok, data} <- read_exactly(handle, at, piece) do
      read_stored(handle, at + piece, left - piece, fun.(data, acc), fun)
    end
  end

  defp inflate(handle, start, entry, acc, fun) do
    z = :zlib.open()

    try do
      # Raw deflate (no zlib header), as in a zip
      :ok = :zlib.inflateInit(z, -15)
      inflate_from(handle, z, start, entry.compressed_size, entry.size, acc, fun)
    after
      :zlib.close(z)
    end
  end

  # The compressed bytes read in pieces, each inflated as far as it goes; room: what the entry may still inflate to.
  # All of them read, the entry is whole when it inflated to its listed size, not a byte less
  defp inflate_from(_handle, _z, _at, 0, 0, acc, _fun), do: {:ok, acc}
  defp inflate_from(_handle, _z, _at, 0, _room, _acc, _fun), do: {:error, :bad_zip}

  defp inflate_from(handle, z, at, left, room, acc, fun) do
    piece = min(left, SharedFolder.chunk_size())

    with {:ok, data} <- read_exactly(handle, at, piece),
         {:more, room, acc} <- drain(z, data, room, acc, fun) do
      inflate_from(handle, z, at + piece, left - piece, room, acc, fun)
    end
  end

  # Inflates input and what is pending, at most a little at a time (safeInflate), until it needs input: `{:more, ...}`.
  # safeInflate's `:finished` means the input given is used up, not the stream's end: the next piece goes on with it
  defp drain(z, input, room, acc, fun) do
    case safe_inflate(z, input) do
      {:finished, output} ->
        with {:ok, room, acc} <- emit(output, room, acc, fun), do: {:more, room, acc}

      {:continue, output} ->
        case emit(output, room, acc, fun) do
          {:ok, ^room, acc} when input == [] -> {:more, room, acc}
          {:ok, room, acc} -> drain(z, [], room, acc, fun)
          {:error, _} = error -> error
        end

      :error ->
        {:error, :bad_zip}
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

  defp emit(output, room, acc, fun) do
    size = IO.iodata_length(output)
    if size > room, do: {:error, :bad_zip}, else: {:ok, room - size, emit!(output, acc, fun)}
  end

  defp emit!(output, acc, fun) do
    case IO.iodata_to_binary(output) do
      "" -> acc
      data -> fun.(data, acc)
    end
  end

  defp read_exactly(_handle, _at, 0), do: {:ok, ""}

  defp read_exactly(handle, at, count) when count <= @chunk do
    case SharedFolder.pread(handle, at, count) do
      {:ok, data} when byte_size(data) == count -> {:ok, data}
      {:ok, _short} -> {:error, :bad_zip}
      error -> error
    end
  end

  defp read_exactly(handle, at, count) do
    piece = SharedFolder.chunk_size()

    with {:ok, first} <- read_exactly(handle, at, piece),
         {:ok, rest} <- read_exactly(handle, at + piece, count - piece) do
      {:ok, first <> rest}
    end
  end
end
