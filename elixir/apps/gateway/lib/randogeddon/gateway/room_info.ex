defmodule Randogeddon.Gateway.RoomInfo do
  @moduledoc """
  The slot list for the tracker and the slot passwords (room_info.py, next to serve.py) into a session's room.json,
  before each start of its game server (`GameServer`'s `prepare`). Written by the script into a temporary directory
  (`Randogeddon.Gateway.ProcessTemp`) and by the gateway from there, so it stays the gateway's file (the tracker reads
  it as the same user; Archipelago's own user only reads it). Both directories are that user's to write too: only a
  regular file is taken, and room.json is written anew (`Randogeddon.Gateway.SharedFolder`), never through a link put
  there. A reader has the room.json of before or this one, never half of it. A hung script would hold its game server's
  start: it gets two minutes.
  """

  alias Randogeddon.Gateway.Archipelago
  alias Randogeddon.Gateway.Confine
  alias Randogeddon.Gateway.ProcessRun
  alias Randogeddon.Gateway.ProcessTemp
  alias Randogeddon.Gateway.ProcessUser
  alias Randogeddon.Gateway.SeedFiles
  alias Randogeddon.Gateway.SharedFolder

  @time 2 * 60_000

  @typedoc "`prepare/5`'s options: `time` (ms, 2 minutes), `user` and `temp_parent` (`ProcessTemp`'s)."
  @type option :: {:time, pos_integer()} | {:user, ProcessUser.t() | nil} | {:temp_parent, Path.t()}

  @doc """
  room.json at `room_json` for `seed`, by room_info.py of the newest release under `ap_root` run with `python`; raises
  with the reason where it can't be written (the game server notes it).
  """
  @spec prepare(Path.t(), String.t(), Path.t(), Path.t(), [option()]) :: :ok
  def prepare(ap_root, python, seed, room_json, opts \\ []) do
    home =
      case Archipelago.newest(ap_root) do
        {:ok, newest} -> Path.join(ap_root, newest)
        :error -> raise "No Archipelago release in #{ap_root}"
      end

    temp = Keyword.take(opts, [:user]) ++ [parent: Keyword.get_lazy(opts, :temp_parent, &ProcessTemp.default_parent/0)]
    work = ok!(ProcessTemp.make("room", temp))

    try do
      written = Path.join(work, "room.json")
      command = [Archipelago.python(home, python), "room_info.py", Path.expand(seed), written]
      start = Keyword.take(opts, [:user]) ++ [confine: Confine.script(work, [seed])]
      time = Keyword.get(opts, :time, @time)
      last = fn line, last -> if String.trim(line) == "", do: last, else: String.trim_trailing(line) end
      run = ok!(ProcessRun.run(command, home, "", last, start: start, limit: time))

      cond do
        run.ended == :stopped -> raise "room_info.py took longer than #{div(time, 60_000)}m"
        run.status != 0 -> raise "room_info.py failed: #{run.acc}"
        true -> :ok
      end

      room = ok!(SharedFolder.read(work, "room.json", SeedFiles.max_answer_file()))
      target = Path.expand(room_json)
      :ok = ok!(SharedFolder.write(Path.dirname(target), Path.basename(target), room))
    after
      ProcessTemp.remove(work)
    end
  end

  defp ok!(:ok), do: :ok
  defp ok!({:ok, value}), do: value
  defp ok!({:error, reason}) when is_binary(reason), do: raise(reason)
  defp ok!({:error, reason}), do: raise("room.json can't be written: #{inspect(reason)}")
end
