defmodule Randogeddon.Tracker.Sessions.PackFiles do
  @moduledoc """
  The tracker packs the gateway prepared, as the live sessions' background rounds read them (TrackerPacks.kt's
  `TrackerPackFiles.all`): from the data directory (`trackerpacks/<id>/pack.json`, mounted read-only), each file read
  again only once it changed (by its modification time and size, kept by the caller), one whose file doesn't read
  (or is larger than 64 MiB) left out. The packs in use: one per game, the first by ID (as for the maps). The packs'
  routes (their maps, images and items) come with a later step.
  """

  alias Randogeddon.Core.Models.PreparedPack

  @max_bytes 64 * 1024 * 1024

  @typedoc "What was read of each pack's directory: its file's time and size, and the pack (`nil`: unreadable)."
  @type read :: %{optional(String.t()) => {integer(), integer(), PreparedPack.t() | nil}}

  @doc "The packs in use, by game, under `root`; with what was read (`read` before, for the next call)."
  @spec in_use(Path.t(), read()) :: {%{optional(String.t()) => PreparedPack.t()}, read()}
  def in_use(root, read) do
    now = for dir <- dirs(root), into: %{}, do: {dir, load(Path.join([root, dir, "pack.json"]), Map.get(read, dir))}

    packs =
      now
      |> Enum.flat_map(fn {_dir, {_time, _size, pack}} -> if pack, do: [pack], else: [] end)
      |> Enum.sort_by(& &1.id)
      |> Enum.filter(&(&1.in_use and is_binary(&1.game)))
      |> Enum.reduce(%{}, fn pack, by_game -> Map.put_new(by_game, pack.game, pack) end)

    {packs, now}
  end

  @doc "A pack's directory name, as the gateway makes them."
  @spec pack_id?(String.t()) :: boolean()
  def pack_id?(name), do: Regex.match?(~r/\A[A-Za-z0-9][A-Za-z0-9._-]{0,119}\z/, name)

  defp dirs(root) do
    case File.ls(root) do
      {:ok, names} -> Enum.filter(names, &(pack_id?(&1) and directory?(Path.join(root, &1))))
      {:error, _none} -> []
    end
  end

  defp directory?(path), do: match?({:ok, %File.Stat{type: :directory}}, File.lstat(path))

  defp load(file, before) do
    case File.lstat(file, time: :posix) do
      {:ok, %File.Stat{type: :regular, mtime: time, size: size}} -> same_or_read(file, time, size, before)
      _none -> {0, 0, nil}
    end
  end

  defp same_or_read(_file, time, size, {time, size, _pack} = before), do: before
  defp same_or_read(_file, time, size, _before) when size > @max_bytes, do: {time, size, nil}

  defp same_or_read(file, time, size, _before) do
    with {:ok, text} <- File.read(file),
         {:ok, %PreparedPack{} = pack} <- PreparedPack.from_json(text) do
      {time, size, pack}
    else
      _unreadable -> {time, size, nil}
    end
  end
end
