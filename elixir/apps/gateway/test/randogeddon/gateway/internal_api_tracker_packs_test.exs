defmodule Randogeddon.Gateway.InternalApiTrackerPacksTest do
  # The tracker packs' routes (InternalApi.kt's /internal/trackerpacks), on their own router: as InternalApi forwards
  # to it (its options in `conn.private.internal_api`) and on its own (its `init/1`'s). The packs' files go through the
  # shared folders' helper (Linux, built)
  use ExUnit.Case, async: false

  import Plug.Conn
  import Plug.Test
  import Randogeddon.Gateway.PackFiles

  alias Randogeddon.Gateway.InternalApi.TrackerPacks, as: Routes
  alias Randogeddon.Gateway.TrackerPacks

  @moduletag :shared_folder
  @moduletag :tmp_dir

  setup %{tmp_dir: tmp} do
    games = fn -> %{release: "0.6.8", games: ["Meadow Quest"], problem: nil} end
    locations = fn _game -> {:ok, %{"Bucket" => 1}} end
    packs = start_supervised!({TrackerPacks, dir: Path.join(tmp, "trackerpacks"), games: games, locations: locations})
    %{packs: packs}
  end

  defp call(method, path, body, packs, forwarded \\ true) do
    conn = conn(method, path, body)

    if forwarded do
      conn |> put_private(:internal_api, tracker_packs: packs) |> Routes.call(Routes.init([]))
    else
      Routes.call(conn, Routes.init(tracker_packs: packs))
    end
  end

  defp json(conn), do: JSON.decode!(conn.resp_body)

  @pack [
    {"manifest.json", ~s({"name": "Meadow", "game_name": "Meadow Quest", "package_version": "1.0"})},
    {"maps.json", ~s([{"name": "Overworld", "img": "images/overworld.png"}])},
    {"locations.json",
     ~s([{"name": "Old Well", "sections": [{"name": "Bucket"}], ) <>
       ~s("map_locations": [{"map": "Overworld", "x": 1, "y": 2}]}])}
  ]

  test "a pack is uploaded, listed, set and deleted", %{packs: packs} do
    assert %{status: 200} = conn = call(:get, "/", "", packs)
    assert json(conn) == %{"packs" => [], "games" => ["Meadow Quest"], "release" => "0.6.8"}

    zip = zip(@pack ++ [{"images/overworld.png", png(8, 8)}])
    upload = JSON.encode!(%{"fileName" => "meadow.zip", "base64" => Base.encode64(zip)})
    assert %{status: 200} = conn = call(:post, "/", upload, packs)
    assert %{"file" => "meadow.zip", "pack" => pack} = json(conn)
    assert %{"id" => "Meadow-1.0", "placed" => 1, "suggestion" => "Meadow Quest"} = pack

    assert %{status: 200} = conn = call(:get, "/", "", packs, false)
    assert [%{"id" => "Meadow-1.0", "images" => 1}] = json(conn)["packs"]

    setting = JSON.encode!(%{"game" => "Meadow Quest", "inUse" => true})
    assert %{status: 200} = conn = call(:put, "/Meadow-1.0", setting, packs)
    assert [%{"game" => "Meadow Quest", "inUse" => true}] = json(conn)["packs"]

    assert %{status: 200} = conn = call(:delete, "/Meadow-1.0", "", packs)
    assert json(conn)["packs"] == []
  end

  test "a change that can't be made is a 400 with why, a body that doesn't read too", %{packs: packs} do
    assert %{status: 400} = conn = call(:delete, "/Meadow-1.0", "", packs)
    assert json(conn) == %{"message" => "There is no tracker pack Meadow-1.0", "args" => %{}}
    assert %{status: 400} = conn = call(:put, "/Meadow-1.0", ~s({"inUse": "yes"}), packs)
    assert json(conn)["message"] == "The request doesn't read: inUse: not a boolean"
    assert %{status: 400} = conn = call(:post, "/", "{}", packs)
    assert json(conn)["message"] =~ "fileName: missing"
    # A refused upload is an answer of its own, with why
    refused = JSON.encode!(%{"fileName" => "x.zip", "base64" => "%%%"})
    assert %{status: 200} = conn = call(:post, "/", refused, packs)
    assert json(conn) == %{"file" => "x.zip", "error" => "not base64"}
  end

  test "another method is a 405 with what is allowed, another path a 404", %{packs: packs} do
    assert %{status: 405} = conn = call(:put, "/", "", packs)
    assert get_resp_header(conn, "allow") == ["GET, POST"]
    assert %{status: 405} = conn = call(:get, "/Meadow-1.0", "", packs)
    assert get_resp_header(conn, "allow") == ["PUT, DELETE"]
    assert %{status: 404} = call(:get, "/a/b", "", packs)
  end
end
