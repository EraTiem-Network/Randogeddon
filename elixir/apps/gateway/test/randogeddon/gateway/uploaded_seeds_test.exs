defmodule Randogeddon.Gateway.UploadedSeedsTest do
  # Uploaded seeds: the zip checked and written anew, seed_info.py's answer (a stand-in) checked (UploadedSeedsTest.kt).
  # The zips are made here as Java's ZipOutputStream makes them (deflated, their sizes after the data), and as other
  # zip programs do (sizes in the header, stored)
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Models.SeedUpload
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.UploadedSeeds
  alias Randogeddon.Gateway.UploadedZip

  @moduletag :tmp_dir

  # A zip of `files` ({name, content}): deflated with a data descriptor (as Java writes one), or `stored` with its
  # sizes in the header
  defp zip(files, opts \\ []) do
    descriptor = not Keyword.get(opts, :stored, false)

    {locals, centrals, size} =
      Enum.reduce(files, {[], [], 0}, fn {name, content}, {locals, centrals, at} ->
        {method, data} = if descriptor, do: {8, deflate(content)}, else: {0, content}
        local = local(name, content, method, data, descriptor)
        record = central(name, content, method, data, descriptor, at)
        {[locals, local], [centrals, record], at + IO.iodata_length(local)}
      end)

    count = length(files)
    directory = IO.iodata_length(centrals)
    closing = <<"PK", 5, 6, 0::32, count::little-16, count::little-16, directory::little-32, size::little-32, 0::16>>
    IO.iodata_to_binary([locals, centrals, closing])
  end

  defp local(name, content, method, data, true) do
    header = <<"PK", 3, 4, 20::little-16, 8::little-16, method::little-16, 0::32, 0::32, 0::32, 0::32>>
    sizes = <<"PK", 7, 8, :erlang.crc32(content)::little-32, byte_size(data)::little-32, byte_size(content)::little-32>>
    [header, <<byte_size(name)::little-16, 0::16>>, name, data, sizes]
  end

  defp local(name, content, method, data, false) do
    crc = :erlang.crc32(content)
    header = <<"PK", 3, 4, 20::little-16, 0::16, method::little-16, 0::32, crc::little-32>>
    sizes = <<byte_size(data)::little-32, byte_size(content)::little-32, byte_size(name)::little-16, 0::16>>
    [header, sizes, name, data]
  end

  defp central(name, content, method, data, descriptor, at) do
    flags = if descriptor, do: 8, else: 0
    crc = :erlang.crc32(content)

    [
      <<"PK", 1, 2, 20::little-16, 20::little-16, flags::little-16, method::little-16, 0::32, crc::little-32>>,
      <<byte_size(data)::little-32, byte_size(content)::little-32, byte_size(name)::little-16, 0::16, 0::16, 0::16>>,
      <<0::16, 0::32, at::little-32>>,
      name
    ]
  end

  defp deflate(content) do
    z = :zlib.open()
    :ok = :zlib.deflateInit(z, :default, :deflated, -15, 8, :default)
    data = z |> :zlib.deflate(content, :finish) |> IO.iodata_to_binary()
    :ok = :zlib.deflateEnd(z)
    :ok = :zlib.close(z)
    data
  end

  defp refused(bytes, dir) do
    out = Path.join(dir, "refused.zip")
    assert {:error, why} = UploadedZip.clean(bytes, out)
    refute File.exists?(out)
    why
  end

  defp unzipped(path) do
    {:ok, files} = :zip.unzip(String.to_charlist(path), [:memory])
    Map.new(files, fn {name, content} -> {List.to_string(name), content} end)
  end

  # What seed_info.py would answer, written by a stand-in
  defp slots_are(home, game) do
    answer =
      ~s({"seed_name":"123","version":"0.6.8","slots":[{"slot":1,"name":"Alice","game":"APQuest"},) <>
        ~s({"slot":2,"name":"Locks","game":"#{game}"}]})

    File.write!(Path.join(home, "seed_info.py"), "echo '#{answer}' > \"$2\"\n")
  end

  test "a seed zip is written anew with the files it has", %{tmp_dir: dir} do
    out = Path.join(dir, "seed.zip")

    files = [
      {"AP_123.archipelago", "multidata"},
      {"AP_123_Spoiler.txt", "spoiler"},
      {"AP_123_P1_Alice.aplttp", "patch"},
      {"AP_123_P2_Bob (1).apz5", "patch two"}
    ]

    for opts <- [[], [stored: true]] do
      assert {:ok, entries} = UploadedZip.clean(zip(files, opts), out)
      assert entries.files == 2
      assert entries.spoiler == "ap_123_spoiler.txt"
      assert unzipped(out) == Map.new(files)
    end

    # Without a spoiler log and without files for players
    assert UploadedZip.clean(zip([{"AP_9.archipelago", "m"}]), out) ==
             {:ok, %{multidata: "ap_9.archipelago", spoiler: nil, files: 0}}
  end

  test "what isn't a seed's file is refused, with the reason", %{tmp_dir: dir} do
    seed = {"AP_1.archipelago", "m"}
    # Paths out of it, folders, and names Archipelago doesn't give
    for name <-
          ["../AP_1.txt", "AP_dir/AP_1.txt", "/AP_1.txt", "AP_a\\b.txt", "notes.txt", "AP_x:stream", "AP_1."] ++
            [".AP_hidden", "AP_folder/"] do
      assert refused(zip([seed, {name, "x"}]), dir) =~ "isn't a file of a seed", name
    end

    # The same name twice (also for a file system that doesn't tell upper and lower case apart)
    assert refused(zip([seed, {"AP_1_P1.apz5", "a"}, {"AP_1_p1.APZ5", "b"}]), dir) =~ "twice"
    assert refused(zip([{"AP_1_Spoiler.txt", "s"}]), dir) =~ "no .archipelago"
    assert refused(zip([seed, {"AP_2.archipelago", "m"}]), dir) =~ "more than one .archipelago"
    assert refused(zip([seed, {"AP_1_Spoiler.txt", "s"}, {"AP_2_Spoiler.txt", "s"}]), dir) =~ "more than one spoiler"
    assert refused("not a zip at all", dir) =~ "isn't a zip file"
    assert refused("", dir) =~ "isn't a zip file"
    many = for n <- 1..UploadedZip.max_files(), do: {"AP_1_P#{n}.txt", ""}
    assert refused(zip([seed | many], stored: true), dir) =~ "more than #{UploadedZip.max_files()} files"
  end

  test "an upload that broke off is refused as no seed's zip", %{tmp_dir: dir} do
    # Within an entry
    noise = :crypto.strong_rand_bytes(200_000)

    for opts <- [[], [stored: true]] do
      bytes = zip([{"AP_1.archipelago", noise}], opts)
      assert refused(binary_part(bytes, 0, div(byte_size(bytes), 2)), dir) =~ "isn't a zip file Archipelago made"
    end

    # Between two entries: what is before reads as a zip, but its directory at the end is missing
    whole = zip([{"AP_1.archipelago", "multidata"}, {"AP_1_P1_Alice.aplttp", "patch"}], stored: true)
    {directory, _} = :binary.match(whole, <<"PK", 1, 2>>)
    assert refused(binary_part(whole, 0, directory), dir) =~ "isn't a zip file Archipelago made"
  end

  test "data that isn't what its header says is refused", %{tmp_dir: dir} do
    bytes = zip([{"AP_1.archipelago", "multidata"}], stored: true)
    [before, rest] = :binary.split(bytes, "multidata")
    assert refused(before <> "multidatA" <> rest, dir) =~ "has another CRC"
  end

  test "a spoiler log larger than one is read whole is refused", %{tmp_dir: dir} do
    spoiler = String.duplicate("a", UploadedZip.max_spoiler() + 1)
    assert refused(zip([{"AP_1.archipelago", "m"}, {"AP_1_Spoiler.txt", spoiler}]), dir) =~ "spoiler log is larger than"
  end

  describe "an upload" do
    @describetag :linux
    @describetag :shared_folder

    setup %{tmp_dir: tmp} do
      root = Path.join(tmp, "archipelago")
      home = Path.join(root, "0.6.8")
      File.mkdir_p!(home)
      File.write!(Path.join(home, "MultiServer.py"), "")
      data = Path.join(tmp, "data")
      now = :counters.new(1, [])

      seeds =
        start_supervised!(
          {UploadedSeeds,
           ap_root: root,
           data_dir: data,
           python: "sh",
           user: nil,
           temp_parent: Path.join(tmp, "temp"),
           clock: fn -> :counters.get(now, 1) end}
        )

      upload = %SeedUpload{file_name: "AP_1.zip", base64: Base.encode64(zip([{"AP_1.archipelago", "m"}]))}
      %{home: home, data: data, seeds: seeds, upload: upload, now: now}
    end

    test "only a release the gateway has reads a seed", ctx do
      for release <- ["0.6.8/../0.6.8", "./0.6.8", "..", "0.6.9"] do
        assert {:error, why} = UploadedSeeds.take(ctx.seeds, %{ctx.upload | ap_version: release})
        assert why =~ "isn't here", release
      end

      assert {:error, "it isn't base64"} = UploadedSeeds.take(ctx.seeds, %{ctx.upload | base64: "not base64!"})
    end

    test "a seed with a Lockageddon or a World Locks slot is refused, any other is taken", ctx do
      for game <- ["Lockageddon", "World Locks"] do
        slots_are(ctx.home, game)

        assert UploadedSeeds.take(ctx.seeds, %{ctx.upload | ap_version: "0.6.8"}) ==
                 {:error, "it has a #{game} slot (Locks): locks only work for a seed generated here"}
      end

      slots_are(ctx.home, "Hollow Knight")
      assert {:ok, info} = UploadedSeeds.take(ctx.seeds, ctx.upload)
      assert Enum.map(info.slots, & &1.name) == ["Alice", "Locks"]
      assert {info.seed_name, info.release, info.generated_with} == {"123", "0.6.8", "0.6.8"}
      assert {info.spoiler, info.files} == {false, 0}
      assert info.token =~ ~r/\A[0-9a-f]{32}\z/
      # Only the one taken waits
      assert File.ls!(Path.join(ctx.data, "seed-uploads")) == [info.token <> ".zip"]
    end

    test "a seed that can't be read says why, from its last line", ctx do
      File.write!(Path.join(ctx.home, "seed_info.py"), "echo working\necho 'ValueError: not a multidata'\nexit 1\n")

      assert UploadedSeeds.take(ctx.seeds, ctx.upload) ==
               {:error, "it can't be read as a seed (ValueError: not a multidata)"}

      File.write!(Path.join(ctx.home, "seed_info.py"), ~s(echo '{"problem":"it is from Archipelago 0.4"}' > "$2"\n))
      assert UploadedSeeds.take(ctx.seeds, ctx.upload) == {:error, "it is from Archipelago 0.4"}
      File.write!(Path.join(ctx.home, "seed_info.py"), ~s(echo '{"seed_name":"../x","slots":[]}' > "$2"\n))
      assert UploadedSeeds.take(ctx.seeds, ctx.upload) == {:error, "its seed has no name Archipelago gives one"}
      File.write!(Path.join(ctx.home, "seed_info.py"), ~s(echo '{"seed_name":"123","slots":[]}' > "$2"\n))
      assert UploadedSeeds.take(ctx.seeds, ctx.upload) == {:error, "it has no slot for a player"}
      # Nothing of them waits
      assert File.ls!(Path.join(ctx.data, "seed-uploads")) == []
    end

    test "a taken seed becomes a session's once, waits an hour, and can be dropped", ctx do
      slots_are(ctx.home, "Hollow Knight")
      {:ok, info} = UploadedSeeds.take(ctx.seeds, ctx.upload)
      assert {:ok, ^info} = UploadedSeeds.install(ctx.seeds, "brave-otter", info.token)
      assert File.regular?(Path.join(ctx.data, "sessions/brave-otter/AP_123.zip"))
      assert UploadedSeeds.install(ctx.seeds, "quiet-fox", info.token) == nil

      # A session with a seed takes no other
      {:ok, again} = UploadedSeeds.take(ctx.seeds, ctx.upload)

      assert {:error, {:conflict, "Session brave-otter has a seed already"}} =
               UploadedSeeds.install(ctx.seeds, "brave-otter", again.token)

      assert UploadedSeeds.drop(ctx.seeds, again.token)
      refute UploadedSeeds.drop(ctx.seeds, again.token)

      # An hour later it is gone
      {:ok, late} = UploadedSeeds.take(ctx.seeds, ctx.upload)
      :counters.add(ctx.now, 1, 60 * 60_000 + 1)
      assert UploadedSeeds.install(ctx.seeds, "quiet-fox", late.token) == nil
      assert File.ls!(Path.join(ctx.data, "seed-uploads")) == []
      assert SessionDirs.seed(SessionDirs.new(ctx.data), "quiet-fox") == nil
    end

    test "at most 8 wait at once", ctx do
      slots_are(ctx.home, "Hollow Knight")
      for _ <- 1..8, do: assert({:ok, _} = UploadedSeeds.take(ctx.seeds, ctx.upload))

      assert UploadedSeeds.take(ctx.seeds, ctx.upload) ==
               {:error, "too many uploaded seeds wait for their session; try again later"}
    end
  end
end
