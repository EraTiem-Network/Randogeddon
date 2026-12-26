defmodule Randogeddon.Tracker.Sessions.SharedFilesTest do
  # The data directory's files read once for everyone, and again once they changed; what isn't a regular file of the
  # size allowed is none
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Sessions.SharedFiles

  @moduletag :capture_log
  @moduletag :tmp_dir

  @files :shared_files_test

  setup %{tmp_dir: root} do
    start_supervised!({SharedFiles, name: @files})
    path = Path.join(root, "pack.txt")
    File.write!(path, "Meadow Quest")
    %{path: path}
  end

  # The file's text and its length, telling the test each time it is read
  defp part(path, part, max \\ 1_000) do
    test = self()

    SharedFiles.part(@files, path, max, part, fn bytes ->
      send(test, :read)
      %{text: bytes, size: byte_size(bytes)}
    end)
  end

  test "a file is read once for all of its parts, and again once it changed", %{path: path} do
    assert part(path, :text) == "Meadow Quest"
    assert part(path, :size) == 12
    assert part(path, :nothing) == nil
    assert_received :read
    refute_received :read
    File.write!(path, "Lantern Run")
    assert part(path, :text) == "Lantern Run"
    assert part(path, :size) == 11
    assert_received :read
    refute_received :read
    # The same size, written later
    File.write!(path, "Lantern Rug")
    File.touch!(path, System.os_time(:second) + 60)
    assert part(path, :text) == "Lantern Rug"
    File.rm!(path)
    assert part(path, :text) == nil
  end

  test "many who ask at once read it once", %{path: path} do
    test = self()

    read = fn bytes ->
      send(test, {:reading, self()})

      receive do
        :go -> %{text: bytes}
      end
    end

    asked = for _one <- 1..5, do: Task.async(fn -> SharedFiles.part(@files, path, 1_000, :text, read) end)
    assert_receive {:reading, reader}, 5_000
    send(reader, :go)
    assert Task.await_many(asked) == List.duplicate("Meadow Quest", 5)
    refute_received {:reading, _another}
  end

  test "a link, a folder, a file too large, none and one that doesn't read are none", %{path: path, tmp_dir: root} do
    link = Path.join(root, "link.txt")
    :ok = File.ln_s(path, link)
    assert part(link, :text) == nil
    assert part(root, :text) == nil
    assert part(Path.join(root, "nowhere.txt"), :text) == nil
    assert part(path, :text, 11) == nil
    refute_received :read
    assert SharedFiles.part(@files, path, 1_000, :text, fn _bytes -> raise "broken" end) == nil
    # Nobody keeps files: none
    assert SharedFiles.part(:nobody_keeps_files_here, path, 1_000, :text, &%{text: &1}) == nil
  end
end
