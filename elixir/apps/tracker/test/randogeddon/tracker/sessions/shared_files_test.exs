defmodule Randogeddon.Tracker.Sessions.SharedFilesTest do
  # A file's version read once for everyone and all of its parts; one that isn't there, or can't be read, is none and is
  # asked for again
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Sessions.SharedFiles

  @moduletag :capture_log

  @files :shared_files_test

  setup do
    start_supervised!({SharedFiles, name: @files})
    :ok
  end

  # The text and its length, telling the test each time it is read
  defp part(key, part, text) do
    test = self()

    SharedFiles.part(@files, key, part, fn ->
      send(test, :read)
      if text, do: %{text: text, size: byte_size(text)}
    end)
  end

  test "a version is read once for all of its parts, another one on its own" do
    assert part({"pack", "1"}, :text, "Meadow Quest") == "Meadow Quest"
    assert part({"pack", "1"}, :size, "not read") == 12
    assert part({"pack", "1"}, :nothing, "not read") == nil
    assert_received :read
    refute_received :read
    assert part({"pack", "2"}, :text, "Lantern Run") == "Lantern Run"
    assert part({"pack", "1"}, :text, "not read") == "Meadow Quest"
    assert_received :read
    refute_received :read
  end

  test "many who ask at once read it once" do
    test = self()

    read = fn ->
      send(test, {:reading, self()})

      receive do
        :go -> %{text: "Meadow Quest"}
      end
    end

    asked = for _one <- 1..5, do: Task.async(fn -> SharedFiles.part(@files, "pack", :text, read) end)
    assert_receive {:reading, reader}, 5_000
    send(reader, :go)
    assert Task.await_many(asked) == List.duplicate("Meadow Quest", 5)
    refute_received {:reading, _another}
  end

  test "one that isn't there or can't be read is none, until it can" do
    assert part("pack", :text, nil) == nil
    assert SharedFiles.part(@files, "pack", :text, fn -> raise "broken" end) == nil
    assert part("pack", :text, "Meadow Quest") == "Meadow Quest"
    # Nobody keeps files: none
    assert SharedFiles.part(:nobody_keeps_files_here, "pack", :text, fn -> %{text: "x"} end) == nil
  end

  test "what nobody asks for goes" do
    start_supervised!({SharedFiles, name: :short_files_test, kept_ms: 20}, id: :short)
    read = fn -> %{text: "Meadow Quest", size: 12} end
    assert SharedFiles.part(:short_files_test, "pack", :size, read) == 12
    assert gone?(100)
  end

  defp gone?(tries) do
    cond do
      :ets.info(:short_files_test, :size) == 0 -> true
      tries == 0 -> false
      true -> Process.sleep(10) && gone?(tries - 1)
    end
  end
end
