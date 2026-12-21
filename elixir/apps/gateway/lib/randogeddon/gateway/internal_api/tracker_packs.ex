defmodule Randogeddon.Gateway.InternalApi.TrackerPacks do
  @moduledoc """
  The tracker packs' routes of the internal API (InternalApi.kt's `/internal/trackerpacks`), forwarded to by
  `Randogeddon.Gateway.InternalApi` after its token check (`forward "/internal/trackerpacks", to: ...`): the list, an
  upload, a pack's setting (its game, variant and use) and its deletion (`Randogeddon.Gateway.TrackerPacks`). A change
  that can't be made is a 400 with why (`ApiError`), as Kotlin's `TrackerPackProblem` was.

  Its options are taken as InternalApi takes its own: forwarded to, InternalApi's options (in
  `conn.private.internal_api`, its `:tracker_packs` the `Randogeddon.Gateway.TrackerPacks` server); on its own (the
  tests), those of its `init/1` (`:tracker_packs`). A body is read up to 128 MiB, as InternalApi reads one (a pack of
  64 MB comes as base64): more is a 413 with nothing in it; one that isn't the route's JSON a 400 with why.
  """

  use Plug.Router, copy_opts_to_assign: :tracker_packs_api

  alias Randogeddon.Core.Models.TrackerPackList
  alias Randogeddon.Core.Models.TrackerPackResult
  alias Randogeddon.Core.Models.TrackerPackSetting
  alias Randogeddon.Core.Models.TrackerPackUpload
  alias Randogeddon.Gateway.InternalApi
  alias Randogeddon.Gateway.TrackerPacks

  # The most of a body that is read, and how much of it at once (InternalApi's)
  @max_body 128 * 1024 * 1024
  @body_piece 1024 * 1024

  plug :take_options
  plug :match
  plug :dispatch

  get "/" do
    send_json(conn, 200, TrackerPackList.to_json(TrackerPacks.list(packs(conn))))
  end

  post "/" do
    with {:ok, upload, conn} <- read_json(conn, &TrackerPackUpload.from_json/1) do
      send_json(conn, 200, TrackerPackResult.to_json(TrackerPacks.upload(packs(conn), upload)))
    end
  end

  put "/:pack" do
    with {:ok, setting, conn} <- read_json(conn, &TrackerPackSetting.from_json/1) do
      answer(conn, TrackerPacks.set(packs(conn), pack, setting))
    end
  end

  delete "/:pack" do
    answer(conn, TrackerPacks.delete(packs(conn), pack))
  end

  match "/", do: method_not_allowed(conn, "GET, POST")
  match "/:_pack", do: method_not_allowed(conn, "PUT, DELETE")
  match _, do: send_resp(conn, 404, "")

  # InternalApi's options where it forwarded the call, else this router's own
  defp take_options(conn, _options) do
    case conn.private do
      %{internal_api: options} -> put_private(conn, :tracker_packs_api, options)
      _other -> put_private(conn, :tracker_packs_api, conn.assigns.tracker_packs_api)
    end
  end

  defp packs(conn), do: conn.private.tracker_packs_api[:tracker_packs]

  defp answer(conn, {:ok, list}), do: send_json(conn, 200, TrackerPackList.to_json(list))
  defp answer(conn, {:error, why}), do: InternalApi.api_error(conn, 400, why)

  defp method_not_allowed(conn, allowed), do: conn |> put_resp_header("allow", allowed) |> send_resp(405, "")

  defp read_json(conn, parse) do
    case read_all(conn, [], 0) do
      {:ok, body, conn} ->
        case parse.(body) do
          {:ok, value} -> {:ok, value, conn}
          {:error, why} -> InternalApi.api_error(conn, 400, "The request doesn't read: #{why}")
        end

      {:too_large, conn} ->
        send_resp(conn, 413, "")
    end
  end

  defp read_all(conn, read, size) do
    case read_body(conn, length: @body_piece, read_length: @body_piece) do
      {:error, reason} ->
        raise "The request's body can't be read: #{inspect(reason)}"

      {_more, data, conn} when size + byte_size(data) > @max_body ->
        {:too_large, conn}

      {:ok, data, conn} ->
        {:ok, IO.iodata_to_binary([read, data]), conn}

      {:more, data, conn} ->
        read_all(conn, [read, data], size + byte_size(data))
    end
  end

  # JSON as `ApiJson` writes it, as Ktor sends it (UTF-8)
  defp send_json(conn, status, json), do: conn |> put_resp_content_type("application/json") |> send_resp(status, json)
end
