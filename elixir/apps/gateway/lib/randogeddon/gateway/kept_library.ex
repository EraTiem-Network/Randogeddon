defmodule Randogeddon.Gateway.KeptLibrary do
  @moduledoc """
  The uploaded APWorlds and tracker packs in the database (`Randogeddon.Core.Stores.LibraryFiles`), which holds them:
  the folders `apworlds/<release>/` and `trackerpacks/<id>/` are the working copies. Of a pack only what can't be made
  from its zip is kept beside it: its game, variant and use (`Randogeddon.Gateway.PackFolder.setting/1`).

  The packs as prepared are there too, for the tracker (`give_pack/2`, `Randogeddon.Core.Stores.PreparedPacks`).

  A change is only made when the database took it. At the gateway's start (`sync_apworlds/1`, `sync_packs/1`) a file
  the database has is put into the folder where it is missing or differs; one only the folder has is taken into the
  database. A pack put back is prepared by `Randogeddon.Gateway.TrackerPacks.refresh/1`, which runs next.
  """

  require Logger

  alias Randogeddon.Core.Models.PreparedPack
  alias Randogeddon.Core.Stores.LibraryFiles
  alias Randogeddon.Core.Stores.PreparedPacks
  alias Randogeddon.Gateway.PackFolder
  alias Randogeddon.Gateway.PackReader
  alias Randogeddon.Gateway.SharedFolder

  @apworlds "apworlds"
  @packs "trackerpacks"
  # The most one APWorld is read of (an upload's limit; one of before may have been put there by hand)
  @max_apworld 1024 * 1024 * 1024
  # The most a pack's image is read of (one of its maps' at most; the sheets are smaller)
  @max_image PackReader.max_pack_image()

  # ------------------------------------------------------------------------------------------------- the APWorlds

  @doc """
  The files `names` of `release` in the APWorld library `root` (or `parent`'s: the versions replaced) as they are now: into the database, or out of it
  where the folder has none. All of them, or why none.
  """
  @spec keep_apworlds(Path.t(), String.t(), [String.t()], String.t()) :: :ok | {:error, String.t()}
  def keep_apworlds(root, release, names, parent \\ @apworlds) do
    change(for name <- names, do: {folder(parent, release), name, apworld(root, "#{release}/#{name}")})
  end

  defp apworld(root, path), do: if(SharedFolder.file(root, path), do: reader(root, path, @max_apworld))

  @doc "The files `names` of `release` out of the database; or why not."
  @spec drop_apworlds(String.t(), [String.t()], String.t()) :: :ok | {:error, String.t()}
  def drop_apworlds(release, names, parent \\ @apworlds),
    do: change(for name <- names, do: {folder(parent, release), name, nil})

  @doc "Brings the APWorld library `root` and the database together (see above); what can't be is logged and stays."
  @spec sync_apworlds(Path.t(), String.t()) :: :ok
  def sync_apworlds(root, parent \\ @apworlds) do
    together("The APWorlds", fn ->
      File.mkdir_p!(root)
      kept = LibraryFiles.all(parent)
      Enum.each(Enum.uniq(Map.keys(kept) ++ folders(root)), &release_together(root, &1, kept[&1] || %{}, parent))
    end)
  end

  defp release_together(root, release, kept, parent),
    do: together("The APWorlds of #{release}", fn -> sync_release(root, release, kept, parent) end)

  defp folders(root) do
    case SharedFolder.list(root, "") do
      {:ok, entries} -> for {name, %{type: :directory}} <- entries, do: name
      {:error, _reason} -> []
    end
  end

  defp sync_release(root, release, kept, parent) do
    ok!(SharedFolder.folder(root, release))
    folder = folder(parent, release)

    restored =
      for {name, %{hash: hash}} <- kept, SharedFolder.sha256(root, "#{release}/#{name}", @max_apworld) != hash do
        restore(root, "#{release}/#{name}", folder, name)
      end

    log(length(restored), "APWorld files of #{release} written anew from the database")

    # Its marker (`.from`) only with its APWorld
    missing =
      for {name, _attributes} <- SharedFolder.files(root, release),
          apworld = String.replace_suffix(name, ".from", ""),
          String.ends_with?(apworld, ".apworld"),
          not Map.has_key?(kept, apworld),
          do: name

    if missing != [], do: ok!(keep_apworlds(root, release, missing, parent))
    log(length(missing), "APWorld files of #{release} taken into the database")
  end

  # --------------------------------------------------------------------------------------------- the tracker packs

  @doc "Pack `pack.id`'s zip and its setting into the database; or why not."
  @spec keep_pack(PreparedPack.t(), binary()) :: :ok | {:error, String.t()}
  def keep_pack(pack, zip), do: change([{folder(@packs, pack.id), "pack.zip", bytes(zip)}, setting(pack)])

  @doc "The settings of `packs` into the database, all of them; or why none."
  @spec keep_settings([PreparedPack.t()]) :: :ok | {:error, String.t()}
  def keep_settings(packs), do: change(Enum.map(packs, &setting/1))

  defp setting(pack) do
    {folder(@packs, pack.id), "pack.json", pack |> PackFolder.setting() |> PreparedPack.to_json() |> bytes()}
  end

  @doc "Pack `id` out of the database, its zip, its setting and what the tracker has of it; or why not."
  @spec drop_pack(String.t()) :: :ok | {:error, String.t()}
  def drop_pack(id) do
    with :ok <- change([{folder(@packs, id), "pack.zip", nil}, {folder(@packs, id), "pack.json", nil}]),
         do: taken(fn -> PreparedPacks.delete(id) end)
  end

  @doc "Pack `id` as it is prepared in `dir` now, to the tracker; or why the database didn't take it."
  @spec give_pack(Path.t(), String.t()) :: :ok | {:error, String.t()}
  def give_pack(dir, id) do
    taken(fn ->
      with {:ok, json} <- SharedFolder.read(dir, "#{id}/pack.json", PackFolder.max_json()),
           {:ok, pack} <- PreparedPack.from_json(json) do
        PreparedPacks.put(id, json, Map.new(images(pack), &{&1, reader(dir, "#{id}/#{&1}", @max_image)}))
      end
    end)
  end

  defp images(pack) do
    sheets = if pack.items, do: Enum.map(pack.items.sheets, & &1.file), else: []
    for(%{image: image} when image != nil <- pack.maps, do: image) ++ sheets
  end

  @doc "Brings the packs in `dir` and the database together (see above); what can't be is logged and stays."
  @spec sync_packs(Path.t()) :: :ok
  def sync_packs(dir) do
    together("The tracker packs", fn ->
      kept = LibraryFiles.all(@packs)
      given = PreparedPacks.heads()
      ids = Enum.uniq(Map.keys(kept) ++ PackFolder.ids(dir))
      Enum.each(ids, &pack_together(dir, &1, kept[&1], given[&1]))
      Enum.each(Map.keys(given) -- ids, &PreparedPacks.delete/1)
    end)
  end

  defp pack_together(dir, id, kept, given) do
    together("Tracker pack #{id}", fn ->
      _ = sync_pack(dir, id, kept)
      give_changed(dir, id, given)
    end)
  end

  # The tracker has another state of it, or none. One put back isn't prepared yet: it gets that once it is
  defp give_changed(dir, id, given) do
    with %PreparedPack{reader: reader} when reader > 0 <- PackFolder.read(dir, id),
         true <- SharedFolder.sha256(dir, "#{id}/pack.json", PackFolder.max_json()) != given do
      ok!(give_pack(dir, id))
      Logger.info("Tracker pack #{id} given to the tracker")
    end
  end

  defp sync_pack(dir, id, nil) do
    with %PreparedPack{} = pack <- PackFolder.read(dir, id),
         {:ok, zip} <- SharedFolder.read(dir, "#{id}/pack.zip", PackReader.max_pack_bytes()) do
      ok!(keep_pack(pack, zip))
      Logger.info("Tracker pack #{id} taken into the database")
    end
  end

  defp sync_pack(dir, id, %{"pack.zip" => %{hash: hash}}) do
    {:ok, setting} = folder(@packs, id) |> LibraryFiles.read("pack.json") |> PreparedPack.from_json()
    ok!(SharedFolder.folder(dir, id))
    same = SharedFolder.sha256(dir, "#{id}/pack.zip", PackReader.max_pack_bytes()) == hash
    if not same, do: restore(dir, "#{id}/pack.zip", folder(@packs, id), "pack.zip")

    case PackFolder.read(dir, id) do
      %PreparedPack{} = pack when same -> as_set(dir, pack, setting)
      _missing_or_other -> put_back(dir, setting)
    end
  end

  # Its maps and images are made from its zip again (`reader` 0: by an older reader)
  defp put_back(dir, setting) do
    PackFolder.write(dir, setting)
    Logger.info("Tracker pack #{setting.id} written anew from the database")
  end

  defp as_set(dir, pack, setting) do
    set = Map.take(setting, [:game, :variant, :in_use])

    if Map.take(pack, [:game, :variant, :in_use]) != set do
      PackFolder.write(dir, pack |> Map.merge(set) |> Map.put(:reader, 0))
      Logger.info("Tracker pack #{pack.id} set as in the database")
    end
  end

  # ------------------------------------------------------------------------------------------------- both

  defp folder(parent, name), do: "#{parent}/#{name}"

  defp bytes(bytes), do: fn acc, fun -> {:ok, fun.(bytes, acc)} end
  defp reader(root, path, max), do: fn acc, fun -> SharedFolder.reduce(root, path, max, acc, fun) end

  defp change(files), do: taken(fn -> LibraryFiles.change(files) end)

  defp taken(change) do
    case change.() do
      :ok -> :ok
      {:error, reason} -> {:error, "a file can't be read (#{inspect(reason)})"}
    end
  rescue
    error -> {:error, "the database didn't take it: #{Exception.message(error)}"}
  end

  defp restore(root, path, folder, name) do
    copy = fn writer -> LibraryFiles.reduce(folder, name, nil, fn part, _acc -> writer.(part) end) end
    ok!(SharedFolder.write(root, path, copy))
  end

  defp together(what, fun) do
    _ = fun.()
    :ok
  rescue
    error -> Logger.warning("#{what} can't be compared with the database: #{Exception.message(error)}")
  end

  defp log(0, _what), do: :ok
  defp log(count, what), do: Logger.info("#{count} #{what}")

  defp ok!(:ok), do: :ok
  defp ok!({:error, why}) when is_binary(why), do: raise(why)
  defp ok!({:error, reason}), do: raise(inspect(reason))
end
