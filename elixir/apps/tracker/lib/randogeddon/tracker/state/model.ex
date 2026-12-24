defmodule Randogeddon.Tracker.State.Model do
  @moduledoc """
  What the session's state is made of (Model.kt): Archipelago's numbers (`NetUtils.ClientStatus`, `SlotType`), the
  lock games, the bounds, a `NetworkItem` and the readers of the protocol's packets (decoded JSON objects) as
  Json.kt's: a missing field or one of another type is `nil`; the `!` readers raise `ArgumentError` for it, as Kotlin's
  `!!` throws (the event is passed over, the connection ends).
  """

  defmodule NetworkItem do
    @moduledoc "One `NetworkItem`: the item, its location, the player it came from (or went to), its flags."

    @enforce_keys [:item, :location, :player]
    defstruct [:item, :location, :player, flags: 0]

    @type t :: %__MODULE__{item: integer(), location: integer(), player: integer(), flags: integer()}
  end

  @type packet :: %{optional(String.t()) => term()}

  @doc "`ClientStatus.CLIENT_GOAL`."
  @spec goal_status() :: 30
  def goal_status, do: 30

  @doc "`ClientStatus.CLIENT_READY`."
  @spec ready_status() :: 10
  def ready_status, do: 10

  @doc "`SlotType.player`."
  @spec player_type() :: 1
  def player_type, do: 1

  @doc "`SlotType.group`."
  @spec group_type() :: 2
  def group_type, do: 2

  @doc "The game of the World Locks apworld; its slot holds the keys of the locked worlds."
  @spec world_locks_game() :: String.t()
  def world_locks_game, do: "World Locks"

  @doc "The game of the Lockageddon apworld; its slot holds the keys of the locked worlds."
  @spec lockageddon_game() :: String.t()
  def lockageddon_game, do: "Lockageddon"

  @doc "The games whose slot holds keys (World Locks before Lockageddon, Lockageddon since)."
  @spec lock_games() :: [String.t()]
  def lock_games, do: ["World Locks", "Lockageddon"]

  @doc "Whether `game` is one whose slot holds keys (`lock_games/0`)."
  @spec lock_game?(String.t() | nil) :: boolean()
  def lock_game?(game), do: game in lock_games()

  @doc "The most connection sessions a slot keeps."
  @spec max_sessions() :: 200
  def max_sessions, do: 200

  @doc "A session cut by a tracker restart goes on if the world is seen again within this time (ms)."
  @spec session_merge_gap_ms() :: 300_000
  def session_merge_gap_ms, do: 300_000

  @doc "The location of an item in the starting inventory, as MultiServer sends it."
  @spec starting_inventory() :: -2
  def starting_inventory, do: -2

  @doc ~s(A `NetworkItem` from `{"item", "location", "player", "flags", "class"}` or a list; raises without one.)
  @spec network_item!(term()) :: NetworkItem.t()
  def network_item!(%{} = raw) do
    %NetworkItem{
      item: int!(raw, "item"),
      location: int!(raw, "location"),
      player: int!(raw, "player"),
      flags: int(raw, "flags") || 0
    }
  end

  def network_item!([item, location, player | rest]) do
    flags = rest |> List.first() |> integer()
    %NetworkItem{item: integer!(item), location: integer!(location), player: integer!(player), flags: flags || 0}
  end

  def network_item!(raw), do: raise(ArgumentError, "not a NetworkItem: #{inspect(raw)}")

  @doc ~s(A `NetworkSlot` as an object (`{"name", "game", "type", ...}`\) or, from older servers, a list.)
  @spec slot_fields!(term()) :: {String.t(), String.t(), integer()}
  def slot_fields!(%{} = info), do: {string!(info, "name"), string!(info, "game"), int!(info, "type")}

  def slot_fields!([name, game, type | _rest]) do
    {text(name) || raise(ArgumentError, "name: missing"), text(game) || raise(ArgumentError, "game: missing"),
     integer!(type)}
  end

  def slot_fields!(info), do: raise(ArgumentError, "not a NetworkSlot: #{inspect(info)}")

  @doc """
  A frame (or a kept packet) of the protocol as JSON, its objects as maps; a `locks` object (the lock slot's data)
  as a list of its `{key, value}` pairs in their order, which a map doesn't keep (the keys' order says which is a
  world's first, second, ... key, as Kotlin's `LinkedHashMap` keeps it).
  """
  @spec decode(String.t()) :: {:ok, term()} | {:error, String.t()}
  def decode(text) when is_binary(text) do
    if String.contains?(text, ~s("locks")), do: decode_ordered(text), else: decode_plain(text)
  end

  defp decode_plain(text) do
    case JSON.decode(text) do
      {:ok, value} -> {:ok, value}
      {:error, _reason} -> {:error, "Not JSON"}
    end
  end

  # Every object as its pairs first, then a map but for `locks`
  defp decode_ordered(text) do
    decoders = [object_finish: fn pairs, old -> {{:pairs, Enum.reverse(pairs)}, old} end]

    case JSON.decode(text, :ok, decoders) do
      {value, :ok, rest} -> if String.trim(rest) == "", do: {:ok, plain(value)}, else: {:error, "Not JSON"}
      _error -> {:error, "Not JSON"}
    end
  rescue
    _error -> {:error, "Not JSON"}
  end

  defp plain({:pairs, pairs}), do: Map.new(pairs, &plain_pair/1)
  defp plain(list) when is_list(list), do: Enum.map(list, &plain/1)
  defp plain(value), do: value

  defp plain_pair({"locks", {:pairs, pairs}}), do: {"locks", Enum.map(pairs, &plain_pair/1)}
  defp plain_pair({key, value}), do: {key, plain(value)}

  @doc "An object's field as an object; `nil`: missing or not one."
  @spec obj(packet(), String.t()) :: packet() | nil
  def obj(packet, key) do
    case Map.get(packet, key) do
      %{} = object -> object
      _other -> nil
    end
  end

  @doc "An object's field as a list; `nil`: missing or not one."
  @spec array(packet(), String.t()) :: list() | nil
  def array(packet, key) do
    case Map.get(packet, key) do
      list when is_list(list) -> list
      _other -> nil
    end
  end

  @doc "An object's field as text (a number or a boolean as its JSON); `nil`: missing, `null` or not a primitive."
  @spec string(packet(), String.t()) :: String.t() | nil
  def string(packet, key), do: packet |> Map.get(key) |> text()

  @doc "`string/2`, raising without it."
  @spec string!(packet(), String.t()) :: String.t()
  def string!(packet, key) do
    case string(packet, key) do
      nil -> missing(key)
      text -> text
    end
  end

  @doc "An object's field as a whole number (or a string of one); `nil`: anything else."
  @spec int(packet(), String.t()) :: integer() | nil
  def int(packet, key), do: packet |> Map.get(key) |> integer()

  @doc "`int/2`, raising without it."
  @spec int!(packet(), String.t()) :: integer()
  def int!(packet, key) do
    case int(packet, key) do
      nil -> missing(key)
      number -> number
    end
  end

  @spec missing(String.t()) :: no_return()
  defp missing(key), do: raise(ArgumentError, "#{key}: missing")

  @doc "An object's field as a boolean; `nil`: anything else."
  @spec bool(packet(), String.t()) :: boolean() | nil
  def bool(packet, key) do
    case Map.get(packet, key) do
      value when is_boolean(value) -> value
      _other -> nil
    end
  end

  @doc "An object's field as a list of whole numbers (none when missing); raises for one that isn't."
  @spec longs(packet(), String.t()) :: [integer()]
  def longs(packet, key), do: packet |> array(key) |> List.wrap() |> Enum.map(&integer!/1)

  @doc "A JSON value as a whole number (or a string of one); `nil`: anything else."
  @spec integer(term()) :: integer() | nil
  def integer(value) when is_integer(value), do: value

  def integer(value) when is_binary(value) do
    case Integer.parse(value) do
      {number, ""} -> number
      _other -> nil
    end
  end

  def integer(_value), do: nil

  defp integer!(value), do: integer(value) || raise(ArgumentError, "not a number: #{inspect(value)}")

  @doc "A JSON primitive's text (Kotlin's `content`); `nil` for `null`, a list or an object."
  @spec text(term()) :: String.t() | nil
  def text(value) when is_binary(value), do: value
  def text(value) when is_integer(value) or is_float(value) or is_boolean(value), do: to_string(value)
  def text(_value), do: nil
end
