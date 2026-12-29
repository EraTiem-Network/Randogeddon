defmodule Randogeddon.Tracker.Web.StreamsTest do
  @moduledoc "A session's live stream without a session: when it ends, and how many are open at once."
  use ExUnit.Case, async: false

  import Plug.Test, only: [conn: 2]

  alias Randogeddon.Tracker.Web.Streams
  alias Randogeddon.Tracker.Web.StreamsEnd

  setup do
    start_supervised!({Phoenix.PubSub, name: Streams.pubsub()})
    start_supervised!(Streams)
    :ok
  end

  test "a stream sends the summary at once and ends when its session is gone" do
    shown = start_supervised!({Agent, fn -> {1, ~s({"a":1})} end})
    version = fn -> Agent.get(shown, &elem(&1, 0)) end
    json = fn -> Agent.get(shown, &elem(&1, 1)) end

    stream = Task.async(fn -> Streams.follow(conn(:get, "/stream"), "otter", version, json, fn -> true end) end)
    # It goes on while its session is there, and nothing changes
    assert Task.yield(stream, 200) == nil
    :ok = Agent.update(shown, fn _shown -> {:gone, nil} end)

    answer = Task.await(stream)
    assert {answer.status, answer.resp_body} == {200, ~s(data: {"a":1}\nevent: state\n\n)}
  end

  test "the streams end at once when the tracker stops, and none opens any more" do
    on_exit(fn -> :persistent_term.erase(StreamsEnd) end)
    start_supervised!(StreamsEnd)
    follow = fn -> Streams.follow(conn(:get, "/stream"), "otter", fn -> 1 end, fn -> "a" end, fn -> true end) end

    streams = for _ <- 1..3, do: Task.async(follow)
    assert Task.yield_many(streams, 200) |> Enum.all?(&(elem(&1, 1) == nil))
    :ok = stop_supervised(StreamsEnd)
    assert [%{status: 200}, %{status: 200}, %{status: 200}] = Task.await_many(streams, 1_000)
    assert Task.await(Task.async(follow), 1_000).status == 200
  end

  test "a stream that waits holds nothing of what sending took" do
    shown = start_supervised!({Agent, fn -> {1, "a\r\nb"} end})
    version = fn -> Agent.get(shown, &elem(&1, 0)) end

    # As the login's look and a summary built here do: several MB for a moment
    json = fn ->
      numbers = Enum.to_list(1..500_000)
      if Enum.sum(numbers) > 0, do: Agent.get(shown, &elem(&1, 1))
    end

    stream = Task.async(fn -> Streams.follow(conn(:get, "/stream"), "otter", version, json, fn -> true end) end)
    assert Task.yield(stream, 300) == nil
    {:memory, bytes} = Process.info(stream.pid, :memory)
    assert bytes < 500_000

    :ok = Agent.update(shown, fn _shown -> {2, nil} end)
    assert Task.await(stream).resp_body == "data: a\ndata: b\nevent: state\n\n"
  end

  test "only so many streams of one key are open at once" do
    inner = fn -> Streams.counted("mara", 1, fn -> :second end) end
    assert Streams.counted("mara", 1, fn -> {inner.(), Streams.open("mara")} end) == {nil, 1}
    # 0: as many as they like; none is counted once it ended
    assert Streams.counted("mara", 0, fn -> Streams.counted("mara", 0, fn -> :second end) end) == :second
    assert Streams.open("mara") == 0
  end
end
