defmodule Randogeddon.Gateway.PackZip do
  @moduledoc """
  A tracker pack's zip read entry by entry, in memory (PackReader.kt read it with Java's `ZipInputStream`): its
  entries from its central directory (their order there), each one's data found through its local header and handed
  on as it inflates, a piece at a time (never whole: a zip made to unpack to gigabytes is stopped by its reader as soon
  as it is over its limit), its size and CRC-32 checked at its end, as Java's reader checks them.

  Kotlin read the local headers one after the other; an entry whose sizes follow its data (a data descriptor, as Java's
  `ZipOutputStream` writes them) can only be read that way where the inflater says where its stream ends, which
  Erlang's zlib doesn't: so the central directory is read first, as most zip readers do. An entry's name is its local
  header's, as Java's reader has it. Only stored and deflated entries, none encrypted; Zip64's extra fields are read
  for the sizes and offsets, a Zip64 directory isn't (no pack has 65535 files).
  """

  import Bitwise

  # How much is inflated at once
  @piece 64 * 1024
  # The end of the central directory with the longest comment: where its record is looked for
  @tail 22 + 0xFFFF

  @typedoc """
  An entry: its name (its local header's, as written: `\\` and all), whether it is a folder (its name ends with `/`),
  where its data starts, its method, its packed and unpacked sizes and its CRC-32.
  """
  @type entry :: %{
          name: String.t(),
          directory: boolean(),
          start: non_neg_integer(),
          method: non_neg_integer(),
          compressed: non_neg_integer(),
          size: non_neg_integer(),
          crc: non_neg_integer()
        }

  @doc """
  The zip's entries in its central directory's order; `{:error, why}` for bytes that are no zip this reader takes, or
  `{:too_many, count}` where the directory lists more than `max` entries.
  """
  @spec entries(binary(), pos_integer()) ::
          {:ok, [entry()]} | {:error, String.t()} | {:too_many, non_neg_integer()}
  def entries(bytes, max) do
    with {:ok, count, records} <- directory(bytes) do
      if count > max, do: {:too_many, count}, else: records(bytes, records, count, [])
    end
  end

  @doc """
  The data of `entry` handed to `fun` piece by piece (`fun.(piece, acc)`: `{:cont, acc}` for more, `{:halt, acc}` to
  stop there); `{:ok, acc}` once all of it came and its size and CRC-32 are as said, `{:halted, acc}` where `fun`
  stopped, `{:error, why}` where its data isn't what its entry says.
  """
  @spec reduce(binary(), entry(), acc, (binary(), acc -> {:cont, acc} | {:halt, acc})) ::
          {:ok, acc} | {:halted, acc} | {:error, String.t()}
        when acc: term()
  def reduce(bytes, entry, acc, fun) do
    if entry.start + entry.compressed > byte_size(bytes) do
      {:error, "#{entry.name} ends early"}
    else
      data = binary_part(bytes, entry.start, entry.compressed)
      count = %{acc: acc, fun: fun, size: 0, crc: :erlang.crc32(<<>>)}

      case unpack(entry.method, data, count) do
        {:ok, count} -> same(entry, count)
        {:halt, count} -> {:halted, count.acc}
        {:error, _} = error -> error
      end
    end
  end

  # ------------------------------------------------------------------------------------------- the central directory

  defp directory(bytes) do
    with at when is_integer(at) <- end_record(bytes),
         <<_::binary-size(^at), "PK", 5, 6, _disks::32, _here::16, count::little-16, length::little-32,
           offset::little-32, _::binary>> <- bytes,
         <<_::binary-size(^offset), records::binary-size(^length), _::binary>> <- bytes do
      {:ok, count, records}
    else
      _ -> {:error, "its directory can't be read"}
    end
  end

  # Where the record that closes its directory is (PK\5\6, then at most a comment); `nil`: none
  defp end_record(bytes) when byte_size(bytes) < 22, do: nil

  defp end_record(bytes) do
    from = if byte_size(bytes) > @tail, do: byte_size(bytes) - @tail, else: 0
    tail = binary_part(bytes, from, byte_size(bytes) - from)
    found = tail |> :binary.matches(<<"PK", 5, 6>>) |> Enum.filter(fn {at, _} -> byte_size(tail) - at >= 22 end)

    case Enum.reverse(found) do
      [] -> nil
      [{at, _length} | _] -> from + at
    end
  end

  defp records(_bytes, _records, 0, acc), do: {:ok, Enum.reverse(acc)}

  defp records(bytes, <<"PK", 1, 2, header::binary-size(42), rest::binary>>, count, acc) do
    <<_versions::32, flags::little-16, method::little-16, _time::32, crc::little-32, compressed::little-32,
      size::little-32, name_size::little-16, extra_size::little-16, comment_size::little-16, _disk_attributes::64,
      offset::little-32>> = header

    with <<_name::binary-size(^name_size), extra::binary-size(^extra_size), _comment::binary-size(^comment_size),
           rest::binary>> <- rest,
         {size, compressed, offset} = zip64(extra, size, compressed, offset),
         {:ok, entry} <- local(bytes, offset, %{flags: flags, method: method, crc: crc, compressed: compressed}) do
      records(bytes, rest, count - 1, [Map.put(entry, :size, size) | acc])
    else
      {:error, _} = error -> error
      _ -> {:error, "its directory can't be read"}
    end
  end

  defp records(_bytes, _records, _count, _acc), do: {:error, "its directory can't be read"}

  # Zip64's extra field (0x0001): the values the record marks as too large for it, in this order
  defp zip64(<<1, 0, length::little-16, data::binary-size(length), _::binary>>, size, compressed, offset) do
    {size, data} = zip64_value(size, data)
    {compressed, data} = zip64_value(compressed, data)
    {offset, _data} = zip64_value(offset, data)
    {size, compressed, offset}
  end

  defp zip64(<<_id::16, length::little-16, _::binary-size(length), rest::binary>>, size, compressed, offset) do
    zip64(rest, size, compressed, offset)
  end

  defp zip64(_extra, size, compressed, offset), do: {size, compressed, offset}

  defp zip64_value(0xFFFF_FFFF, <<value::little-64, rest::binary>>), do: {value, rest}
  defp zip64_value(value, data), do: {value, data}

  # The entry's local header: its name (as Java's reader takes it) and where its data starts
  defp local(bytes, offset, record) do
    case bytes do
      <<_::binary-size(^offset), "PK", 3, 4, _version::16, _flags::16, _method::16, _time::32, _crc::32,
        _compressed::32, _size::32, name_size::little-16, extra_size::little-16, name::binary-size(name_size),
        _extra::binary-size(extra_size), _::binary>> ->
        name = String.replace_invalid(name)

        cond do
          (record.flags &&& 1) == 1 -> {:error, "#{name} is encrypted"}
          record.method not in [0, 8] -> {:error, "#{name}'s method #{record.method} isn't one"}
          true -> {:ok, entry(name, offset + 30 + name_size + extra_size, record)}
        end

      _ ->
        {:error, "an entry's header can't be read"}
    end
  end

  defp entry(name, start, record) do
    %{
      name: name,
      directory: String.ends_with?(name, "/"),
      start: start,
      method: record.method,
      compressed: record.compressed,
      size: 0,
      crc: record.crc
    }
  end

  # --------------------------------------------------------------------------------------------------- its data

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

  # Inflates the input and what is pending, a little at a time (safeInflate), until it needs more input
  defp drain(z, input, count) do
    case safe_inflate(z, input) do
      {:finished, output} ->
        counted(IO.iodata_to_binary(output), count)

      {:continue, output} ->
        with {:ok, count} <- counted(IO.iodata_to_binary(output), count), do: drain(z, [], count)

      :error ->
        {:error, "its data isn't deflated"}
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
    ErlangError -> {:error, "an entry ends early"}
  end

  defp counted(<<>>, count), do: {:ok, count}

  defp counted(data, count) do
    count = %{count | size: count.size + byte_size(data), crc: :erlang.crc32(count.crc, data)}

    case count.fun.(data, count.acc) do
      {:cont, acc} -> {:ok, %{count | acc: acc}}
      {:halt, acc} -> {:halt, %{count | acc: acc}}
    end
  end

  defp same(entry, count) do
    cond do
      count.size != entry.size -> {:error, "invalid entry size of #{entry.name}"}
      count.crc != entry.crc -> {:error, "invalid entry CRC of #{entry.name}"}
      true -> {:ok, count.acc}
    end
  end
end
