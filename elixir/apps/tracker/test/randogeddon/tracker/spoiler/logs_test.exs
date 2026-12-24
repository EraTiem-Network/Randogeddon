defmodule Randogeddon.Tracker.Spoiler.LogsTest do
  # The kept spoiler logs (Spoilers.kt's `Spoilers`) with a gateway of the test's own (Req's `plug:`): fetched once
  # however many ask, each part worked out once, forgotten at a delete, read again at a higher level, nothing kept of a
  # failure; and the searches' pacing (SpoilerTest.kt's last case; one that fails or whose request dies)
  use ExUnit.Case, async: true

  alias Plug.Conn
  alias Randogeddon.Core.Models.SpoilerProgress
  alias Randogeddon.Core.Stores.Sessions.SessionRecord
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.GameServerUnavailableError
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Spoiler.Logs
  alias Randogeddon.Tracker.Spoiler.Placements
  alias Randogeddon.Tracker.Spoiler.Searches

  @log "Player 1: Ann\nGame: G\n\nLocations:\n\nLake (Ann): Geo (Ann)\n\n" <>
         "Playthrough:\n\n1: {\n  Lake (Ann): Geo (Ann)\n}\n"
  @spacing 200

  setup do
    logs = :"spoilers_#{System.unique_integer([:positive])}"
    start_supervised!({Logs, name: logs})
    %{logs: logs}
  end

  defp live(id, server \\ nil) do
    created_at = ~N[2026-01-01 12:00:00]
    record = %SessionRecord{id: id, seed_name: "seed-#{id}", created_at: created_at, ap_version: nil, finished_at: nil}
    %LiveSession{id: id, record: record, server: server}
  end

  # A gateway that answers every request with `status` and `text`, once `hold` lets it (each request is told)
  defp client(status, text, hold \\ false) do
    me = self()

    plug = fn conn ->
      send(me, {:asked, self(), conn.request_path})

      if hold do
        receive do
          :go -> :ok
        end
      end

      Conn.send_resp(conn, status, text)
    end

    GameServerClient.new("http://gateway.test/", "internal-token", plug: plug)
  end

  test "a log is fetched once and kept", %{logs: logs} do
    client = client(200, @log)
    log = Logs.of(logs, client, live("otter"))
    assert log.seed == "seed-otter"
    assert Logs.of(logs, client, live("otter")) == log
    assert_received {:asked, _pid, "/internal/sessions/otter/spoiler"}
    refute_received {:asked, _pid, _path}

    # Another session's is its own
    refute Logs.of(logs, client, live("badger")) == log
    assert_received {:asked, _pid, "/internal/sessions/badger/spoiler"}
  end

  test "two who ask at once for a log not read yet fetch it once, another session's isn't held up", %{logs: logs} do
    held = client(200, @log, true)
    asking = for _n <- 1..5, do: Task.async(fn -> Logs.of(logs, held, live("otter")) end)
    assert_receive {:asked, gateway, "/internal/sessions/otter/spoiler"}, 5_000

    assert Logs.of(logs, client(200, @log), live("badger")).seed == "seed-badger"
    send(gateway, :go)
    assert [log] = asking |> Task.await_many(5_000) |> Enum.uniq()
    assert log.seed == "seed-otter"
    refute_received {:asked, _pid, "/internal/sessions/otter/spoiler"}
  end

  test "a part is worked out once and goes with its log", %{logs: logs} do
    client = client(200, @log)
    log = Logs.of(logs, client, live("otter"))
    placements = Logs.part(logs, "otter", log, {:placements, ["Ann"]})
    assert [%{location: "Lake"}] = Placements.to_list(placements)
    # Kept: the same rows, one binary for both
    assert Logs.part(logs, "otter", log, {:placements, ["Ann"]}) == placements
    assert [{{"otter", :placed}, _mark, ^placements}] = :ets.lookup(logs, {"otter", :placed})
    # Again for other slots
    assert Placements.count(Logs.part(logs, "otter", log, {:placements, ["Bob"]})) == 0
    assert [%{number: 1, entries: [_step]}] = Logs.part(logs, "otter", log, :playthrough).spheres
    assert [%{name: "Ann"}] = Logs.part(logs, "otter", log, :slots)

    :ok = Logs.forget(logs, "otter")
    assert :ets.tab2list(logs) == []
    # Who still has it can go on; nothing is kept of it any more
    assert Logs.part(logs, "otter", log, :slots) != []
    assert :ets.tab2list(logs) == []
    refute Logs.of(logs, client, live("otter")).stamp == log.stamp
  end

  test "a log is read again once the gateway has completed more of it", %{logs: logs} do
    client = client(200, @log)
    server = fn level -> %{spoiler: %SpoilerProgress{level: level}} end
    first = Logs.of(logs, client, live("otter", server.(1)))
    assert Logs.of(logs, client, live("otter", server.(1))) == first
    second = Logs.of(logs, client, live("otter", server.(2)))
    refute second.stamp == first.stamp
    refute Logs.of(logs, client, live("otter")).stamp == second.stamp
    assert [_only_the_last] = :ets.tab2list(logs)
  end

  test "no log and a failure are kept by nobody", %{logs: logs} do
    assert Logs.of(logs, client(404, ""), live("otter")) == nil
    assert_raise GameServerUnavailableError, fn -> Logs.of(logs, client(500, "broken"), live("otter")) end
    assert :ets.tab2list(logs) == []
    assert Logs.of(logs, client(200, @log), live("otter")).seed == "seed-otter"
  end

  test "a session deleted while its log is read isn't kept", %{logs: logs} do
    held = client(200, @log, true)
    asking = Task.async(fn -> Logs.of(logs, held, live("otter")) end)
    assert_receive {:asked, gateway, _path}, 5_000
    :ok = Logs.forget(logs, "otter")
    send(gateway, :go)
    assert Task.await(asking).seed == "seed-otter"
    assert :ets.tab2list(logs) == []
    # Nothing to forget where nothing runs
    assert Logs.forget(:no_spoilers_here, "otter") == :ok
  end

  # -------------------------------------------------------------------------------------------------- the searches

  defp searches, do: start_supervised!({Searches, name: nil, spacing_ms: @spacing})
  defp now, do: System.monotonic_time(:millisecond)

  test "searches of one user are spaced and don't run side by side" do
    searches = searches()
    started = now()
    assert Searches.paced(searches, "u", fn -> 1 end) == {:ok, 1}
    assert Searches.paced(searches, "u", fn -> 2 end) == {:ok, 2}
    assert now() - started >= @spacing - 10

    # While one runs, another of the same user is refused; another user's isn't
    me = self()

    running =
      Task.async(fn ->
        Searches.paced(searches, "u", fn ->
          send(me, {:searching, self()})

          receive do
            :go -> 3
          end
        end)
      end)

    assert_receive {:searching, pid}, 5_000
    assert Searches.paced(searches, "u", fn -> 4 end) == :busy
    assert Searches.paced(searches, "other", fn -> 5 end) == {:ok, 5}
    send(pid, :go)
    assert Task.await(running) == {:ok, 3}
    assert Searches.spacing_ms() == 500
  end

  test "one that waits for its turn counts as running" do
    searches = searches()
    assert Searches.paced(searches, "u", fn -> 1 end) == {:ok, 1}
    waiting = Task.async(fn -> Searches.paced(searches, "u", fn -> 2 end) end)
    # Looked at, not asked for: a search asked for here first would take the turn itself
    assert eventually(fn -> is_map_key(:sys.get_state(searches).running, "u") end)
    assert Searches.paced(searches, "u", fn -> 3 end) == :busy
    assert Task.await(waiting) == {:ok, 2}
  end

  test "a search that fails or whose request dies is over, and the next one waits all the same" do
    searches = searches()
    assert_raise RuntimeError, fn -> Searches.paced(searches, "u", fn -> raise "broken" end) end
    started = now()
    assert Searches.paced(searches, "u", fn -> 1 end) == {:ok, 1}
    assert now() - started >= @spacing - 50

    me = self()

    pid =
      spawn(fn ->
        Searches.paced(searches, "u", fn ->
          send(me, :searching)
          Process.sleep(:infinity)
        end)
      end)

    assert_receive :searching, 5_000
    assert Searches.paced(searches, "u", fn -> 2 end) == :busy
    true = Process.exit(pid, :kill)
    assert eventually(fn -> Searches.paced(searches, "u", fn -> 3 end) == {:ok, 3} end)
  end

  defp eventually(check, tries \\ 100) do
    cond do
      check.() ->
        true

      tries > 0 ->
        :ok = Process.sleep(5)
        eventually(check, tries - 1)

      true ->
        false
    end
  end
end
