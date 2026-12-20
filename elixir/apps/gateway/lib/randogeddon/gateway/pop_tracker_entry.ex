defmodule Randogeddon.Gateway.PopTrackerEntry do
  @moduledoc """
  The gateway's PopTrackers reach their slot's game server only through here, never by themselves (PopTrackerEntry.kt):
  PopTracker would take the slot's password on its command line (`--ap-password`), which every process in the
  container can read, and a pack's Lua could act on the game through its connection (send checks, say things, hint).
  So each PopTracker connects to the gateway, on 127.0.0.1 alone, with its run's key in the path
  (`ws://127.0.0.1:<port>/poptracker/<key>`: made for that run, one connection, forgotten when the run ends,
  `Randogeddon.Gateway.PopTrackers`), and the gateway connects on to the game server as a tracker of the run's slot: it
  puts the room's password into the `Connect` itself and passes on only what a tracker asks for (`tracker_frame/3`).
  Nothing of it counts as a player: the game server sleeps as if it weren't there.

  A Bandit of its own (`bandit_options/3`, on 127.0.0.1) with `Randogeddon.Gateway.PopTrackerEntry.Endpoint` as its
  plug: a WebSocket request on `/poptracker/<key>` becomes a `Randogeddon.Gateway.PopTrackerEntry.Connection` (one
  process per PopTracker, which also owns its connection to MultiServer); one from another host than this one is
  closed (1008, "Not here"), anything else is a 404.

  **Seams**: the options `trackers` (the gateway's `Randogeddon.Gateway.PopTrackers`) and `game_server` (a session's
  ID to where its game server listens while it runs, and the room password it lets clients in with,
  `t:address/0`; `nil`: it doesn't run; never started or woken for this), both required; the gateway's sessions (a
  later step) give the latter. `grace` (ms, `gone_grace_millis/0`) and `ping_interval` (ms, 30 000) for the tests.

  **Pings.** The entry pings PopTracker every `ping_interval` (as the gateway's WebSockets do), and gives it
  `answer_millis/0` more to answer (the WebSocket's read timeout, Bandit's: any frame of PopTracker's counts, its pong
  among them): PopTracker reads its socket only between its frames, and one frame of a pack's Lua can take long, most
  of all right after it connected. Whether a run is alive and of use is judged by its reports, not by the ping.
  """

  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.PopTrackerEntry.Endpoint
  alias Randogeddon.Gateway.PopTrackers
  alias Randogeddon.Gateway.ProtocolJson

  # The packets a tracker sends that pass on as they are: the data package, the items again, the data storage read
  @passed ["GetDataPackage", "Sync", "Get", "SetNotify"]
  # Of the tags PopTracker gives, the one kept besides the tracker's (its name: MultiServer's log says who it is)
  @own_tag "PopTracker"
  @tracker_tags ["Tracker", "NoText"]
  @answer_millis 120_000
  @gone_grace_millis 3_000
  @ping_interval 30_000

  @typedoc "Where a session's game server listens while it runs, and the room password it lets clients in with."
  @type address :: %{url: String.t(), room_password: String.t() | nil}

  @type option ::
          {:trackers, GenServer.server()}
          | {:game_server, (String.t() -> address() | nil)}
          | {:grace, non_neg_integer()}
          | {:ping_interval, pos_integer()}

  @typedoc "The options as the endpoint holds them."
  @type options :: %{
          trackers: GenServer.server(),
          game_server: (String.t() -> address() | nil),
          grace: non_neg_integer(),
          ping_interval: pos_integer()
        }

  @doc """
  How long PopTracker may take to answer the entry's ping (ms): with 15 s a busy one was cut off ("Ping timeout") and
  started again and again.
  """
  @spec answer_millis() :: pos_integer()
  def answer_millis, do: @answer_millis

  @doc """
  How long after the game server's side of a PopTracker's connection ended the entry looks whether that game server
  still runs (ms): when it ends, sleeps or crashed, its connections end a moment before the gateway sees it (and ends
  its PopTrackers); that is no failure of the pack.
  """
  @spec gone_grace_millis() :: pos_integer()
  def gone_grace_millis, do: @gone_grace_millis

  @doc "`opts` checked and with their defaults."
  @spec options([option()]) :: options()
  def options(opts) do
    %{
      trackers: Keyword.fetch!(opts, :trackers),
      game_server: Keyword.fetch!(opts, :game_server),
      grace: Keyword.get(opts, :grace, @gone_grace_millis),
      ping_interval: Keyword.get(opts, :ping_interval, @ping_interval)
    }
  end

  @doc """
  The entry's Bandit on 127.0.0.1, `port` (the config's `POPTRACKER_PORT`; 0: any free one, `port/1` says which) with
  the entry's `opts`, plus `bandit`'s own options: for `{Bandit, PopTrackerEntry.bandit_options(...)}` in a supervisor.
  """
  @spec bandit_options(non_neg_integer(), [option()], keyword()) :: keyword()
  def bandit_options(port, opts, bandit \\ []) do
    [
      plug: {Endpoint, opts},
      port: port,
      ip: {127, 0, 0, 1},
      startup_log: false,
      websocket_options: [
        max_frame_size: ConnectionLimits.client_frame_limit(),
        max_fragmented_message_size: ConnectionLimits.client_frame_limit(),
        validate_text_frames: true,
        compress: false
      ]
    ]
    |> Keyword.merge(bandit)
  end

  @doc "The WebSocket's options at each upgrade: its read timeout the ping's interval and `answer_millis/0`."
  @spec upgrade_options(options()) :: keyword()
  def upgrade_options(%{ping_interval: ping_interval}) do
    [
      compress: false,
      timeout: ping_interval + @answer_millis,
      max_frame_size: ConnectionLimits.client_frame_limit(),
      max_fragmented_message_size: ConnectionLimits.client_frame_limit()
    ]
  end

  @doc "The port the entry's Bandit (`pid`) listens on."
  @spec port(pid()) :: :inet.port_number()
  def port(pid) do
    {:ok, {_ip, port}} = ThousandIsland.listener_info(pid)
    port
  end

  @doc "The entry's address for the run whose key `secret` is (`PopTrackers`' `entry_url`)."
  @spec url(:inet.port_number(), String.t()) :: String.t()
  def url(port, secret), do: "ws://127.0.0.1:#{port}/#{PopTrackers.path()}/#{secret}"

  @doc """
  Whether a connection's peer `address` (its IP as text) is this host's own (127.0.0.0/8, ::1, and 127.0.0.0/8 mapped
  into IPv6): an address literal only, nothing is looked up.
  """
  @spec loopback?(String.t()) :: boolean()
  def loopback?(address) when is_binary(address) do
    literal? =
      Regex.match?(~r/\A[0-9]{1,3}(\.[0-9]{1,3}){3}\z/, address) or
        Regex.match?(~r/\A[0-9A-Fa-f:.]*:[0-9A-Fa-f:.]*(%[0-9A-Za-z]+)?\z/, address)

    literal? and loopback_address?(address |> String.split("%") |> hd() |> String.to_charlist())
  end

  defp loopback_address?(address) do
    case :inet.parse_strict_address(address) do
      {:ok, {127, _b, _c, _d}} -> true
      {:ok, {0, 0, 0, 0, 0, 0, 0, 1}} -> true
      {:ok, {0, 0, 0, 0, 0, 0xFFFF, high, _low}} -> div(high, 256) == 127
      _other -> false
    end
  end

  @doc """
  What of a frame of PopTracker (`text`) goes on to the game server, and the kinds of packets dropped, in their order:
  of its packets `Connect` (made a tracker's of `slot` with the room's password `room`), `ConnectUpdate` (its
  `items_handling`, and a tracker's tags whatever it asked), `GetDataPackage`, `Sync`, `Get`, `SetNotify`, and
  `LocationScouts` that make no hint (`create_as_hint` 0); `nil`: none of them. Each other packet is dropped
  (`LocationChecks`, `Say`, `Set`, `Bounce`, `StatusUpdate`, ...): a pack's Lua can't act on the game through it.
  """
  @spec tracker_frame(String.t(), String.t(), String.t()) :: {String.t() | nil, [String.t()]}
  def tracker_frame(text, slot, room) do
    case ProtocolJson.decode(text) do
      {:ok, packets} when is_list(packets) ->
        {kept, dropped} = Enum.reduce(packets, {[], []}, &sort_packet(&1, &2, slot, room))
        text = if kept == [], do: nil, else: ProtocolJson.encode(Enum.reverse(kept))
        {text, Enum.reverse(dropped)}

      _other ->
        {nil, ["a frame that isn't a JSON array of packets"]}
    end
  end

  defp sort_packet(packet, {kept, dropped}, slot, room) do
    case tracker_packet(packet, slot, room) do
      {:keep, packet} -> {[packet | kept], dropped}
      {:drop, kind} -> {kept, [kind | dropped]}
    end
  end

  defp tracker_packet({:object, _pairs} = packet, slot, room) do
    case ProtocolJson.string(packet, "cmd") do
      "Connect" -> {:keep, connect_as_tracker(packet, slot, room)}
      "ConnectUpdate" -> {:keep, connect_update(packet)}
      cmd when cmd in @passed -> {:keep, packet}
      "LocationScouts" -> scouts(packet)
      nil -> {:drop, "a packet without a cmd"}
      cmd -> {:drop, cmd}
    end
  end

  defp tracker_packet(_value, _slot, _room), do: {:drop, "a packet that isn't an object"}

  # As the run's slot, with the room's password, no game (a tracker's), the tags of a tracker; its own `uuid`,
  # `version`, `items_handling` and `slot_data` kept where they are of their kind. Nothing else of it passes
  defp connect_as_tracker(packet, slot, room) do
    version =
      case ProtocolJson.get(packet, "version") do
        {:object, _pairs} = version -> [{"version", version}]
        _other -> []
      end

    slot_data =
      case ProtocolJson.get(packet, "slot_data") do
        given when is_boolean(given) -> given
        _other -> true
      end

    pairs =
      [
        {"cmd", "Connect"},
        {"password", room},
        {"name", slot},
        {"game", ""},
        {"uuid", ProtocolJson.string(packet, "uuid") || "randogeddon-poptracker"}
      ] ++
        version ++
        [
          {"items_handling", int_of(ProtocolJson.get(packet, "items_handling")) || 7},
          {"tags", tracker_tags(ProtocolJson.get(packet, "tags"))},
          {"slot_data", slot_data}
        ]

    {:object, pairs}
  end

  defp connect_update(packet) do
    handling =
      case int_of(ProtocolJson.get(packet, "items_handling")) do
        nil -> []
        handling -> [{"items_handling", handling}]
      end

    {:object, [{"cmd", "ConnectUpdate"} | handling] ++ [{"tags", tracker_tags(ProtocolJson.get(packet, "tags"))}]}
  end

  defp scouts(packet) do
    case ProtocolJson.get(packet, "create_as_hint") do
      :missing -> {:keep, packet}
      hint when is_binary(hint) -> {:drop, "LocationScouts making hints"}
      hint -> if int_of(hint) == 0, do: {:keep, packet}, else: {:drop, "LocationScouts making hints"}
    end
  end

  # The tags a tracker's `Connect` or `ConnectUpdate` goes on with: a tracker's, and PopTracker's own name if it gave it
  defp tracker_tags(given) do
    own = is_list(given) and @own_tag in given
    if own, do: [@own_tag | @tracker_tags], else: @tracker_tags
  end

  # kotlinx's `intOrNull` of a primitive: its text as a whole number of Int's range
  defp int_of(value) do
    with text when is_binary(text) <- ProtocolJson.content(value),
         {number, ""} when number in -2_147_483_648..2_147_483_647 <- Integer.parse(text) do
      number
    else
      _other -> nil
    end
  end

  @doc """
  A frame of the game server for PopTracker (`text`): its `RoomInfo` saying that no password is asked (the gateway
  gives the room's: PopTracker, which has none, would ask for one), anything else as it is.
  """
  @spec for_pop_tracker(String.t()) :: String.t()
  def for_pop_tracker(text) do
    with true <- String.contains?(text, "RoomInfo"),
         {:ok, packets} when is_list(packets) <- ProtocolJson.decode(text),
         true <- Enum.any?(packets, &room_info?/1) do
      packets
      |> Enum.map(&without_password/1)
      |> ProtocolJson.encode()
    else
      _other -> text
    end
  end

  # A RoomInfo packet as PopTracker gets it: no password asked (the entry gives the slot's); other packets unchanged
  defp without_password(packet) do
    if room_info?(packet), do: ProtocolJson.put(packet, "password", false), else: packet
  end

  defp room_info?({:object, _pairs} = packet), do: ProtocolJson.string(packet, "cmd") == "RoomInfo"
  defp room_info?(_value), do: false

  @doc """
  What the game server answered a `Connect` with, in its frame `text`: `:connected`, `{:refused, why}` (its errors,
  joined), `nil` neither.
  """
  @spec connect_answer(String.t()) :: :connected | {:refused, String.t()} | nil
  def connect_answer(text) do
    with true <- String.contains?(text, "Connected") or String.contains?(text, "ConnectionRefused"),
         {:ok, packets} when is_list(packets) <- ProtocolJson.decode(text) do
      Enum.find_value(packets, &answer_of/1)
    else
      _other -> nil
    end
  end

  defp answer_of({:object, _pairs} = packet) do
    case ProtocolJson.string(packet, "cmd") do
      "Connected" -> :connected
      "ConnectionRefused" -> {:refused, errors(ProtocolJson.get(packet, "errors"))}
      _other -> nil
    end
  end

  defp answer_of(_value), do: nil

  defp errors(list) when is_list(list) do
    list |> Enum.flat_map(&error_text/1) |> Enum.join(", ")
  end

  defp errors(_value), do: ""

  defp error_text(nil), do: ["null"]

  defp error_text(value) do
    case ProtocolJson.content(value) do
      nil -> []
      text -> [text]
    end
  end
end
