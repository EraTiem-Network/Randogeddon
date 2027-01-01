defmodule Randogeddon.Gateway.WorldHashes do
  @moduledoc """
  The APWorlds a seed was generated with, by their SHA-256: a spoiler log's later levels are generated only with the
  very same, another version would place differently. An APWorld of the library by its file's hash; the World Locks and
  the Lockageddon the image brings among a release's own worlds (`worlds/world_locks.apworld`, `worlds/lockageddon`)
  by a hash of their Python files and manifest (`bundled/2`), under the names `bundled_world_locks/0` and
  `bundled_lockageddon/0`.
  A seed of before that keeps none counts as made with the ones there are.

  The library's files come through the generator's seam (`Randogeddon.Gateway.Generator.Apworlds`), from the
  APWorld library (`Randogeddon.Gateway.Apworlds`).
  """

  @bundled_world_locks "World Locks (bundled with the gateway)"
  @bundled_lockageddon "Lockageddon (bundled with the gateway)"

  @doc "Where a seed's state keeps the World Locks APWorld the image brings."
  @spec bundled_world_locks() :: String.t()
  def bundled_world_locks, do: @bundled_world_locks

  @doc "Where a seed's state keeps the Lockageddon the image brings (new seeds with locks are made with it)."
  @spec bundled_lockageddon() :: String.t()
  def bundled_lockageddon, do: @bundled_lockageddon

  @doc "`file`'s SHA-256, in hex, read a part at a time (an APWorld can be large); raises where it can't be read."
  @spec sha256(Path.t()) :: String.t()
  def sha256(file) do
    file
    |> File.stream!(64 * 1024)
    |> Enum.reduce(:crypto.hash_init(:sha256), &:crypto.hash_update(&2, &1))
    |> :crypto.hash_final()
    |> Base.encode16(case: :lower)
  end

  @doc """
  A SHA-256 of the bundled world `which` in the release's directory `home`: its Python files and its manifest
  (`archipelago.json`) by their paths in it, each name and content followed by a zero byte (not its compiled files,
  which every image build makes anew, nor its docs); `nil`: the release has none. Links aren't followed. The same for a
  folder and for the `.apworld` made of it, where the release has that.
  """
  @spec bundled(Path.t(), :world_locks | :lockageddon) :: String.t() | nil
  def bundled(home, which) do
    folder = Path.join(home, folder_of(which))

    case File.lstat(folder) do
      {:ok, %File.Stat{type: :directory}} -> folder_hash(folder)
      _ -> apworld_hash(folder <> ".apworld", Path.basename(folder) <> "/")
    end
  end

  # Its entries below its top folder `top`, as the folder's files
  defp apworld_hash(apworld, top) do
    case :zip.unzip(String.to_charlist(apworld), [:memory]) do
      {:ok, entries} ->
        entries
        |> Map.new(fn {name, content} -> {String.replace_prefix(to_string(name), top, ""), content} end)
        |> hash_of_files()

      {:error, _reason} ->
        nil
    end
  end

  defp folder_of(:world_locks), do: "worlds/world_locks"
  defp folder_of(:lockageddon), do: "worlds/lockageddon"

  defp folder_hash(folder) do
    folder
    |> regular_files("")
    |> Enum.filter(&hashed?/1)
    |> Map.new(&{&1, File.read!(Path.join(folder, &1))})
    |> hash_of_files()
  end

  defp hash_of_files(files) do
    files
    |> Enum.filter(fn {name, _content} -> hashed?(name) end)
    |> Enum.sort()
    |> Enum.reduce(:crypto.hash_init(:sha256), fn {name, content}, digest ->
      :crypto.hash_update(digest, [name, 0, content, 0])
    end)
    |> :crypto.hash_final()
    |> Base.encode16(case: :lower)
  end

  defp hashed?(name) do
    (String.ends_with?(name, ".py") or name == "archipelago.json") and "__pycache__" not in String.split(name, "/")
  end

  # The regular files below folder (not through a link), by their paths in it
  defp regular_files(folder, relative) do
    case File.ls(Path.join(folder, relative)) do
      {:ok, names} -> Enum.flat_map(names, &entry(folder, join(relative, &1)))
      {:error, _} -> []
    end
  end

  defp entry(folder, relative) do
    case File.lstat(Path.join(folder, relative)) do
      {:ok, %File.Stat{type: :regular}} -> [relative]
      {:ok, %File.Stat{type: :directory}} -> regular_files(folder, relative)
      _ -> []
    end
  end

  defp join("", name), do: name
  defp join(relative, name), do: relative <> "/" <> name

  @doc """
  The hash of `name` as a seed's state keeps it, for release `version` (its directory `home`) as it is now: a bundled
  world's (`bundled/2`), or the library's file of that name (`file_of`, the seam's `file_of/2`); `nil`: none.
  """
  @spec hash_of(Path.t(), String.t(), (String.t() -> Path.t() | nil)) :: String.t() | nil
  def hash_of(home, name, file_of) do
    case name do
      @bundled_world_locks -> bundled(home, :world_locks)
      @bundled_lockageddon -> bundled(home, :lockageddon)
      file -> file |> file_of.() |> file_hash()
    end
  end

  defp file_hash(nil), do: nil
  defp file_hash(path), do: sha256(path)

  @doc """
  The APWorlds a seed was generated with (`hashes`: name to SHA-256) for release `version` (its directory `home`), by
  the seam `apworlds`: `{:ok, []}` where the release has the very same now, else the kept versions a run of it needs in
  their place (`lay_out/3`); `{:error, name}`: one is another now, and wasn't kept.
  """
  @spec chosen(module(), String.t(), Path.t(), %{optional(String.t()) => String.t()}) ::
          {:ok, [Path.t()]} | {:error, String.t()}
  def chosen(apworlds, version, home, hashes) do
    Enum.reduce_while(hashes, {:ok, []}, fn {name, hash}, {:ok, paths} ->
      case hash_of(home, name, &apworlds.file_of(version, &1)) == hash || apworlds.version_of(version, hash) do
        true -> {:cont, {:ok, paths}}
        nil -> {:halt, {:error, name}}
        path -> {:cont, {:ok, [path | paths]}}
      end
    end)
  end
end
