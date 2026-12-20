defmodule Randogeddon.Gateway.RoomJson do
  @moduledoc """
  A session's room.json (written before each start), parsed again only when it changed: its modification time or its
  size (SlotPasswordCache.kt's `RoomJson`). It names the seed (not its file name: what the tracker and the database
  know it by), the slot the gateway's listener connects as, and the slots. Its session's directory is Archipelago's
  user's to write too: only a regular file is read, never a link's target (`Randogeddon.Gateway.SharedFolder`).

  A value, not a process: each look gives the room.json back with what it parsed, for the next look (the owner, e.g.
  `Randogeddon.Gateway.SlotPasswordCache`, keeps it).
  """

  alias Randogeddon.Gateway.SeedFiles
  alias Randogeddon.Gateway.SharedFolder

  defmodule Slot do
    @moduledoc "A slot of a room.json: its number, name and game (`type` 1: a player's; groups have other types)."

    @enforce_keys [:slot, :name, :game]
    defstruct [:slot, :name, :game, type: 1]

    @type t :: %__MODULE__{slot: integer(), name: String.t(), game: String.t(), type: integer()}
  end

  defmodule Parsed do
    @moduledoc false
    defstruct [:key, :seed_name, :first_slot, slots: []]

    @type t :: %__MODULE__{
            key: {integer(), non_neg_integer()},
            seed_name: String.t() | nil,
            first_slot: String.t() | nil,
            slots: [Randogeddon.Gateway.RoomJson.Slot.t()]
          }
  end

  @enforce_keys [:path]
  defstruct [:path, :parsed]

  @type t :: %__MODULE__{path: Path.t(), parsed: Parsed.t() | nil}

  @doc "The room.json at `path`, not read yet."
  @spec new(Path.t()) :: t()
  def new(path), do: %__MODULE__{path: Path.expand(path)}

  @doc "The seed's name; `nil`: no room.json (or none in it)."
  @spec seed_name(t()) :: {String.t() | nil, t()}
  def seed_name(room), do: look(room, & &1.seed_name)

  @doc "The first player's slot: the gateway's listener connects as it."
  @spec first_slot(t()) :: {String.t() | nil, t()}
  def first_slot(room), do: look(room, & &1.first_slot)

  @doc "The player's slot of number `number` (type 1); `nil`: none such, or no room.json."
  @spec slot(t(), integer()) :: {Slot.t() | nil, t()}
  def slot(room, number) do
    look(room, fn parsed -> Enum.find(parsed.slots, &(&1.slot == number and &1.type == 1)) end)
  end

  defp look(room, what) do
    case read(room) do
      {nil, room} -> {nil, room}
      {parsed, room} -> {what.(parsed), room}
    end
  end

  defp read(%__MODULE__{path: path, parsed: parsed} = room) do
    {dir, name} = {Path.dirname(path), Path.basename(path)}

    case SharedFolder.file(dir, name) do
      nil ->
        {nil, room}

      %{mtime: mtime, size: size} ->
        key = {mtime, size}

        if parsed != nil and parsed.key == key do
          {parsed, room}
        else
          parsed = parse(key, SharedFolder.read_text(dir, name, SeedFiles.max_answer_file()))
          {parsed, %{room | parsed: parsed}}
        end
    end
  end

  defp parse(key, {:ok, text}) do
    case JSON.decode(text) do
      {:ok, %{} = json} ->
        %Parsed{key: key, seed_name: content(json["seed_name"]), first_slot: first_slot_of(json), slots: slots_of(json)}

      _ ->
        %Parsed{key: key}
    end
  end

  defp parse(key, {:error, _reason}), do: %Parsed{key: key}

  @doc "The slots of a room.json's content (one without a number, a name or a game left out)."
  @spec slots_of(map()) :: [Slot.t()]
  def slots_of(%{"slots" => slots}) when is_list(slots), do: Enum.flat_map(slots, &slot_of/1)
  def slots_of(_json), do: []

  defp slot_of(%{} = entry) do
    with slot when is_integer(slot) <- int(entry["slot"]),
         name when is_binary(name) <- content(entry["name"]),
         game when is_binary(game) <- content(entry["game"]) do
      [%Slot{slot: slot, name: name, game: game, type: int(entry["type"]) || 1}]
    else
      _ -> []
    end
  end

  defp slot_of(_entry), do: []

  @doc "The first player's slot (type 1, the lowest number) of a room.json's content; `nil`: none."
  @spec first_slot_of(map()) :: String.t() | nil
  def first_slot_of(%{"slots" => slots}) when is_list(slots) do
    # As Kotlin, which reads every entry as an object: one that isn't makes it none
    if Enum.all?(slots, &is_map/1) do
      slots
      |> Enum.filter(&(content(&1["type"]) == "1"))
      |> Enum.min_by(&(int(&1["slot"]) || 2_147_483_647), &<=/2, fn -> nil end)
      |> case do
        nil -> nil
        slot -> content(slot["name"])
      end
    end
  end

  def first_slot_of(_json), do: nil

  # A primitive's text, as kotlinx's `content`: a number as its text
  defp content(value) when is_binary(value), do: value
  defp content(value) when is_integer(value), do: Integer.to_string(value)
  defp content(value) when is_float(value), do: Float.to_string(value)
  defp content(value) when is_boolean(value), do: Atom.to_string(value)
  defp content(_value), do: nil

  defp int(value) do
    case content(value) do
      nil -> nil
      text -> Randogeddon.Core.Parsing.int_or_nil(text)
    end
  end
end
