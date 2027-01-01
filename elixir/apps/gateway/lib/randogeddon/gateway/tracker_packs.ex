defmodule Randogeddon.Gateway.TrackerPacks do
  @moduledoc """
  The tracker packs (PopTracker packs, uploaded in the admin panel): each in a directory of its own under `dir`
  (`trackerpacks/<id>/`), with its zip as uploaded (`pack.zip`), the map images of its variant in use (`maps/`, under
  names of our own), the sheets of its item images (`items/`, made by `sprites`) and what the tracker reads
  (`pack.json`, a `Randogeddon.Core.Models.PreparedPack`): its maps with their places and each place's checks as
  Archipelago's location names, matched with its game's locations (`locations`, name to ID), and its item grid
  (`Randogeddon.Gateway.PackItemsReader`). Written when a pack is uploaded, and again when its game or variant changes
  or an older reader prepared it (`refresh/1`); each file beside its place first and moved there then
  (`Randogeddon.Gateway.SharedFolder`). The tracker gets it through the database (`KeptLibrary.give_pack/2`). One
  change at a time; at most one pack in use per game.

  This GenServer is the lock: a change asks it for its turn (`:lock`, queued in order), is made by the caller, and gives
  the turn back; a caller that ends gives it back too. It also keeps what each pack's `pack.json` says of its use
  (`in_use/2`), which is answered while a change is made.

  Options (`option/0`): `dir` (required), `games` (a function: the games a pack can be for, `t:games/0`; default
  none), `locations` (a function of a game: `{:ok, name_to_id}` or `{:error, why}`; default none can be read),
  `sprites` (a `t:Randogeddon.Gateway.PackSprites.baker/0`; default `PackSprites.none/2`), `clock` (ms),
  `refresh_at_start` (the packs as the database has them, then `refresh/1`, once started, in a task of its own: the
  gateway's start), `kept` (in the database too, default not: `Randogeddon.Gateway.KeptLibrary`), `name`.

  The copy PopTracker runs a pack on is `run_copy/3`, written by `Randogeddon.Gateway.PackRunCopy`.
  """

  use GenServer

  require Logger

  alias Randogeddon.Core.ImageHeaders
  alias Randogeddon.Core.Models.PackItems
  alias Randogeddon.Core.Models.PreparedPack
  alias Randogeddon.Core.Models.TrackerPackInfo
  alias Randogeddon.Core.Models.TrackerPackList
  alias Randogeddon.Core.Models.TrackerPackResult
  alias Randogeddon.Core.Models.TrackerPackSetting
  alias Randogeddon.Core.Models.TrackerPackUpload
  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.KeptLibrary
  alias Randogeddon.Gateway.PackFolder
  alias Randogeddon.Gateway.PackItemsReader
  alias Randogeddon.Gateway.PackReader
  alias Randogeddon.Gateway.PackReader.PackError
  alias Randogeddon.Gateway.PackRunCopy
  alias Randogeddon.Gateway.PackSprites
  alias Randogeddon.Gateway.ProcessUser
  alias Randogeddon.Gateway.SharedFolder

  @typedoc """
  The games a tracker pack can be for: those of `release`, the newest (new sessions are made with it); `problem`: why
  there are none.
  """
  @type games :: %{release: String.t() | nil, games: [String.t()], problem: String.t() | nil}

  @typedoc """
  The pack in use for a game, as PopTracker runs it: its ID, its variant, whether that follows Archipelago
  (`autotracking`), and which preparation of it.
  """
  @type pack_in_use :: %{id: String.t(), variant: String.t(), autotracking: boolean(), stamp: String.t()}

  # The flags of a variant PopTracker connects to Archipelago (its src/core/autotracker.h)
  @autotracking ["ap", "apmanual"]

  @type option ::
          {:dir, Path.t()}
          | {:games, (-> games())}
          | {:locations, (String.t() -> {:ok, %{optional(String.t()) => integer()}} | {:error, String.t()})}
          | {:sprites, PackSprites.baker()}
          | {:clock, (-> integer())}
          | {:refresh_at_start, boolean()}
          | {:kept, boolean()}
          | {:name, GenServer.name()}

  @doc "The tracker packs of `opts[:dir]`."
  @spec start_link([option()]) :: GenServer.on_start()
  def start_link(opts) do
    case Keyword.fetch(opts, :name) do
      {:ok, name} -> GenServer.start_link(__MODULE__, opts, name: name)
      :error -> GenServer.start_link(__MODULE__, opts)
    end
  end

  @doc "A pack's directory name: its `package_uid` (else its name) and its version, only `A-Z a-z 0-9 . _ -`."
  @spec pack_id(PackReader.Contents.manifest()) :: String.t()
  def pack_id(manifest) do
    base = (manifest.uid || manifest.name) |> safe() |> String.slice(0, 80)
    base = if base == "", do: "pack", else: base
    version = if manifest.version, do: manifest.version |> safe() |> String.slice(0, 30)
    if version in [nil, ""], do: base, else: base <> "-" <> version
  end

  defp safe(text) do
    ~r/[^A-Za-z0-9._-]+/ |> Regex.replace(text, "_") |> then(&Regex.replace(~r/\A[._-]+|[._-]+\z/, &1, ""))
  end

  @doc "The installed game named as a pack's `game_name` says: exactly, else ignoring case; `nil`: none."
  @spec suggestion(String.t() | nil, [String.t()]) :: String.t() | nil
  def suggestion(nil, _games), do: nil

  def suggestion(game_name, games) do
    wanted = String.trim(game_name)
    lower = String.downcase(wanted)

    cond do
      wanted == "" -> nil
      wanted in games -> wanted
      true -> Enum.find(games, &(String.downcase(&1) == lower))
    end
  end

  # ------------------------------------------------------------------------------------------------- the calls

  @doc "The packs; the ones an older reader prepared are prepared again first (`refresh/1`)."
  @spec list(GenServer.server()) :: TrackerPackList.t()
  def list(server) do
    server
    |> locked(fn config ->
      installed = installed(config)
      _ = refresh(config, installed)
      list_of(config, installed)
    end)
    |> as_list()
  end

  @doc """
  Prepares again each pack an older reader prepared (its `reader` below `PackReader.reader/0`) from its zip, with its
  assignment as it is (its game, variant and use): at the gateway's start and each time the packs are listed. Its new
  file is written only where its checks could be matched (its game's locations read; or there is no game to match
  with): else, as on any other failure, it keeps the one it has and is tried again the next time. The number prepared
  again.
  """
  @spec refresh(GenServer.server()) :: non_neg_integer()
  def refresh(server), do: server |> locked(&refresh(&1, nil)) |> as_count()

  @doc """
  Takes an uploaded pack: checked and read (`PackReader.read_pack/1`), kept and prepared, not in use. Its game is
  suggested by its `game_name` (and its checks counted with that game) until the Administrator sets one. One of the
  same ID is only replaced with `replace` (its game and variant stay, it is out of use until switched on again).
  """
  @spec upload(GenServer.server(), TrackerPackUpload.t()) :: TrackerPackResult.t()
  def upload(server, %TrackerPackUpload{} = upload), do: server |> locked(&take(&1, upload)) |> as_result()

  @doc """
  Sets pack `id`'s game, variant and use: prepared again where its variant or the game its checks are matched with
  changes (or they weren't matched yet), else only its game and use written. In use, it takes every other pack of its
  game out of use. `{:error, why}` for a change that can't be made.
  """
  @spec set(GenServer.server(), String.t(), TrackerPackSetting.t()) :: {:ok, TrackerPackList.t()} | {:error, String.t()}
  def set(server, id, %TrackerPackSetting{} = setting) do
    server |> locked(fn config -> problem(fn -> set_pack(config, id, setting) end) end) |> as_change()
  end

  @doc "Deletes pack `id` with its directory; `{:error, why}` where there is none."
  @spec delete(GenServer.server(), String.t()) :: {:ok, TrackerPackList.t()} | {:error, String.t()}
  def delete(server, id) do
    server |> locked(fn config -> problem(fn -> delete_pack(config, id) end) end) |> as_change()
  end

  defp delete_pack(config, id) do
    _ = require_pack(config, id)
    # From the database first: a pack only the folder has would be taken into it again
    kept!(config, "#{id} can't be deleted", fn -> KeptLibrary.drop_pack(id) end)
    ok!(SharedFolder.delete(config.dir, id), "#{id} can't be deleted")
    Logger.info("Tracker pack #{id} deleted")
    list_of(config, installed(config))
  end

  @doc """
  The pack in use for `game` (by the packs' `pack.json`, each read again only once it changed: the slot's map is asked
  for every few seconds); `nil`: none. Answered while a change is made (the one before it, or this one).
  """
  @spec in_use(GenServer.server(), String.t()) :: pack_in_use() | nil
  def in_use(server, game) do
    {dir, uses} = GenServer.call(server, :uses)
    ids = PackFolder.ids(dir)
    uses = Map.take(uses, ids)

    {found, uses} =
      Enum.reduce_while(ids, {nil, uses}, fn id, {nil, uses} ->
        case use_of(dir, id, uses) do
          nil -> {:cont, {nil, uses}}
          {%{in_use: true, game: ^game} = use, uses} -> {:halt, {in_use_of(id, use), uses}}
          {_use, uses} -> {:cont, {nil, uses}}
        end
      end)

    GenServer.cast(server, {:uses, uses})
    found
  end

  defp in_use_of(id, use) do
    stamp = "#{div(use.mtime, 1_000_000)}-#{use.size}"
    %{id: id, variant: use.variant, autotracking: use.autotracking, stamp: stamp}
  end

  defp use_of(dir, id, uses) do
    case SharedFolder.file(dir, "#{id}/pack.json") do
      nil ->
        nil

      %{mtime: mtime, size: size} ->
        case uses[id] do
          %{mtime: ^mtime, size: ^size} = use -> {use, uses}
          _other -> read_use(dir, id, mtime, size, uses)
        end
    end
  end

  defp read_use(dir, id, mtime, size, uses) do
    with %PreparedPack{} = pack <- PackFolder.read(dir, id) do
      flags = for %{key: key, flags: flags} <- pack.variants, key == pack.variant, flag <- flags, do: flag
      use = %{mtime: mtime, size: size, game: pack.game, in_use: pack.in_use, variant: pack.variant}
      use = Map.put(use, :autotracking, Enum.any?(flags, &(&1 in @autotracking)))
      {use, Map.put(uses, id, use)}
    end
  end

  # ------------------------------------------------------------------------------------------------- the run copy

  @doc """
  The copy PopTracker runs `pack` on (`Randogeddon.Gateway.PackRunCopy`), in `copies`: one per pack, variant,
  `PackReader.reader/0` and `PackRunCopy.revision/0`, written once and used again while the pack's preparation is the
  same (its `stamp`), written anew once it was prepared again, or an earlier revision wrote it. The copies of the
  pack's other variants, preparations and revisions go then. Readable by Archipelago's user (the application's
  `:process_user`; `run_copy/4` names it), who runs it. One copy is written at a time, beside the changes (a lock of its
  own). `{:error, why}` where it can't be written.
  """
  @spec run_copy(GenServer.server(), pack_in_use(), Path.t()) :: {:ok, Path.t()} | {:error, String.t()}
  def run_copy(server, pack, copies), do: run_copy(server, pack, copies, Application.get_env(:gateway, :process_user))

  @doc "As `run_copy/3`, readable by `user` (`nil`: the gateway's own)."
  @spec run_copy(GenServer.server(), pack_in_use(), Path.t(), ProcessUser.t() | nil) ::
          {:ok, Path.t()} | {:error, String.t()}
  def run_copy(server, pack, copies, user) do
    dir = GenServer.call(server, :dir)
    copies = Path.expand(copies)
    lock = {{__MODULE__, :run_copy, copies}, self()}

    case :global.trans(lock, fn -> copy(dir, pack, copies, user) end, [node()], :infinity) do
      {:ok, path} -> {:ok, path}
      {:error, why} -> {:error, why}
      :aborted -> {:error, "the run copies' lock wasn't given"}
    end
  end

  defp copy(dir, pack, copies, user) do
    File.mkdir_p!(copies)
    variant = Regex.replace(~r/[^A-Za-z0-9._-]+/, pack.variant, "_")
    # `~` is in no pack's ID: the copies of one pack are known by their start
    name = "#{pack.id}~#{variant}~r#{PackReader.reader()}~c#{PackRunCopy.revision()}"
    dest = Path.join(copies, name)
    stamp = Path.join(dest, ".randogeddon-stamp")

    if File.regular?(stamp) and File.read(stamp) == {:ok, pack.stamp} do
      {:ok, dest}
    else
      write_copy(dir, pack, dest)
      File.write!(stamp, pack.stamp)
      _ = if user, do: readable(user, dest)

      # The copies of the pack's earlier preparations
      _ =
        for other <- File.ls!(copies), String.starts_with?(other, pack.id <> "~"), other != name do
          _ = File.rm_rf(Path.join(copies, other))
        end

      variant_name = if pack.variant == "", do: "-", else: pack.variant
      Logger.info("Tracker pack #{pack.id}: PopTracker's copy of variant #{variant_name} written")
      {:ok, dest}
    end
  rescue
    e -> {:error, Exception.message(e)}
  end

  defp write_copy(dir, pack, dest) do
    bytes = read_zip(%{dir: dir}, pack.id)
    contents = PackReader.read_pack!(bytes)

    # The codes its item grid's cells name: PopTracker is asked how each looks
    items =
      case PackFolder.read(dir, pack.id) do
        %PreparedPack{items: %PackItems{items: items}} -> Enum.map(items, & &1.code)
        _other -> []
      end

    sections = PackReader.layout(contents, pack.variant, nil).sections
    PackRunCopy.write(bytes, contents.root, pack.variant, sections, dest, items)
  end

  defp readable(user, dest) do
    for path <- [dest | Path.wildcard(Path.join(dest, "**"), match_dot: true)], do: ProcessUser.readable(user, path)
  end

  # ------------------------------------------------------------------------------------------------- the lock

  @spec init([option()]) :: {:ok, map(), {:continue, :refresh}} | {:ok, map()}
  @impl true
  def init(opts) do
    dir = opts |> Keyword.fetch!(:dir) |> Path.expand()
    _ = File.mkdir_p(dir)

    config = %{
      dir: dir,
      games: Keyword.get(opts, :games, fn -> %{release: nil, games: [], problem: "no games are listed"} end),
      locations: Keyword.get(opts, :locations, fn _game -> {:error, "no locations are given"} end),
      sprites: Keyword.get(opts, :sprites, &PackSprites.none/2),
      clock: Keyword.get(opts, :clock, fn -> System.system_time(:millisecond) end),
      kept: Keyword.get(opts, :kept, false)
    }

    state = %{config: config, uses: %{}, holder: nil, queue: :queue.new()}
    if Keyword.get(opts, :refresh_at_start, false), do: {:ok, state, {:continue, :refresh}}, else: {:ok, state}
  end

  @spec handle_continue(:refresh, map()) :: {:noreply, map()}
  @impl true
  def handle_continue(:refresh, %{config: config} = state) do
    # Its turn is the first: nobody changes a pack before it is as the database has it
    {:ok, pid} =
      Task.start(fn ->
        _ = if config.kept, do: KeptLibrary.sync_packs(config.dir)
        refresh(config, nil)
      end)

    {:noreply, %{state | holder: {pid, Process.monitor(pid)}}}
  end

  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()} | {:noreply, map()}
  @impl true
  def handle_call(:lock, {pid, _tag}, %{holder: nil} = state) do
    {:reply, {:ok, state.config}, %{state | holder: {pid, Process.monitor(pid)}}}
  end

  def handle_call(:lock, from, state), do: {:noreply, %{state | queue: :queue.in(from, state.queue)}}
  def handle_call(:uses, _from, state), do: {:reply, {state.config.dir, state.uses}, state}
  def handle_call(:dir, _from, state), do: {:reply, state.config.dir, state}

  @spec handle_cast(term(), map()) :: {:noreply, map()}
  @impl true
  def handle_cast({:unlock, pid}, %{holder: {pid, ref}} = state) do
    Process.demonitor(ref, [:flush])
    {:noreply, next(%{state | holder: nil})}
  end

  def handle_cast({:unlock, _pid}, state), do: {:noreply, state}
  def handle_cast({:uses, uses}, state), do: {:noreply, %{state | uses: uses}}

  @spec handle_info(term(), map()) :: {:noreply, map()}
  @impl true
  def handle_info({:DOWN, ref, :process, _down, _reason}, %{holder: {_holder, ref}} = state) do
    {:noreply, next(%{state | holder: nil})}
  end

  def handle_info(_message, state), do: {:noreply, state}

  # The turn to the next caller waiting that is still there
  defp next(state) do
    case :queue.out(state.queue) do
      {:empty, _queue} ->
        state

      {{:value, {pid, _tag} = from}, queue} ->
        if Process.alive?(pid) do
          GenServer.reply(from, {:ok, state.config})
          %{state | queue: queue, holder: {pid, Process.monitor(pid)}}
        else
          next(%{state | queue: queue})
        end
    end
  end

  defp locked(server, fun) do
    {:ok, config} = GenServer.call(server, :lock, :infinity)

    try do
      fun.(config)
    after
      GenServer.cast(server, {:unlock, self()})
    end
  end

  # What a call through the lock gives back, as each call says (`locked/2` serves them all)
  defp as_list(%TrackerPackList{} = list), do: list
  defp as_count(count) when is_integer(count) and count >= 0, do: count
  defp as_result(%TrackerPackResult{} = result), do: result
  defp as_change({:ok, %TrackerPackList{}} = ok), do: ok
  defp as_change({:error, why} = error) when is_binary(why), do: error

  # A `PackError` raised by `fun` as `{:error, why}`; else `{:ok, its result}`
  defp problem(fun) do
    {:ok, fun.()}
  rescue
    e in PackError -> {:error, e.message}
  end

  # --------------------------------------------------------------------------------------------- the changes

  defp installed(config) do
    config.games.()
  rescue
    e -> %{release: nil, games: [], problem: Exception.message(e)}
  end

  defp refresh(config, known) do
    reader = PackReader.reader()
    stale = config.dir |> PackFolder.all() |> Enum.filter(&(&1.reader < reader))
    if stale == [], do: 0, else: refresh_stale(config, stale, known || installed(config))
  end

  defp refresh_stale(config, stale, installed) do
    if installed.games == [] do
      # Without the games nothing is matched (nor suggested): kept as they are until they are listed
      Logger.warning(
        "#{length(stale)} tracker packs not prepared again yet, kept as they are: the games aren't listed " <>
          "(#{installed.problem || "none"})"
      )

      0
    else
      Enum.count(stale, &refreshed?(config, &1, installed))
    end
  end

  defp refreshed?(config, pack, installed) do
    contents = PackReader.read_pack!(read_zip(config, pack.id))
    settings = {pack.game, pack.variant, pack.in_use, pack.uploaded_at}
    # One put back from the database has nothing to keep: prepared too without a game the release has
    strict = pack.reader > 0 or pack.game == nil or pack.game in installed.games
    prepared = prepare(config, pack.id, contents, settings, installed, strict)

    Logger.info(
      "Tracker pack #{pack.id} prepared again (reader #{pack.reader} to #{PackReader.reader()}): " <>
        "#{length(prepared.maps)} maps, #{prepared.placed} of #{prepared.locations || "-"} locations placed"
    )

    true
  rescue
    e ->
      Logger.warning(
        "Tracker pack #{pack.id} not prepared again yet, kept as it is (tried again when the packs are listed): " <>
          Exception.message(e)
      )

      false
  end

  defp list_of(config, installed) do
    %TrackerPackList{
      packs: config.dir |> PackFolder.all() |> Enum.map(&info(&1, installed.games)),
      games: installed.games,
      release: installed.release,
      problem: installed.problem
    }
  end

  defp take(config, upload) do
    file = upload.file_name |> last_part("/") |> last_part("\\") |> String.slice(0, 120)

    try do
      take(config, upload, file)
    rescue
      e in PackError -> %TrackerPackResult{file: file, error: e.message}
    end
  end

  defp take(config, upload, file) do
    bytes = decoded(upload.base64)
    contents = PackReader.read_pack!(bytes)
    id = pack_id(contents.manifest)
    installed = installed(config)
    replace = upload.replace

    case PackFolder.read(config.dir, id) do
      %PreparedPack{} = before when not replace ->
        %TrackerPackResult{file: file, conflict: info(before, installed.games)}

      before ->
        prepared = keep(config, id, bytes, contents, before, installed)
        Logger.info("Tracker pack #{id} (#{file}) #{if before == nil, do: "added", else: "replaced"}")
        %TrackerPackResult{file: file, pack: info(prepared, installed.games)}
    end
  end

  defp decoded(base64) do
    case Base.decode64(base64, padding: false) do
      {:ok, bytes} ->
        if byte_size(bytes) > PackReader.max_pack_bytes(),
          do: raise(PackError, "it is larger than #{div(PackReader.max_pack_bytes(), 1024 * 1024)} MB"),
          else: bytes

      :error ->
        raise PackError, "not base64"
    end
  end

  defp keep(config, id, bytes, contents, before, installed) do
    game = if before && before.game in installed.games, do: before.game
    settings = {game, before && before.variant, false, config.clock.()}
    kept!(config, "it can't be stored", fn -> KeptLibrary.keep_pack(uploaded(id, contents, settings), bytes) end)
    ok!(SharedFolder.folder(config.dir, id), "#{id} can't be made")
    ok!(SharedFolder.write(config.dir, "#{id}/pack.zip", bytes), "#{id}/pack.zip can't be written")
    prepare(config, id, contents, settings, installed, false)
  rescue
    e ->
      # A new pack half written goes; one replaced keeps what was there
      _ = if before == nil, do: SharedFolder.delete(config.dir, id)
      _ = if before == nil and config.kept, do: KeptLibrary.drop_pack(id)
      reraise e, __STACKTRACE__
  end

  # A pack as uploaded, not prepared yet
  defp uploaded(id, contents, {game, variant, in_use, uploaded_at}) do
    %PreparedPack{
      id: id,
      name: contents.manifest.name,
      game_name: contents.manifest.game_name,
      uid: contents.manifest.uid,
      version: contents.manifest.version,
      game: game,
      variant: variant || "",
      in_use: in_use,
      size: byte_size(contents.bytes),
      uploaded_at: uploaded_at
    }
  end

  # A change of the database (where the packs are kept there), before the folder's; a `PackError` where it isn't made
  defp kept!(%{kept: false}, _what, _change), do: :ok

  defp kept!(_config, what, change) do
    with {:error, why} <- change.(), do: raise(PackError, "#{what}: #{why}")
  end

  # Pack `id`, just written, to the tracker (one that didn't get there gets there at the next start)
  defp give!(config, id),
    do: kept!(config, "#{id} can't be given to the tracker", fn -> KeptLibrary.give_pack(config.dir, id) end)

  defp last_part(text, separator), do: text |> String.split(separator) |> List.last()

  defp set_pack(config, id, setting) do
    pack = require_pack(config, id)
    installed = installed(config)
    check_setting(pack, setting, installed)
    variant = setting.variant || pack.variant
    match_with = setting.game || suggestion(pack.game_name, installed.games)
    # The other packs of its game go out of use with it
    others = if setting.in_use, do: used_with(config, id, setting.game), else: []
    settings = [%{pack | game: setting.game, variant: variant, in_use: setting.in_use} | out_of_use(others)]
    kept!(config, "#{id} can't be set", fn -> KeptLibrary.keep_settings(settings) end)

    updated =
      if again?(pack, variant, match_with) do
        contents = PackReader.read_pack!(read_zip(config, id))
        prepare(config, id, contents, {setting.game, variant, setting.in_use, pack.uploaded_at}, installed, false)
      else
        updated = %{pack | game: setting.game, in_use: setting.in_use}
        PackFolder.write(config.dir, updated)
        give!(config, id)
        updated
      end

    for other <- out_of_use(others) do
      PackFolder.write(config.dir, other)
      give!(config, other.id)
      Logger.info("Tracker pack #{other.id} out of use: #{id} is in use for #{setting.game} now")
    end

    log_setting(id, updated)
    list_of(config, installed)
  end

  # The suggested game confirmed (or the use switched) needs nothing matched again; an older reader's pack does
  defp again?(pack, variant, match_with) do
    variant != pack.variant or match_with != pack.matched_with or (match_with != nil and pack.locations == nil) or
      pack.reader < PackReader.reader()
  end

  defp log_setting(id, updated) do
    use = if updated.in_use, do: "in use", else: "not in use"
    variant_name = if updated.variant == "", do: "-", else: updated.variant
    Logger.info("Tracker pack #{id}: game #{updated.game || "none"}, variant #{variant_name}, #{use}")
  end

  defp check_setting(pack, setting, installed) do
    cond do
      setting.game != nil and setting.game not in installed.games ->
        raise PackError, String.trim("#{setting.game} is no game of Archipelago #{installed.release || ""}")

      setting.variant != nil and not Enum.any?(pack.variants, &(&1.key == setting.variant)) ->
        raise PackError, "The pack has no variant #{setting.variant}"

      setting.in_use and setting.game == nil ->
        raise PackError, "A pack is used for a game: choose its game first"

      true ->
        :ok
    end
  end

  # The packs in use for `game` besides pack `id`
  defp used_with(config, id, game) do
    for pack <- PackFolder.all(config.dir), pack.id != id, pack.in_use, pack.game == game, do: pack
  end

  defp out_of_use(packs), do: Enum.map(packs, &%{&1 | in_use: false})

  defp require_pack(config, id) do
    cond do
      not PackFolder.id?(id) -> raise PackError, "Not a tracker pack's ID: #{ConnectionLimits.printable(id)}"
      pack = PackFolder.read(config.dir, id) -> pack
      true -> raise PackError, "There is no tracker pack #{id}"
    end
  end

  defp read_zip(config, id) do
    case SharedFolder.read(config.dir, "#{id}/pack.zip", PackReader.max_pack_bytes()) do
      {:ok, bytes} -> bytes
      {:error, reason} -> raise "#{id}/pack.zip can't be read (#{inspect(reason)})"
    end
  end

  # ------------------------------------------------------------------------------------------------- the files

  defp ok!(:ok, _what), do: :ok
  defp ok!({:error, reason}, what), do: raise("#{what}: #{inspect(reason)}")

  defp info(pack, games) do
    %TrackerPackInfo{
      id: pack.id,
      name: pack.name,
      game_name: pack.game_name,
      version: pack.version,
      variants: pack.variants,
      game: pack.game,
      variant: pack.variant,
      in_use: pack.in_use,
      suggestion: suggestion(pack.game_name, games),
      matched_with: pack.matched_with,
      maps: length(pack.maps),
      images: Enum.count(pack.maps, &(&1.image != nil)),
      locations: pack.locations,
      placed: pack.placed,
      unmatched: pack.unmatched,
      notes: pack.notes,
      size: pack.size,
      uploaded_at: pack.uploaded_at,
      items_compact: PackItems.cell_count(pack.items && pack.items.compact),
      items_all: PackItems.cell_count(pack.items && pack.items.all)
    }
  end

  # --------------------------------------------------------------------------------------------- preparing one

  # Pack `id` from `contents` for its game (`nil`: matched with the suggested one, if any) and its variant (`nil`, or
  # one it doesn't have: the first with maps): its maps' images written (only the ones a map names, of a kind taken
  # and not too large; one that is there already under its name is the same), its item grid with the sheets of its
  # item images (none where they can't be made: a note says why), then its `pack.json`, then the images and sheets it
  # no longer names deleted. Where the game's locations can't be read, its checks aren't matched (a note says why);
  # `strict`: nothing is written then, a `PackError` says why
  defp prepare(config, id, contents, {game, variant, in_use, uploaded_at}, installed, strict) do
    variants =
      for v <- PackReader.variants(contents) do
        {maps, _notes, _looked} = PackReader.maps_of(contents, v.key)
        %{key: v.key, name: v.name, flags: v.flags, maps: length(maps)}
      end

    chosen = chosen(variants, variant)
    match_with = game || suggestion(contents.manifest.game_name, installed.games)
    {table, notes} = table(config, match_with, installed, strict)
    layout = PackReader.layout(contents, chosen, table)
    {maps, notes} = maps(config.dir, id, contents, layout.maps, notes)
    grid = PackItemsReader.read_items(contents, chosen)
    {items, notes} = items(config, id, contents, grid, notes)
    manifest = contents.manifest

    prepared = %PreparedPack{
      id: id,
      name: manifest.name,
      game_name: manifest.game_name,
      uid: manifest.uid,
      version: manifest.version,
      variants: variants,
      game: game,
      variant: chosen,
      in_use: in_use,
      matched_with: match_with,
      maps: maps,
      locations: layout.locations,
      placed: layout.placed,
      unmatched: layout.unmatched,
      notes: PackReader.cut(Enum.uniq(layout.notes ++ grid.notes ++ notes)),
      size: byte_size(contents.bytes),
      uploaded_at: uploaded_at,
      reader: PackReader.reader(),
      tabs: layout.tabs,
      check_sections: layout.check_sections,
      items: items
    }

    PackFolder.write(config.dir, prepared)
    give!(config, id)
    # Another variant than asked for (the first with maps): the database's too, for the next start
    _ = if config.kept and chosen != variant, do: KeptLibrary.keep_settings([prepared])
    kept = for map <- maps, map.image, do: String.replace_prefix(map.image, "maps/", "")
    sheets = for sheet <- (items && items.sheets) || [], do: String.replace_prefix(sheet.file, "items/", "")
    delete_others(config.dir, "#{id}/maps", kept)
    delete_others(config.dir, "#{id}/items", sheets)
    prepared
  end

  defp chosen(variants, variant) do
    if Enum.any?(variants, &(&1.key == variant)) do
      variant
    else
      (Enum.find(variants, &(&1.maps > 0)) || hd(variants)).key
    end
  end

  # The game's locations (name to ID), and a note where they can't be read
  defp table(_config, nil, _installed, _strict), do: {nil, []}

  defp table(config, game, installed, strict) do
    # A game the newest release doesn't have (or none listed): no Python run that can't but fail
    if strict and game not in installed.games do
      raise PackError, "#{game} isn't among the games of Archipelago #{installed.release || "(none listed)"}"
    end

    case locations(config, game) do
      {:ok, table} -> {table, []}
      {:error, why} when strict -> raise PackError, "the locations of #{game} couldn't be read: #{why}"
      {:error, why} -> {nil, ["The locations of #{game} couldn't be read: #{why}"]}
    end
  end

  defp locations(config, game) do
    config.locations.(game)
  rescue
    e -> {:error, Exception.message(e)}
  end

  defp maps(dir, id, contents, laid, notes) do
    wanted = for map <- laid, map.image, do: map.image
    images = PackReader.read(contents, wanted, PackReader.max_pack_image())
    ok!(SharedFolder.folder(dir, "#{id}/maps"), "#{id}/maps can't be made")

    laid
    |> Enum.with_index()
    |> Enum.map_reduce(notes, fn {map, i}, notes -> prepared_map(dir, id, {map, i}, images, notes) end)
  end

  defp prepared_map(dir, id, {map, i}, images, notes) do
    path = map.image
    bytes = path && images[path]
    info = bytes && ImageHeaders.info(bytes)

    case map_problem(map, path, images, bytes, info) do
      nil when path != nil ->
        hash = sha256(bytes)
        name = "maps/#{i}-#{hash}.#{info.ending}"
        write_new(dir, "#{id}/#{name}", bytes)
        image = %{image: name, type: info.type, hash: hash, width: info.width, height: info.height}
        {Map.merge(base_map(map), image), notes}

      nil ->
        {base_map(map), notes}

      note ->
        {base_map(map), notes ++ [note]}
    end
  end

  defp base_map(map) do
    %{
      name: map.name,
      image: nil,
      type: nil,
      hash: nil,
      width: nil,
      height: nil,
      size: map.size,
      border: map.border,
      places: map.places
    }
  end

  defp map_problem(_map, nil, _images, _bytes, _info), do: nil

  defp map_problem(map, path, images, bytes, info) do
    megabytes = div(PackReader.max_pack_image(), 1024 * 1024)

    cond do
      not Map.has_key?(images, path) -> "Map #{map.name}: its image #{path} can't be read"
      bytes == nil -> "Map #{map.name}: its image #{path} is larger than #{megabytes} MB"
      info == nil -> "Map #{map.name}: its image #{path} is no PNG, JPEG, WebP or GIF"
      info.width * info.height > PackReader.max_map_pixels() -> too_large(map, info)
      true -> nil
    end
  end

  defp too_large(map, info) do
    "Map #{map.name}: its image is #{info.width} × #{info.height}, more than 25 megapixels"
  end

  # Its item grid, the images on sheets (one that is there already under its name is the same)
  defp items(_config, _id, _contents, %{items: nil}, notes), do: {nil, notes}

  defp items(config, id, contents, grid, notes) do
    {baked, notes} = baked(config, id, contents, grid.images, notes)
    notes = notes ++ baked.notes
    if baked.sheets != [], do: ok!(SharedFolder.folder(config.dir, "#{id}/items"), "#{id}/items can't be made")

    sheets =
      for {sheet, n} <- Enum.with_index(baked.sheets) do
        hash = sha256(sheet.bytes)
        name = "items/#{n}-#{hash}.png"
        write_new(config.dir, "#{id}/#{name}", sheet.bytes)
        %{file: name, type: "image/png", hash: hash, width: sheet.width, height: sheet.height}
      end

    {%{grid.items | sheets: sheets, sprites: baked.sprites}, notes}
  end

  defp baked(_config, _id, _contents, [], notes), do: {%{sheets: [], sprites: %{}, notes: []}, notes}

  defp baked(config, id, contents, images, notes) do
    case bake(config, contents.bytes, images) do
      {:ok, baked} ->
        {baked, notes}

      {:error, why} ->
        Logger.warning("Tracker pack #{id}: its item images aren't on sheets: #{why}")
        note = "Its item images couldn't be put on sheets (#{why}): its item grid shows them without pictures"
        {%{sheets: [], sprites: %{}, notes: []}, notes ++ [note]}
    end
  end

  defp bake(config, zip, images) do
    config.sprites.(zip, images)
  rescue
    e -> {:error, Exception.message(e)}
  end

  # A file named by its content's hash: one there already under its name is the same
  defp write_new(dir, name, bytes) do
    if SharedFolder.file(dir, name) == nil, do: ok!(SharedFolder.write(dir, name, bytes), "#{name} can't be written")
  end

  defp delete_others(dir, folder, kept) do
    for {name, _attributes} <- SharedFolder.files(dir, folder), name not in kept do
      _ = SharedFolder.delete(dir, "#{folder}/#{name}")
    end

    :ok
  end

  defp sha256(bytes), do: :sha256 |> :crypto.hash(bytes) |> Base.encode16(case: :lower) |> binary_part(0, 16)
end
