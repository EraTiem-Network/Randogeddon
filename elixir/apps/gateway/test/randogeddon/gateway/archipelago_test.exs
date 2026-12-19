defmodule Randogeddon.Gateway.ArchipelagoTest do
  # The releases under AP_ROOT, sorted as Archipelago.kt sorts them
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.Archipelago

  @moduletag :tmp_dir

  defp release(root, name) do
    File.mkdir_p!(Path.join(root, name))
    File.write!(Path.join([root, name, "MultiServer.py"]), "")
  end

  test "the releases newest first, by their numbers", %{tmp_dir: root} do
    Enum.each(["0.6.2", "0.6.10", "0.6.9", "0.5.1", "1.0.0-rc1"], &release(root, &1))
    # Neither a directory without MultiServer.py nor a file is a release
    File.mkdir_p!(Path.join(root, "0.7.0"))
    File.write!(Path.join(root, "notes.txt"), "")
    assert Archipelago.versions(root) == ["1.0.0-rc1", "0.6.10", "0.6.9", "0.6.2", "0.5.1"]
    assert Archipelago.newest(root) == {:ok, "1.0.0-rc1"}
  end

  test "no root, or an empty one, has none", %{tmp_dir: root} do
    assert Archipelago.versions(Path.join(root, "missing")) == []
    assert Archipelago.versions(root) == []
    assert Archipelago.newest(root) == :error
    # A file isn't a root either
    File.write!(Path.join(root, "file"), "")
    assert Archipelago.versions(Path.join(root, "file")) == []
  end

  test "versions compare by their numbers" do
    for {a, b, order} <- [
          {"0.6.10", "0.6.9", :gt},
          {"0.6.9", "0.6.10", :lt},
          {"0.6.8", "0.6.8", :eq},
          # A missing part is 0, as is one that isn't a number
          {"0.6.8", "0.6.8.0", :eq},
          {"0.6.8.1", "0.6.8", :gt},
          {"0.6.8-rc1", "0.6.8", :eq},
          {"0.6.8-2", "0.6.8-1", :gt},
          {"custom", "0.0.0", :eq},
          {"", "0", :eq}
        ] do
      assert Archipelago.compare_versions(a, b) == order, "#{a} #{b}"
    end
  end
end
