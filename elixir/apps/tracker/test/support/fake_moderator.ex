defmodule Randogeddon.Tracker.Test.FakeModerator do
  @moduledoc """
  A stand-in for the moderator (`Randogeddon.Tracker.Accounts.Moderator`): answers each check with what `answers/2` set
  last (a taken picture at first) and keeps what it was asked with (`asked/1`).
  """

  import ExUnit.Callbacks, only: [start_supervised!: 1]

  alias Plug.Conn
  alias Randogeddon.Core.TestImages
  alias Randogeddon.Tracker.Accounts.Moderator

  @key "moderator-key"

  @typedoc "An answer: its status and JSON (or text), or a failed connection."
  @type answer :: {pos_integer(), term()} | :closed

  @doc "Starts it for one test: the client that asks it, and itself."
  @spec start() :: {Moderator.t(), pid()}
  def start do
    fake = start_supervised!({Agent, fn -> {taken(), []} end})
    plug = fn conn -> answer(fake, conn) end
    {%Moderator{url: "http://moderator.test", key: @key, req_options: [plug: plug]}, fake}
  end

  @doc "The key it is asked with."
  @spec key() :: String.t()
  def key, do: @key

  @doc "A picture it takes, answered as `clean`."
  @spec taken(binary()) :: {200, map()}
  def taken(clean \\ TestImages.webp(256, 256)) do
    {200, %{"ok" => true, "reasons" => [], "scores" => %{"sexual" => 0.01}, "image" => Base.encode64(clean)}}
  end

  @doc "A picture it refuses."
  @spec refused([String.t()]) :: {200, map()}
  def refused(reasons), do: {200, %{"ok" => false, "reasons" => reasons, "scores" => %{"hate" => 0.98}}}

  @doc "What it answers from now on."
  @spec answers(pid(), answer()) :: :ok
  def answers(fake, answer), do: Agent.update(fake, fn {_before, asked} -> {answer, asked} end)

  @doc "What it was asked, the last one first: method, path, key and body."
  @spec asked(pid()) :: [{String.t(), String.t(), [String.t()], binary()}]
  def asked(fake), do: Agent.get(fake, fn {_answer, asked} -> asked end)

  defp answer(fake, conn) do
    {:ok, body, conn} = Conn.read_body(conn)
    request = {conn.method, conn.request_path, Conn.get_req_header(conn, "x-key"), body}

    case Agent.get_and_update(fake, fn {answer, asked} -> {answer, {answer, [request | asked]}} end) do
      :closed -> Req.Test.transport_error(conn, :closed)
      {status, text} when is_binary(text) -> Conn.send_resp(conn, status, text)
      {status, json} -> Conn.send_resp(conn, status, JSON.encode!(json))
    end
  end
end
