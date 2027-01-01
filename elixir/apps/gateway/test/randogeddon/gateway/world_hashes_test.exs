defmodule Randogeddon.Gateway.WorldHashesTest do
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.WorldHashes

  @moduletag :tmp_dir

  @files [
    {"world_locks/__init__.py", "game = 1\n"},
    {"world_locks/archipelago.json", "{}"},
    {"world_locks/rules/more.py", "x = 2\n"},
    {"world_locks/docs/setup_en.md", "docs"}
  ]

  test "a bundled world's hash is the same as a folder and as its .apworld", %{tmp_dir: root} do
    folder = Path.join(root, "folder")
    sealed = Path.join(root, "sealed")

    for {name, content} <- @files do
      path = Path.join([folder, "worlds", name])
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, content)
    end

    File.mkdir_p!(Path.join(sealed, "worlds"))
    assert WorldHashes.bundled(sealed, :world_locks) == nil

    entries = for {name, content} <- Enum.reverse(@files), do: {String.to_charlist(name), content}
    {:ok, _path} = :zip.create(String.to_charlist(Path.join(sealed, "worlds/world_locks.apworld")), entries)

    hash = WorldHashes.bundled(folder, :world_locks)
    assert is_binary(hash)
    assert WorldHashes.bundled(sealed, :world_locks) == hash
  end
end
