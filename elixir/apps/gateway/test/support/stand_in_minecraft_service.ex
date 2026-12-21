defmodule Randogeddon.Gateway.Test.StandInMinecraftService do
  @moduledoc """
  A stand-in of the minecraft service's API (`archipelago/minecraft_host.py`) for the Minecraft tests, as Kotlin's
  tests made one in `testApplication`: a Bandit on a free port of 127.0.0.1. Each request is told to the `test`
  process (`{:minecraft_service, method, target, authorization, body}`: the target with its query, the
  `Authorization` header or `nil`), then answered by `answer` (a function of the method, the path's parts and the
  body, giving the status and the JSON body).
  """

  @behaviour Plug

  import Plug.Conn

  @doc "Its Bandit's child spec, for `start_supervised!/1` (options: `test`, `answer`, `id`)."
  @spec child_spec(keyword()) :: Supervisor.child_spec()
  def child_spec(opts) do
    bandit = [plug: {__MODULE__, opts}, port: 0, ip: {127, 0, 0, 1}, startup_log: false]
    Supervisor.child_spec({Bandit, bandit}, id: {__MODULE__, Keyword.get(opts, :id, :minecraft_service)})
  end

  @doc "The address of a Bandit (`pid`): `http://127.0.0.1:<port>`, as `MINECRAFT_API` is given."
  @spec url(pid()) :: String.t()
  def url(pid) do
    {:ok, {_ip, port}} = ThousandIsland.listener_info(pid)
    "http://127.0.0.1:#{port}"
  end

  @impl Plug
  @spec init(keyword()) :: keyword()
  def init(opts), do: opts

  @impl Plug
  @spec call(Plug.Conn.t(), keyword()) :: Plug.Conn.t()
  def call(conn, opts) do
    {:ok, body, conn} = read_body(conn)
    authorization = conn |> get_req_header("authorization") |> List.first()
    target = if conn.query_string == "", do: conn.request_path, else: conn.request_path <> "?" <> conn.query_string
    send(Keyword.fetch!(opts, :test), {:minecraft_service, conn.method, target, authorization, body})
    {status, answer} = Keyword.fetch!(opts, :answer).(conn.method, conn.path_info, body)
    conn |> put_resp_content_type("application/json") |> send_resp(status, answer)
  end
end
