defmodule Randogeddon.Tracker.Web.Images do
  @moduledoc """
  How an image kept by the gateway is answered (TrackerPackRoutes.kt's `packImage`, GameIconRoutes.kt's picture): its
  bytes as its media type, with its hash as its ETag; `304 Not Modified` to a browser that has it (its `If-None-Match`
  names the ETag, weak or not, or `*`). How long a browser keeps it without asking is
  `Randogeddon.Tracker.Web.SecurityHeaders`'.
  """

  import Plug.Conn

  alias Randogeddon.Tracker.Sessions.PackFiles

  @doc "Answers `image`, or that the browser's is still the one."
  @spec answer(Plug.Conn.t(), PackFiles.image()) :: Plug.Conn.t()
  def answer(conn, image) do
    tag = "\"#{image.hash}\""
    conn = put_resp_header(conn, "etag", tag)
    asked = conn |> get_req_header("if-none-match") |> Enum.flat_map(&String.split(&1, ",")) |> Enum.map(&tag/1)

    if tag in asked or "*" in asked,
      do: send_resp(conn, 304, ""),
      else: conn |> put_resp_content_type(image.type, nil) |> send_resp(200, image.bytes)
  end

  defp tag(text), do: text |> String.trim() |> String.replace_prefix("W/", "")
end
