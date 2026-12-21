defmodule Randogeddon.Gateway.Launcher do
  @moduledoc """
  A session's game server's start (Archipelago.kt's `Launcher`): `prepare/4` writes its room.json before each start
  (`Randogeddon.Gateway.RoomInfo`), `launch/4` makes the start itself (`Randogeddon.Gateway.GameServer.Launch.serve/4`)
  on the release and with the options the session was made with (`Randogeddon.Core.Stores.SessionSetup.launch_of/1`,
  by the seed's name in room.json): the newest release where the session names none, `SessionOptions`' defaults for
  what isn't set. A release the gateway doesn't have (any more) is why it can't start.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Gateway.Archipelago
  alias Randogeddon.Gateway.GameServer.Launch
  alias Randogeddon.Gateway.RoomInfo
  alias Randogeddon.Gateway.RoomJson

  @typedoc """
  The options: `ap_root` (required), `python` (`python`), `user` (Archipelago's, for room_info.py; `nil`: the gateway's
  own), `launch_of` (a seed's name to its release and options JSON, each `nil` where not set; `nil`: no such session;
  the database's by default).
  """
  @type option ::
          {:ap_root, Path.t()}
          | {:python, String.t()}
          | {:user, Randogeddon.Gateway.ProcessUser.t() | nil}
          | {:launch_of, (String.t() -> {String.t() | nil, String.t() | nil} | nil)}

  # SessionOptions' fields MultiServer is started with: their JSON names, their names here and their kinds
  @options [
    {"pointHints", :point_hints, :boolean},
    {"autoHints", :auto_hints, :boolean},
    {"hintCost", :hint_cost, :integer},
    {"locationCheckPoints", :location_check_points, :integer},
    {"releaseMode", :release_mode, :string},
    {"collectMode", :collect_mode, :string},
    {"remainingMode", :remaining_mode, :string},
    {"countdownMode", :countdown_mode, :string}
  ]

  @doc "room.json at `room_json` for `seed` (room_info.py of the newest release); raises where it can't be written."
  @spec prepare(Path.t(), Path.t(), [option()]) :: :ok
  def prepare(seed, room_json, opts) do
    RoomInfo.prepare(
      Keyword.fetch!(opts, :ap_root),
      Keyword.get(opts, :python, "python"),
      seed,
      room_json,
      Keyword.take(opts, [:user])
    )
  end

  @doc """
  serve.py on `seed` and `port`, on the session's release (named by its seed in `room_json`) and with its options; why
  not where its release isn't the gateway's or its options don't read.
  """
  @spec launch(Path.t(), Path.t(), pos_integer(), [option()]) :: {:ok, Launch.t()} | {:error, String.t()}
  def launch(seed, room_json, port, opts) do
    ap_root = Keyword.fetch!(opts, :ap_root)
    launch_of = Keyword.get(opts, :launch_of, &SessionSetup.launch_of/1)
    {seed_name, _room} = RoomJson.seed_name(RoomJson.new(room_json))
    {version, options} = if seed_name, do: launch_of.(seed_name) || {nil, nil}, else: {nil, nil}

    with {:ok, release} <- release(ap_root, version),
         {:ok, home} <- Archipelago.home(ap_root, release),
         {:ok, options} <- options(options) do
      {:ok, %{Launch.serve(seed, port, home, options) | release: release}}
    end
  end

  defp release(_ap_root, version) when is_binary(version), do: {:ok, version}

  defp release(ap_root, nil) do
    case Archipelago.newest(ap_root) do
      {:ok, newest} -> {:ok, newest}
      :error -> {:error, "No Archipelago release in #{ap_root}"}
    end
  end

  @doc "A session's options (`SessionOptions` JSON; `nil`: none set) as `Launch.serve/4` takes them."
  @spec options(String.t() | nil) :: {:ok, Launch.options()} | {:error, String.t()}
  def options(nil), do: {:ok, %{}}

  def options(json) when is_binary(json) do
    case read_options(json) do
      {:ok, options} -> {:ok, options}
      {:error, why} -> {:error, "The session's options don't read: #{why}"}
    end
  end

  defp read_options(json) do
    with {:ok, object} <- ApiJson.decode_object(json) do
      Enum.reduce_while(@options, {:ok, %{}}, fn option, {:ok, read} -> option(object, option, read) end)
    end
  end

  defp option(object, {json, key, kind}, read) do
    if Map.has_key?(object, json) do
      case value(object, json, kind) do
        {:ok, value} -> {:cont, {:ok, Map.put(read, key, value)}}
        {:error, _why} = error -> {:halt, error}
      end
    else
      {:cont, {:ok, read}}
    end
  end

  defp value(object, json, :boolean), do: ApiJson.boolean(object, json, :required)
  defp value(object, json, :string), do: ApiJson.string(object, json, :required)

  # A number below 0 as 0 (Kotlin passed it on to MultiServer as it was)
  defp value(object, json, :integer) do
    case ApiJson.integer(object, json, :required) do
      {:ok, number} -> {:ok, max(number, 0)}
      error -> error
    end
  end
end
