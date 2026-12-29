defmodule Randogeddon.Gateway.Test.StandInMultiServer do
  @moduledoc """
  A stand-in MultiServer for the relay's and the PopTracker entry's tests: a Bandit on a free port of 127.0.0.1
  whose WebSockets (on any path) speak like MultiServer. Each new connection gets the `room_info` frame first
  (default `[{"cmd":"RoomInfo"}]`); each text frame it gets is told to the `test` process
  (`{:multi_server, :seen, text}`, as each connection is: `{:multi_server, :opened}`). Then it answers:

    * `answers: :connect` (default) - `[{"cmd":"Connected"}]` to a frame that has `"Connect"` in it (it takes everyone
      in, as MultiServer does a group)
    * `answers: :packets` - each `Connect` packet with `[{"cmd":"Connected","team":0,"slot":1}]`, each
      `GetDataPackage` with the `packages` (game name => its data package's JSON text) of the games asked for that it
      has, as MultiServer answers
    * `answers: :refuse` - `[{"cmd":"ConnectionRefused","errors":["InvalidSlot"]}]` to a frame that has `"Connect"`
      in it

  With `compress: true` it compresses where the client offers to, as MultiServer does, and tells the test what was
  offered (`{:multi_server, :offered, extensions}`, the request's header).

  With `close_after_connect: true` it closes the connection (1000, "Bye") right after its answer to a `Connect`.
  """

  @behaviour Plug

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
    compress = Keyword.get(opts, :compress, false)

    if compress,
      do: send(opts[:test], {:multi_server, :offered, Plug.Conn.get_req_header(conn, "sec-websocket-extensions")})

    conn
    |> WebSockAdapter.upgrade(__MODULE__.Socket, opts, max_frame_size: 0, compress: compress)
    |> Plug.Conn.halt()
  end

  @doc "MultiServer's answer to a `GetDataPackage` for `games`, from `packages`: the ones it has, the others left out."
  @spec data_package([String.t()], %{optional(String.t()) => String.t()}) :: String.t()
  def data_package(games, packages) do
    entries = for game <- Enum.uniq(games), Map.has_key?(packages, game), do: [JSON.encode!(game), ?:, packages[game]]

    IO.iodata_to_binary([
      ~s([{"cmd":"DataPackage","data":{"games":{),
      Enum.intersperse(entries, ?,),
      "}}}]"
    ])
  end

  defmodule Socket do
    @moduledoc false
    @behaviour WebSock

    alias Randogeddon.Gateway.Test.StandInMultiServer

    @refused ~s([{"cmd":"ConnectionRefused","errors":["InvalidSlot"]}])

    @impl WebSock
    @spec init(keyword()) :: WebSock.handle_result()
    def init(opts) do
      send(opts[:test], {:multi_server, :opened})
      {:push, {:text, Keyword.get(opts, :room_info, ~s([{"cmd":"RoomInfo"}]))}, opts}
    end

    @impl WebSock
    @spec handle_in({binary(), keyword()}, keyword()) :: WebSock.handle_result()
    def handle_in({text, opcode: :text}, opts) do
      send(opts[:test], {:multi_server, :seen, text})

      case answers(text, opts) do
        [] -> {:ok, opts}
        frames -> answered(Enum.map(frames, &{:text, &1}), opts)
      end
    end

    def handle_in(_frame, opts), do: {:ok, opts}

    defp answered(frames, opts) do
      if Keyword.get(opts, :close_after_connect, false),
        do: {:stop, :normal, {1000, "Bye"}, frames, opts},
        else: {:push, frames, opts}
    end

    @impl WebSock
    @spec handle_info(term(), keyword()) :: WebSock.handle_result()
    def handle_info(_message, opts), do: {:ok, opts}

    defp answers(text, opts) do
      case Keyword.get(opts, :answers, :connect) do
        :connect -> if String.contains?(text, ~s("Connect")), do: [~s([{"cmd":"Connected"}])], else: []
        :refuse -> if String.contains?(text, ~s("Connect")), do: [@refused], else: []
        :packets -> text |> JSON.decode!() |> Enum.flat_map(&answer(&1, opts))
      end
    end

    defp answer(%{"cmd" => "GetDataPackage"} = packet, opts) do
      [StandInMultiServer.data_package(Map.get(packet, "games", []), Keyword.get(opts, :packages, %{}))]
    end

    defp answer(%{"cmd" => "Connect"}, _opts), do: [~s([{"cmd":"Connected","team":0,"slot":1}])]
    defp answer(_packet, _opts), do: []
  end
end
