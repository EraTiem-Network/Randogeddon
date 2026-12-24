defmodule Randogeddon.Tracker.Web.ServerStream do
  @moduledoc """
  A session's game server as the panel follows it (AdminRoutes.kt's `serverStream`): its state whenever it changes
  (`event: state`), its new log lines (`event: log`), both asked of the gateway every 750 ms, and once that the gateway
  can't be reached (`event: unreachable`, with what its client said: the stream is only for those who run the session);
  a keepalive while there is nothing, and its end once the follower may not any more
  (`Randogeddon.Tracker.Web.StreamSender`).
  """

  alias Randogeddon.Core.Models.LogLines
  alias Randogeddon.Core.Models.SessionServers
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.GameServerUnavailableError
  alias Randogeddon.Tracker.Web.StreamSender

  @poll_ms 750

  @doc "Answers `conn` with session `id`'s game server's stream, until the client goes or `still_allowed` says no more."
  @spec follow(Plug.Conn.t(), GameServerClient.t(), String.t(), (-> boolean())) :: Plug.Conn.t()
  def follow(conn, client, id, still_allowed) do
    conn |> StreamSender.open(still_allowed) |> loop(client, id, %{since: 0, state: nil, reachable: true})
  end

  defp loop({:closed, stream}, _client, _id, _seen), do: stream.conn

  defp loop(stream, client, id, seen) do
    {stream, seen} = step(stream, client, id, seen)
    :ok = Process.sleep(@poll_ms)
    stream |> StreamSender.looked() |> loop(client, id, seen)
  end

  defp step(stream, client, id, seen) do
    case asked(fn -> GameServerClient.state(client, id) end) do
      {:ok, state} -> stream |> state(state, seen) |> log(client, id)
      {:away, why} -> away(stream, seen, why)
    end
  end

  defp asked(question) do
    {:ok, question.()}
  rescue
    problem in GameServerUnavailableError -> {:away, problem.message}
  end

  defp state(stream, state, %{state: state, reachable: true} = seen), do: {stream, seen}

  defp state(stream, state, seen) do
    {StreamSender.event(stream, "state", SessionServers.state_to_json(state)), %{seen | state: state, reachable: true}}
  end

  # The new lines, and up to where they are read: a gateway that restarted counts from 1 again
  defp log({stream, seen}, client, id) do
    case asked(fn -> GameServerClient.log(client, id, seen.since) end) do
      {:ok, %{lines: [], last: last}} -> {stream, %{seen | since: last}}
      {:ok, lines} -> {StreamSender.event(stream, "log", LogLines.to_json(lines)), %{seen | since: lines.last}}
      {:away, why} -> away(stream, seen, why)
    end
  end

  # Said once, until it answers again
  defp away(stream, %{reachable: false} = seen, _why), do: {stream, seen}
  defp away(stream, seen, why), do: {StreamSender.event(stream, "unreachable", why), %{seen | reachable: false}}
end
