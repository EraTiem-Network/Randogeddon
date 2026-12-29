defmodule Randogeddon.Tracker.Test.StandInMultiServer do
  @moduledoc """
  A stand-in MultiServer for the tracker's connection tests: a Bandit on a free port of 127.0.0.1 whose WebSockets
  (on any path) speak like MultiServer. Each new connection gets `room_info` first (default: the fixtures' RoomInfo of
  seed 1234). The `test` process is told of each connection (`{:multi_server, :opened, socket}`) and of each packet
  it gets (`{:multi_server, :packet, socket, packet}`, decoded), a `Connect` also as
  `{:multi_server, :connect, socket, packet}`. A `Connect` is answered with `connected` (a function of the slot's
  name giving the frame's text); with `refuse: true` with `ConnectionRefused` (`InvalidSlot`).

  The test speaks through a socket's process (`socket` above): `{:push, text}` sends a frame, `:drop` closes the
  connection (1000).
  """

  @behaviour Plug

  alias Randogeddon.Tracker.StateFixtures

  @doc "Its Bandit's child spec, for `start_supervised!/1`."
  @spec child_spec(keyword()) :: Supervisor.child_spec()
  def child_spec(opts) do
    bandit = [plug: {__MODULE__, opts}, port: 0, ip: {127, 0, 0, 1}, startup_log: false]
    Supervisor.child_spec({Bandit, bandit}, id: {__MODULE__, Keyword.get(opts, :id, :multi_server)})
  end

  @doc "The port a Bandit (`pid`) listens on."
  @spec port(pid()) :: :inet.port_number()
  def port(pid) do
    {:ok, {_ip, port}} = ThousandIsland.listener_info(pid)
    port
  end

  @impl Plug
  @spec init(keyword()) :: keyword()
  def init(opts), do: opts

  @impl Plug
  @spec call(Plug.Conn.t(), keyword()) :: Plug.Conn.t()
  def call(conn, opts) do
    conn |> WebSockAdapter.upgrade(__MODULE__.Socket, opts, max_frame_size: 0) |> Plug.Conn.halt()
  end

  @doc "The fixtures' RoomInfo (seed 1234) as MultiServer sends it."
  @spec room_info() :: String.t()
  def room_info, do: "[" <> StateFixtures.room_info_text() <> "]"

  defmodule Socket do
    @moduledoc false
    @behaviour WebSock

    alias Randogeddon.Tracker.Test.StandInMultiServer

    @refused ~s([{"cmd":"ConnectionRefused","errors":["InvalidSlot"]}])

    @impl WebSock
    @spec init(keyword()) :: WebSock.handle_result()
    def init(opts) do
      send(opts[:test], {:multi_server, :opened, self()})
      {:push, {:text, Keyword.get(opts, :room_info, StandInMultiServer.room_info())}, opts}
    end

    @impl WebSock
    @spec handle_in({binary(), keyword()}, keyword()) :: WebSock.handle_result()
    def handle_in({text, opcode: :text}, opts) do
      frames = text |> JSON.decode!() |> Enum.flat_map(&seen(&1, opts))

      if frames == [], do: {:ok, opts}, else: {:push, Enum.map(frames, &{:text, &1}), opts}
    end

    def handle_in(_frame, opts), do: {:ok, opts}

    @impl WebSock
    @spec handle_info(term(), keyword()) :: WebSock.handle_result()
    def handle_info({:push, text}, opts), do: {:push, {:text, text}, opts}
    def handle_info(:drop, opts), do: {:stop, :normal, {1000, "Bye"}, opts}
    def handle_info(_message, opts), do: {:ok, opts}

    defp seen(packet, opts) do
      send(opts[:test], {:multi_server, :packet, self(), packet})
      answer(packet, opts)
    end

    defp answer(%{"cmd" => "Connect", "name" => name} = packet, opts) do
      send(opts[:test], {:multi_server, :connect, self(), packet})
      if Keyword.get(opts, :refuse, false), do: [@refused], else: [Keyword.fetch!(opts, :connected).(name)]
    end

    defp answer(_packet, _opts), do: []
  end
end
