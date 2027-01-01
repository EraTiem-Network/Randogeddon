defmodule Randogeddon.Gateway.Apworlds.Versions do
  @moduledoc """
  The APWorlds an upload replaced, kept for the sessions generated with them: by their SHA-256 in `versions`
  (`<data>/apworldversions/<release>/<hash>-<file>`), and in the database where the library is. Also one taken out of
  the library while a session uses it. They go by hand (`Randogeddon.Gateway.Apworlds.Changes.remove/2`), and only
  once no session uses them.

  A run with one of them gets a folder of its own in place of `custom_worlds/` (`lay_out/5`,
  `archipelago/own_worlds.py`).
  """

  alias Randogeddon.Core.Models.ApworldVersion
  alias Randogeddon.Gateway.Apworlds.Library
  alias Randogeddon.Gateway.ApworldZip
  alias Randogeddon.Gateway.KeptLibrary
  alias Randogeddon.Gateway.ProcessUser
  alias Randogeddon.Gateway.WorldHashes

  @parent "apworldversions"
  @hash ~r/\A([0-9a-f]{64})-([^\/]+\.apworld)\z/

  @typedoc "A kept version: its name here, its APWorld's file name and SHA-256."
  @type kept :: %{name: String.t(), file: String.t(), hash: String.t(), path: Path.t()}

  @doc "Its folder in the data directory and the database."
  @spec parent() :: String.t()
  def parent, do: @parent

  @doc "The versions kept for `release`, by file name; none for a release the gateway doesn't have."
  @spec all(Library.config(), String.t()) :: [kept()]
  def all(config, release) do
    with true <- Library.installed?(config, release),
         {:ok, names} <- File.ls(Path.join(config.versions, release)) do
      names |> Enum.flat_map(&kept(config, release, &1)) |> Enum.sort_by(&{&1.file, &1.hash})
    else
      _none -> []
    end
  end

  defp kept(config, release, name) do
    case Regex.run(@hash, name) do
      [_all, hash, file] -> [%{name: name, file: file, hash: hash, path: Path.join([config.versions, release, name])}]
      nil -> []
    end
  end

  @doc "Where `release`'s kept version with SHA-256 `hash` is; `nil`: nowhere."
  @spec path_of(Library.config(), String.t(), String.t()) :: Path.t() | nil
  def path_of(config, release, hash) do
    with %{path: path} <- Enum.find(all(config, release), &(&1.hash == hash)), do: path
  end

  @doc "Keeps `bytes`, the APWorld `file` of `release` as it was; why it can't be."
  @spec keep(Library.config(), String.t(), String.t(), binary()) :: :ok | {:error, String.t()}
  def keep(config, release, file, bytes) do
    name = "#{hash(bytes)}-#{file}"
    dir = Path.join(config.versions, release)
    path = Path.join(dir, name)

    with :ok <- made(File.mkdir_p(dir), name),
         :ok <- made(File.write(path <> ".new", bytes), name),
         :ok <- made(File.rename(path <> ".new", path), name) do
      if config.kept, do: KeptLibrary.keep_apworlds(config.versions, release, [name], @parent), else: :ok
    end
  end

  defp made(:ok, _name), do: :ok
  defp made({:error, reason}, name), do: {:error, "#{name} can't be kept: #{:file.format_error(reason)}"}

  @doc "The kept versions of `release` by their SHA-256 `hashes` go; why they can't. One that isn't there is gone."
  @spec drop(Library.config(), String.t(), [String.t()]) :: :ok | {:error, String.t()}
  def drop(config, release, hashes) do
    gone = Enum.filter(all(config, release), &(&1.hash in hashes))

    with :ok <- dropped(config, release, Enum.map(gone, & &1.name)),
         do: Enum.each(gone, &File.rm(&1.path))
  end

  defp dropped(_config, _release, []), do: :ok
  defp dropped(%{kept: false}, _release, _names), do: :ok
  defp dropped(_config, release, names), do: KeptLibrary.drop_apworlds(release, names, @parent)

  @doc """
  `release`'s kept versions for the admin panel, without the one the library has now; `used`: the sessions by the
  hash of an APWorld they were generated with; `manifest` reads a file's.
  """
  @spec listed(Library.config(), String.t(), %{optional(String.t()) => [String.t()]}, (Path.t() -> map() | nil)) ::
          [ApworldVersion.t()]
  def listed(config, release, used, manifest) do
    for kept <- all(config, release), not current?(config, release, kept) do
      read = manifest.(kept.path) || %{game: nil, version: nil}

      %ApworldVersion{
        file: kept.file,
        release: release,
        hash: kept.hash,
        game: read.game,
        version: read.version,
        size: size(File.stat(kept.path)),
        sessions: used |> Map.get(kept.hash, []) |> Enum.sort()
      }
    end
  end

  defp size({:ok, %File.Stat{size: size}}), do: size
  defp size({:error, _gone}), do: 0

  # Uploaded again since
  defp current?(config, release, kept) do
    case Library.file_of(config, release, kept.file) do
      nil -> false
      path -> WorldHashes.sha256(path) == kept.hash
    end
  end

  @doc """
  Makes `folder`, a run's own worlds: the kept versions `paths`, and of `release`'s `custom_worlds/` everything else (a
  link: its name and its game are none of theirs). While the release is held.
  """
  @spec lay_out(Library.config(), String.t(), [Path.t()], Path.t(), (Path.t() -> map() | nil)) :: :ok
  def lay_out(config, release, paths, folder, manifest \\ &ApworldZip.manifest/1) do
    File.mkdir!(folder)
    own = Map.new(paths, &{file_of(&1), &1})
    games = for path <- paths, %{game: game} when game != nil <- [manifest.(path)], do: game

    Enum.each(own, fn {file, path} ->
      copy = Path.join(folder, file)
      File.cp!(path, copy)
      _ = config.user && ProcessUser.readable(config.user, copy)
    end)

    worlds = Path.expand(Path.join([config.ap_root, release, "custom_worlds"]))

    for name <- File.ls!(worlds),
        String.ends_with?(name, ".apworld") and not Map.has_key?(own, name),
        current = Path.join(worlds, name),
        game_of(manifest.(current)) not in games,
        do: File.ln_s!(current, Path.join(folder, name))

    _ = config.user && ProcessUser.readable(config.user, folder)
    :ok
  end

  defp game_of(%{game: game}), do: game
  defp game_of(nil), do: nil

  @doc "The APWorld's file name of the kept version at `path`."
  @spec file_of(Path.t()) :: String.t()
  def file_of(path) do
    <<_hash::binary-size(64), "-", file::binary>> = Path.basename(path)
    file
  end

  @doc "The SHA-256 of an APWorld's `bytes` (hex)."
  @spec hash(binary()) :: String.t()
  def hash(bytes), do: Base.encode16(:crypto.hash(:sha256, bytes), case: :lower)
end
