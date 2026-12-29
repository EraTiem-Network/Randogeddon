defmodule Randogeddon.Tracker.Web.StreamsEnd do
  @moduledoc """
  Ends the live streams when the tracker stops: the web server waits for its open connections, one group after the
  other, and a stream never ends by itself. Started after the endpoint, so it stops before it; a stream opened from then
  on ends at once. The pages connect again by themselves.
  """

  use GenServer

  alias Phoenix.PubSub
  alias Randogeddon.Tracker.Web.Streams

  @topic "streams:end"

  @doc "The process that ends the streams when it stops (`opts` aren't read)."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  @doc "The calling stream is told of the end with the message `:streams_end`."
  @spec subscribe() :: :ok | {:error, term()}
  def subscribe, do: PubSub.subscribe(Streams.pubsub(), @topic)

  @doc "The calling stream isn't told any more."
  @spec unsubscribe() :: :ok
  def unsubscribe, do: PubSub.unsubscribe(Streams.pubsub(), @topic)

  @doc "Whether the streams end now."
  @spec ended?() :: boolean()
  def ended?, do: :persistent_term.get(__MODULE__, false)

  @impl GenServer
  @spec init(keyword()) :: {:ok, nil}
  def init(_opts) do
    _ = Process.flag(:trap_exit, true)
    :ok = :persistent_term.put(__MODULE__, false)
    {:ok, nil}
  end

  @impl GenServer
  @spec terminate(term(), nil) :: :ok
  def terminate(_reason, _state) do
    :ok = :persistent_term.put(__MODULE__, true)
    PubSub.local_broadcast(Streams.pubsub(), @topic, :streams_end)
  end
end
