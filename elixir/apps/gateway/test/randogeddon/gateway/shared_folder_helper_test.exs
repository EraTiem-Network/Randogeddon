defmodule Randogeddon.Gateway.SharedFolderHelperTest do
  # The helper's end: a request then is an error for its caller, never its crash, and the next one starts it again.
  # Not async: it ends the helper every other test uses
  use ExUnit.Case, async: false

  alias Randogeddon.Gateway.Processes
  alias Randogeddon.Gateway.SharedFolder

  @moduletag :tmp_dir
  @moduletag :linux
  @moduletag :shared_folder

  # Its end is logged as a warning (the first request after the kill writes to its broken pipe: :epipe, or its exit
  # status comes first): expected here, kept out of the run's output
  @tag capture_log: true
  test "a helper that ended is started again, its open files closed", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "room.json"), "{}")
    assert {:ok, handle, 2} = SharedFolder.open(dir, "room.json")
    %{port: port} = :sys.get_state(SharedFolder)
    {:os_pid, os_pid} = Port.info(port, :os_pid)

    Processes.kill([Integer.to_string(os_pid)])

    assert answers_soon?(dir, 100)
    assert %{port: other} = :sys.get_state(SharedFolder)
    assert other != port
    # A handle of the run before is closed with it
    assert SharedFolder.read_chunk(handle) == {:error, :closed}
    assert SharedFolder.read(dir, "room.json", 10) == {:ok, "{}"}
  end

  # The first request after the end may still meet the old helper (an error); one after it gets an answer
  defp answers_soon?(_dir, 0), do: false

  defp answers_soon?(dir, tries) do
    match?({:ok, _}, SharedFolder.stat(dir, "room.json")) or
      (Process.sleep(20) == :ok and answers_soon?(dir, tries - 1))
  end
end
