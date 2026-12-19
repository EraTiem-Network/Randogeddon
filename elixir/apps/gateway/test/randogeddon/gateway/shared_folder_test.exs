defmodule Randogeddon.Gateway.SharedFolderTest do
  # What Archipelago's user can put into the folders it writes too (a session's, a temporary one): symbolic links to
  # what only the gateway may read or write, FIFOs, folders. The gateway reads, writes and deletes there without ever
  # following one (SharedFilesTest.kt), through the helper; and the helper's protocol at its edges
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.SeedFiles
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.SharedFolder

  @moduletag :tmp_dir
  @moduletag :linux
  @moduletag :shared_folder

  setup %{tmp_dir: base} do
    # A session's directory, which Archipelago's user writes into; what is the gateway's alone (its environment, the
    # APWorld library)
    shared = Path.join(base, "sessions/brave-otter")
    File.mkdir_p!(shared)
    secret = Path.join(base, "environ")
    File.write!(secret, "INTERNAL_TOKEN=test-token")
    library = Path.join(base, "apworlds")
    File.mkdir_p!(library)
    File.write!(Path.join(library, "hk.apworld"), "world")
    %{base: base, shared: shared, secret: secret, library: library}
  end

  defp link(at, to), do: File.ln_s!(to, at)
  defp nothing?(path), do: File.lstat(path) == {:error, :enoent}

  test "a link where a file is read is refused, not followed", %{shared: shared, secret: secret, library: library} do
    link(Path.join(shared, "spoiler.txt"), secret)
    assert SharedFolder.read_text(shared, "spoiler.txt", 1024) == {:error, :not_regular}
    assert SharedFolder.file(shared, "spoiler.txt") == nil
    # Not among the files either, nor a seed
    link(Path.join(shared, "AP_1.zip"), secret)
    assert SharedFolder.files(shared) == %{}
    assert SeedFiles.newest_seed(shared) == nil
    # A link to a folder on the way, too
    link(Path.join(shared, "generation"), library)
    assert {:error, _} = SharedFolder.read_text(shared, "generation/hk.apworld", 1024)
    assert SharedFolder.files(shared, "generation") == %{}
    # A regular file is read, up to its bound
    File.write!(Path.join(shared, "room.json"), "{}")
    assert SharedFolder.read_text(shared, "room.json", 1024) == {:ok, "{}"}
    assert SharedFolder.read_text(shared, "room.json", 1) == {:error, :too_large}
    assert %{type: :regular, size: 2} = SharedFolder.file(shared, "room.json")
    assert %{"room.json" => %{size: 2}} = SharedFolder.files(shared)
    # The link itself is seen as one
    assert {:ok, %{type: :symlink}} = SharedFolder.stat(shared, "spoiler.txt")
  end

  test "a file is written anew beside a link put in its way, and moved over the link, its target stays", ctx do
    %{shared: shared, secret: secret, library: library} = ctx
    # Both the file and its temporary name are links to the gateway's own files
    link(Path.join(shared, "stages.json"), secret)
    link(Path.join(shared, "stages.json.new"), Path.join(library, "hk.apworld"))
    assert SharedFolder.write(shared, "stages.json", ~s({"seed": 1})) == :ok
    assert File.read!(secret) == "INTERNAL_TOKEN=test-token"
    assert File.read!(Path.join(library, "hk.apworld")) == "world"
    assert {:ok, %File.Stat{type: :regular}} = File.lstat(Path.join(shared, "stages.json"))
    assert File.read!(Path.join(shared, "stages.json")) == ~s({"seed": 1})
    assert nothing?(Path.join(shared, "stages.json.new"))
    # Into a folder that is a link: refused, nothing written there
    link(Path.join(shared, "generation"), library)
    assert {:error, _} = SharedFolder.write(shared, "generation/stages.json", "{}")
    assert {:error, _} = SharedFolder.folder(shared, "generation")
    assert {:error, _} = SharedFolder.folder(shared, "generation/sub")
    refute File.exists?(Path.join(library, "stages.json")) or File.exists?(Path.join(library, "stages.json.new"))
    refute File.exists?(Path.join(library, "sub"))
  end

  test "a tree is deleted without entering a link", %{shared: shared, secret: secret, library: library} do
    kept = Path.join(shared, "kept")
    File.mkdir_p!(kept)
    File.write!(Path.join(kept, "game-0.json"), "{}")
    link(Path.join(kept, "library"), library)
    link(Path.join(kept, "environ"), secret)
    assert SharedFolder.delete_tree(shared) == :ok
    refute File.exists?(shared)
    # What the links led to is all there
    assert File.read!(Path.join(library, "hk.apworld")) == "world"
    assert File.exists?(secret)
    # Nothing there: nothing to do
    assert SharedFolder.delete_tree(shared) == :ok
    assert SharedFolder.delete(shared, "missing/deeper") == :ok
  end

  test "a session's directory is removed for good without following its links", %{base: base, library: library} do
    data = Path.join(base, "data")
    session = Path.join(data, "sessions/quiet-fox")
    File.mkdir_p!(session)
    File.write!(Path.join(session, "AP_1.zip"), "seed")
    link(Path.join(session, "library"), library)
    assert SessionDirs.remove(SessionDirs.new(data), "quiet-fox", true)
    refute File.exists?(session)
    assert File.exists?(Path.join(library, "hk.apworld"))
  end

  test "a FIFO is neither read nor waited on, and is written over", %{shared: shared} do
    fifo = Path.join(shared, "room.json")
    {_, 0} = System.cmd("mkfifo", [fifo])
    assert SharedFolder.read(shared, "room.json", 1024) == {:error, :not_regular}
    assert SharedFolder.file(shared, "room.json") == nil
    assert {:ok, %{type: :other}} = SharedFolder.stat(shared, "room.json")
    assert SharedFolder.files(shared) == %{}
    # As the temporary name too: it goes first
    {_, 0} = System.cmd("mkfifo", [Path.join(shared, "stages.json.new")])
    assert SharedFolder.write(shared, "stages.json", "{}") == :ok
    assert File.read!(Path.join(shared, "stages.json")) == "{}"
    assert SharedFolder.write(shared, "room.json", "{}") == :ok
    assert File.read!(fifo) == "{}"
    # Its mode isn't changed (that would open it)
    {_, 0} = System.cmd("mkfifo", [Path.join(shared, "pipe")])
    assert SharedFolder.give(shared, "pipe", nil, 0o600) == :ok
  end

  test "a folder where a file is expected is no file", %{shared: shared} do
    File.mkdir_p!(Path.join(shared, "room.json/inner"))
    assert SharedFolder.read(shared, "room.json", 1024) == {:error, :not_regular}
    assert SharedFolder.file(shared, "room.json") == nil
    assert {:ok, %{type: :directory}} = SharedFolder.stat(shared, "room.json")
    # Not renamed over a folder; nothing left of the try
    assert SharedFolder.write(shared, "room.json", "{}") == {:error, :eisdir}
    assert nothing?(Path.join(shared, "room.json.new"))
    # A file where a folder is expected
    File.write!(Path.join(shared, "plain"), "x")
    assert SharedFolder.read(shared, "plain/inner", 10) == {:error, :enotdir}
    assert {:error, _} = SharedFolder.folder(shared, "plain")
  end

  test "a tree deeper than the limit isn't deleted past it", %{shared: shared} do
    deep = Path.join([shared, "deep" | List.duplicate("d", 66)])
    File.mkdir_p!(deep)
    File.write!(Path.join(deep, "bottom"), "x")
    assert SharedFolder.delete(shared, "deep") == {:error, :enotempty}
    assert File.exists?(Path.join(deep, "bottom"))
    # Within the limit all of it goes
    shallow = Path.join([shared, "shallow" | List.duplicate("d", 60)])
    File.mkdir_p!(shallow)
    File.write!(Path.join(shallow, "bottom"), "x")
    assert SharedFolder.delete(shared, "shallow") == :ok
    refute File.exists?(Path.join(shared, "shallow"))
  end

  test "a write replaces the file at once; a move renames within one folder", %{shared: shared} do
    assert SharedFolder.write(shared, "room.json", "before") == :ok
    assert SharedFolder.write(shared, "room.json", ["af", ["ter"]]) == :ok
    assert File.read!(Path.join(shared, "room.json")) == "after"
    assert SharedFolder.folder(shared, "generation/players") == :ok
    assert SharedFolder.folder(shared, "generation/players") == :ok
    assert File.dir?(Path.join(shared, "generation/players"))
    assert SharedFolder.write(shared, "generation/a.yaml", "a") == :ok
    assert SharedFolder.write(shared, "generation/b.yaml", "b") == :ok
    assert SharedFolder.move(shared, "generation/a.yaml", "generation/b.yaml") == :ok
    assert File.read!(Path.join(shared, "generation/b.yaml")) == "a"
    assert nothing?(Path.join(shared, "generation/a.yaml"))
    assert SharedFolder.move(shared, "generation/b.yaml", "b.yaml") == {:error, :not_one_folder}
    # Empty parts are left out, as Kotlin does
    assert SharedFolder.read(shared, "/generation//b.yaml", 10) == {:ok, "a"}
  end

  test "a failed or raising write replaces nothing", %{shared: shared} do
    assert SharedFolder.write(shared, "room.json", "kept") == :ok

    assert_raise RuntimeError, fn ->
      SharedFolder.write(shared, "room.json", fn put ->
        put.("half")
        raise "stopped"
      end)
    end

    assert File.read!(Path.join(shared, "room.json")) == "kept"
    assert nothing?(Path.join(shared, "room.json.new"))
  end

  test "large files are written and read in chunks, never whole", %{shared: shared} do
    piece = :binary.copy(<<"0123456789abcdef">>, 6_400)
    pieces = 40

    assert SharedFolder.write(shared, "AP_1.zip", fn put -> Enum.each(1..pieces, fn _ -> put.(piece) end) end) == :ok
    size = byte_size(piece) * pieces
    assert File.stat!(Path.join(shared, "AP_1.zip")).size == size

    parent = self()
    assert SharedFolder.copy_to(shared, "AP_1.zip", &send(parent, {:chunk, byte_size(&1)}), size) == :ok
    sizes = collect_chunks([])
    assert Enum.sum(sizes) == size
    assert length(sizes) > 1
    assert Enum.all?(sizes, &(&1 <= SharedFolder.chunk_size()))

    assert {:ok, data} = SharedFolder.read(shared, "AP_1.zip", size)
    assert data == :binary.copy(piece, pieces)
    assert SharedFolder.read(shared, "AP_1.zip", size - 1) == {:error, :too_large}
    # One written whole is sent in chunks as well
    assert SharedFolder.write(shared, "copy.zip", data) == :ok
    assert File.read!(Path.join(shared, "copy.zip")) == data

    # Read at an offset, and past the end
    assert {:ok, handle, ^size} = SharedFolder.open(shared, "AP_1.zip")
    assert SharedFolder.pread(handle, 16, 16) == {:ok, "0123456789abcdef"}
    assert SharedFolder.pread(handle, size - 4, 16) == {:ok, "cdef"}
    assert SharedFolder.close(handle) == :ok
    assert SharedFolder.read_chunk(handle) == {:error, :closed}
  end

  defp collect_chunks(sizes) do
    receive do
      {:chunk, size} -> collect_chunks([size | sizes])
    after
      0 -> Enum.reverse(sizes)
    end
  end

  test "names: not past the root, none missing", %{shared: shared, base: base} do
    for name <- ["../environ", "a/../b", "./room.json", "a/./b", "", "/", "a\0b"] do
      assert SharedFolder.read(shared, name, 10) == {:error, :bad_name}, inspect(name)
    end

    assert SharedFolder.write(shared, "../environ", "x") == {:error, :bad_name}
    assert SharedFolder.delete(shared, "..") == {:error, :bad_name}
    assert SharedFolder.files(shared, "..") == %{}
    assert SharedFolder.read(shared, String.duplicate("a", 300), 10) == {:error, :bad_name}
    assert SharedFolder.read(shared, "missing.txt", 10) == {:error, :enoent}
    assert SharedFolder.read(shared, "missing/room.json", 10) == {:error, :enoent}
    assert SharedFolder.stat(shared, "missing.txt") == {:error, :enoent}
    assert SharedFolder.read(Path.join(base, "missing"), "room.json", 10) == {:error, :enoent}
    assert SharedFolder.list(shared, "missing") == {:error, :enoent}
  end

  test "the helper refuses what the gateway never sends", %{shared: shared} do
    text = fn value -> <<byte_size(value)::16, value::binary>> end
    request = &GenServer.call(SharedFolder, {:request, &1})
    # A name past the root, given as it is
    assert request.([1, text.(shared), text.("../environ")]) == {:error, :bad_name}
    assert request.([1, text.(shared), text.("a//b")]) == {:error, :bad_name}
    # A root that isn't absolute, an operation it doesn't know, nothing at all, a text longer than its frame
    assert request.([1, text.("relative"), text.("room.json")]) == {:error, :bad_request}
    assert request.([99]) == {:error, :bad_request}
    assert request.(<<>>) == {:error, :bad_request}
    assert request.([1, <<200::16, "short">>]) == {:error, :bad_request}
    # A handle it never gave
    assert request.([4, <<12_345::32, 1024::32>>]) == {:error, :bad_handle}
    # And it answers on
    assert {:ok, _} = SharedFolder.list(shared, "")
  end

  test "an owner's open files are closed at its end", %{shared: shared} do
    File.write!(Path.join(shared, "room.json"), "{}")
    parent = self()

    {pid, ref} =
      spawn_monitor(fn ->
        {:ok, handle, 2} = SharedFolder.open(shared, "room.json")
        send(parent, {:handle, handle})
      end)

    assert_receive {:handle, handle}
    assert_receive {:DOWN, ^ref, :process, ^pid, :normal}
    assert closed_soon?(handle, 50)
  end

  # The server sees the owner's end by its own monitor: soon, not necessarily before this process's next call
  defp closed_soon?(_handle, 0), do: false

  defp closed_soon?(handle, tries) do
    SharedFolder.read_chunk(handle) == {:error, :closed} or
      (Process.sleep(20) == :ok and closed_soon?(handle, tries - 1))
  end
end
