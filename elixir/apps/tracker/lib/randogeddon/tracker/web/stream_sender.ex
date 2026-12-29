defmodule Randogeddon.Tracker.Web.StreamSender do
  @moduledoc """
  What every stream of the API does (Streams.kt's `StreamSender`), a session's summary's
  (`Randogeddon.Tracker.Web.Streams`) and its game server's (`Randogeddon.Tracker.Web.ServerStream`): server-sent
  events as a chunked response (`text/event-stream`), a keepalive comment while nothing was sent for 15 s (an idle
  proxy would cut it), and every 30 s a look whether whoever follows it still may.

  A stream goes through its steps as `{:ok, stream}` while it is open and `{:closed, stream}` once it ended (the client
  went, its login no longer holds, or the tracker stops): each step takes it as the one before left it, and does nothing to a closed one.
  """

  import Plug.Conn

  alias Randogeddon.Tracker.Web.StreamsEnd

  @keepalive_ms 15_000
  @login_check_ms 30_000

  @enforce_keys [:conn, :allowed, :sent_at, :checked_at]
  defstruct [:conn, :allowed, :sent_at, :checked_at]

  @typedoc "An open stream: its answer, whether it may go on (asked every 30 s), when it sent and looked last."
  @type t :: %__MODULE__{
          conn: Plug.Conn.t(),
          allowed: (-> boolean()),
          sent_at: integer(),
          checked_at: integer()
        }

  @typedoc "A stream after a step."
  @type step :: {:ok, t()} | {:closed, t()}

  @doc "Answers `conn` with a stream, open while `still_allowed` says so."
  @spec open(Plug.Conn.t(), (-> boolean())) :: step()
  def open(conn, still_allowed) do
    now = now()
    {:ok, %__MODULE__{conn: chunked(conn), allowed: still_allowed, sent_at: now, checked_at: now}}
  end

  @doc "A stream that isn't let open (too many at once): an empty one."
  @spec refused(Plug.Conn.t()) :: Plug.Conn.t()
  def refused(conn), do: chunked(conn)

  defp chunked(conn), do: conn |> put_resp_content_type("text/event-stream", nil) |> send_chunked(200)

  @doc "Sends the event `name` with `data` (each of its lines a `data:` line, as Ktor writes them)."
  @spec event(step(), String.t(), String.t()) :: step()
  def event(step, name, data) do
    lines = for line <- :binary.split(data, ["\r\n", "\n", "\r"], [:global]), do: ["data: ", line, "\n"]
    step = write(step, [lines, "event: ", name, "\n\n"])
    # Until the next event it only waits, for minutes perhaps: what sending this one left behind (several MB, a
    # stream) goes now, not at a collection that never comes
    true = :erlang.garbage_collect()
    step
  end

  @doc "The stream goes on: its login looked at when that is due, a keepalive when nothing was sent for a while."
  @spec looked(step()) :: step()
  def looked({:closed, stream}), do: {:closed, stream}

  def looked({:ok, stream}) do
    now = now()

    cond do
      StreamsEnd.ended?() -> {:closed, stream}
      now - stream.checked_at < @login_check_ms -> kept_alive(stream, now)
      stream.allowed.() -> kept_alive(%{stream | checked_at: now}, now)
      true -> {:closed, stream}
    end
  end

  defp kept_alive(stream, now) do
    if now - stream.sent_at >= @keepalive_ms, do: write({:ok, stream}, ": keepalive\n\n"), else: {:ok, stream}
  end

  @doc "The stream ends here."
  @spec close(step()) :: step()
  def close({_open_or_closed, stream}), do: {:closed, stream}

  defp write({:closed, stream}, _text), do: {:closed, stream}

  defp write({:ok, stream}, text) do
    case chunk(stream.conn, text) do
      {:ok, conn} -> {:ok, %{stream | conn: conn, sent_at: now()}}
      {:error, _closed} -> {:closed, stream}
    end
  end

  defp now, do: System.monotonic_time(:millisecond)
end
