defmodule Randogeddon.Gateway.PackSprites do
  @moduledoc """
  A pack's item images on a few PNG sheets: the gateway decodes no images, so a script of its own
  (`archipelago/pack_sprites.py`, beside list_games.py in each Archipelago release's directory) makes them with
  Archipelago's Python and its Pillow, as Archipelago's user, reading the images straight from the pack's zip.

  `bake/3` runs pack_sprites.py of the newest Archipelago release: as Archipelago's user, in a temporary directory of
  its own (`Randogeddon.Gateway.ProcessTemp`) that holds the job, a copy of the pack's zip (only read by it) and its
  answer, for at most two minutes. Its answer (`sprites.json`, the sheets) is read as anything that user wrote: only
  regular files, size-limited (`Randogeddon.Gateway.SharedFolder`), and every number of it checked against the sheet
  it names (`sprites_of/3`).
  """

  require Logger

  alias Randogeddon.Core.ImageHeaders
  alias Randogeddon.Gateway.Archipelago
  alias Randogeddon.Gateway.Confine
  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.LogSecrets
  alias Randogeddon.Gateway.PackItemsReader
  alias Randogeddon.Gateway.PackJson
  alias Randogeddon.Gateway.ProcessRun
  alias Randogeddon.Gateway.ProcessTemp
  alias Randogeddon.Gateway.ProcessUser
  alias Randogeddon.Gateway.SharedFolder

  # How long pack_sprites.py may take (ms)
  @sprites_time 2 * 60 * 1000

  # The most sheets taken, the largest edge one may have, and the most a sheet's file and the answer are read of
  @max_sheets 8
  @max_sheet_edge 2048
  @max_sheet_bytes 32 * 1024 * 1024
  @max_sprites_answer 8 * 1024 * 1024

  # How many of the script's notes are kept, and how long each; how many of its last lines are kept
  @max_sprite_notes 20
  @max_note 300
  @kept_lines 20

  @typedoc """
  Where and how pack_sprites.py runs: the releases' root, the Python of a release (`python`), Archipelago's user
  (`nil`: the gateway's own), the temporary directories' parent (`nil`: `ProcessTemp`'s) and its time (ms).
  """
  @type config :: %{
          required(:ap_root) => Path.t(),
          optional(:python) => String.t(),
          optional(:user) => ProcessUser.t() | nil,
          optional(:temp_parent) => Path.t() | nil,
          optional(:time) => pos_integer()
        }

  @typedoc "A sheet made: its PNG's bytes and its size in pixels."
  @type sheet :: %{bytes: binary(), width: non_neg_integer(), height: non_neg_integer()}

  @typedoc "An image's place on a sheet."
  @type sprite :: %{
          sheet: non_neg_integer(),
          x: non_neg_integer(),
          y: non_neg_integer(),
          width: pos_integer(),
          height: pos_integer(),
          full_width: pos_integer(),
          full_height: pos_integer()
        }

  @typedoc "The sheets of a pack's item images, each image's place on them by its key, what couldn't be put on them."
  @type sheets :: %{sheets: [sheet()], sprites: %{optional(String.t()) => sprite()}, notes: [String.t()]}

  @typedoc """
  Makes the sheets of a pack's images from its zip (`bake/3` with its config; the tests' stand-ins). `{:error, why}`:
  there are none, the pack is prepared without them then.
  """
  @type baker :: (binary(), [PackItemsReader.sprite_image()] -> {:ok, sheets()} | {:error, String.t()})

  @doc "A baker that makes no sheets: where no Archipelago's Python is given to make them (the pack's notes say so)."
  @spec none(binary(), [PackItemsReader.sprite_image()]) :: {:error, String.t()}
  def none(_zip, _images), do: {:error, "no Archipelago release is given to make them"}

  @doc "The baker of `config`: `bake/3` with it."
  @spec baker(config()) :: baker()
  def baker(config), do: &bake(config, &1, &2)

  @doc "The sheets of `images` from the pack's `zip`, made by pack_sprites.py of the newest release."
  @spec bake(config(), binary(), [PackItemsReader.sprite_image()]) :: {:ok, sheets()} | {:error, String.t()}
  def bake(_config, _zip, []), do: {:ok, %{sheets: [], sprites: %{}, notes: []}}

  def bake(config, zip, images) do
    with {:ok, release} <- newest(config.ap_root),
         {:ok, home} <- Archipelago.home(config.ap_root, release),
         {:ok, work} <- make_temp(config) do
      try do
        run(config, home, work, zip, images)
      after
        ProcessTemp.remove(work)
      end
    end
  end

  defp newest(ap_root) do
    case Archipelago.newest(ap_root) do
      {:ok, release} -> {:ok, release}
      :error -> {:error, "no Archipelago release is installed"}
    end
  end

  defp make_temp(config) do
    options = [user: user(config)] ++ if(parent = config[:temp_parent], do: [parent: parent], else: [])
    ProcessTemp.make("sprites", options)
  end

  defp user(config), do: Map.get_lazy(config, :user, fn -> Application.get_env(:gateway, :process_user) end)

  defp run(config, home, work, zip, images) do
    user = user(config)

    with :ok <- written(SharedFolder.write(work, "pack.zip", zip)),
         _ = user && ProcessUser.readable(user, Path.join(work, "pack.zip")),
         :ok <- written(SharedFolder.write(work, "job.json", job(work, images))),
         _ = user && ProcessUser.readable(user, Path.join(work, "job.json")),
         {:ok, _lines} <- run_script(config, home, work, user) do
      answer(work, images)
    end
  end

  defp written(:ok), do: :ok
  defp written({:error, reason}), do: {:error, "its job can't be written (#{inspect(reason)})"}

  defp job(work, images) do
    JSON.encode!(%{
      "zip" => Path.expand(Path.join(work, "pack.zip")),
      "images" => Enum.map(images, &job_image/1)
    })
  end

  defp job_image(image) do
    box = if image.width > 0 and image.height > 0, do: [image.width, image.height]
    %{"key" => image.key, "member" => image.member, "box" => box}
  end

  defp run_script(config, home, work, user) do
    python = Archipelago.python(home, Map.get(config, :python, "python"))
    command = [python, "pack_sprites.py", Path.expand(Path.join(work, "job.json")), Path.expand(Path.join(work, "out"))]
    time = Map.get(config, :time, @sprites_time)
    options = [start: [user: user, confine: Confine.script(work)], limit: time]

    case ProcessRun.run(command, home, {:queue.new(), 0}, &keep/2, options) do
      {:ok, %{ended: :stopped}} -> {:error, "making them took longer than #{div(time, 60_000)} minutes"}
      {:ok, %{status: 0, acc: {lines, _count}}} -> {:ok, lines}
      {:ok, %{acc: {lines, _count}}} -> failed(lines)
      {:error, reason} -> {:error, "pack_sprites.py could not be started (#{inspect(reason)})"}
    end
  end

  defp failed(lines) do
    last = lines |> :queue.to_list() |> Enum.join("\n") |> String.trim() |> String.split("\n") |> Enum.take(-3)
    Logger.info("pack_sprites.py: " <> Enum.map_join(last, " | ", &LogSecrets.one_line/1))
    {:error, "pack_sprites.py failed (#{ConnectionLimits.printable(List.last(last))})"}
  end

  # Only its end is of use (the error): its last lines
  defp keep(line, {lines, count}) when count >= @kept_lines, do: {:queue.in(line, :queue.drop(lines)), count}
  defp keep(line, {lines, count}), do: {:queue.in(line, lines), count + 1}

  # Written by Archipelago's user: only regular files are read, never through a link
  defp answer(work, images) do
    case SharedFolder.read_text(work, "out/sprites.json", @max_sprites_answer) do
      {:ok, text} ->
        sprites_of(text, MapSet.new(images, & &1.key), &sheet_file(work, &1))

      {:error, reason} ->
        {:error, "pack_sprites.py's answer can't be read (#{inspect(reason)})"}
    end
  end

  defp sheet_file(work, n) do
    case SharedFolder.read(work, "out/sheet-#{n}.png", @max_sheet_bytes) do
      {:ok, bytes} -> bytes
      {:error, _reason} -> nil
    end
  end

  @doc """
  pack_sprites.py's answer (`answer`, its `sprites.json`) with its sheets (`sheet` reads sheet `n`'s file, `nil`: it
  can't): parsed leniently, nothing of it trusted. A sheet is taken where its file is a PNG of at most 2048 on each side
  (its size as its header says); a sprite where its key is one of `keys` and it lies on a sheet taken, within it, with
  a size of its own; the sheets are numbered anew without the ones not taken. Its notes, a few and each cut short.
  """
  @spec sprites_of(String.t(), MapSet.t(String.t()), (non_neg_integer() -> binary() | nil)) ::
          {:ok, sheets()} | {:error, String.t()}
  def sprites_of(answer, keys, sheet) do
    case PackJson.parse(answer) do
      {:ok, {:obj, _pairs} = fields} -> {:ok, sheets_of(fields, keys, sheet)}
      _other -> {:error, "pack_sprites.py's answer doesn't parse"}
    end
  end

  defp sheets_of(fields, keys, sheet) do
    listed = fields |> PackJson.get("sheets") |> PackJson.list() |> Enum.take(@max_sheets)
    {sheets, taken} = taken_sheets(length(listed), sheet)

    {sprites, refused} =
      fields
      |> PackJson.get("sprites")
      |> PackJson.pairs()
      |> Enum.uniq_by(&elem(&1, 0))
      |> Enum.filter(fn {key, _value} -> MapSet.member?(keys, key) end)
      |> Enum.reduce({[], 0}, fn {key, value}, {sprites, refused} ->
        case sprite(value, taken, sheets) do
          nil -> {sprites, refused + 1}
          sprite -> {[{key, sprite} | sprites], refused}
        end
      end)

    # Only sheets something lies on (the others' bytes aren't kept)
    used = sprites |> Enum.map(fn {_key, sprite} -> sprite.sheet end) |> Enum.uniq() |> Enum.sort()
    renumbered = used |> Enum.with_index() |> Map.new()

    %{
      sheets: Enum.map(used, &Enum.at(sheets, &1)),
      sprites: Map.new(sprites, fn {key, sprite} -> {key, %{sprite | sheet: renumbered[sprite.sheet]}} end),
      notes: notes(fields, refused)
    }
  end

  # The sheets whose file is a PNG small enough, and each listed sheet's index among those taken
  defp taken_sheets(count, sheet) do
    {sheets, taken} =
      Enum.reduce(0..(count - 1)//1, {[], %{}}, fn n, {sheets, taken} ->
        bytes = sheet.(n)
        info = bytes && ImageHeaders.info(bytes)

        if info != nil and info.type == "image/png" and info.width <= @max_sheet_edge and
             info.height <= @max_sheet_edge do
          {[%{bytes: bytes, width: info.width, height: info.height} | sheets], Map.put(taken, n, length(sheets))}
        else
          {sheets, taken}
        end
      end)

    {Enum.reverse(sheets), taken}
  end

  defp sprite(value, taken, sheets) do
    numbers =
      for name <- ["sheet", "x", "y", "width", "height", "fullWidth", "fullHeight"],
          do: PackJson.int(PackJson.get(value, name))

    with [listed, x, y, width, height, full_width, full_height] when is_integer(listed) <- numbers,
         index when is_integer(index) <- taken[listed],
         on = Enum.at(sheets, index),
         true <- fits?(numbers, on) do
      %{sheet: index, x: x, y: y, width: width, height: height, full_width: full_width, full_height: full_height}
    else
      _ -> nil
    end
  end

  defp fits?([_listed, x, y, width, height, full_width, full_height], on) do
    Enum.all?([x, y, width, height, full_width, full_height], &is_integer/1) and x >= 0 and y >= 0 and width >= 1 and
      height >= 1 and x + width <= on.width and y + height <= on.height and full_width >= 1 and full_height >= 1
  end

  defp notes(fields, refused) do
    notes =
      for note <- fields |> PackJson.get("notes") |> PackJson.list(),
          is_binary(note),
          do: ConnectionLimits.without_controls(String.slice(note, 0, @max_note), " ")

    more =
      if length(notes) > @max_sprite_notes,
        do: ["… and #{length(notes) - @max_sprite_notes} more of the image sheets' notes"],
        else: []

    left_out = if refused > 0, do: ["#{refused} images' places on the sheets don't hold together: left out"], else: []
    Enum.take(notes, @max_sprite_notes) ++ more ++ left_out
  end
end
