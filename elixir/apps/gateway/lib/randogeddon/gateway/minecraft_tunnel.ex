defmodule Randogeddon.Gateway.MinecraftTunnel do
  @moduledoc """
  Randogeddon Bridge's tunnel to a Minecraft Dig slot's server (MinecraftTunnel.kt): a WebSocket on the players' port
  (`…/minecraft/<slot>`, after the session's path if it has one) whose binary messages carry a Minecraft client's
  bytes. Only the slot's tunnel key (`Randogeddon.Core.TunnelKeys`, made from its password, in the
  `X-Randogeddon-Tunnel-Key` header) lets it in, while the slot is hosted directly and not locked (`admit/2`); it
  starts no game server (the Minecraft server's own connection does).

  Only its first packets are read here (`Randogeddon.Gateway.MinecraftTunnel.Connection`): the server list's look is
  answered while the server sleeps or starts (nothing starts for it); a join starts the server and is held, the client
  kept waiting with a login plugin request every `keep_waiting` (10 s), until the server is ready (at most `start_wait`,
  4 min). Then the held packets go on to the server and from there every byte passes both ways: the account check and
  the encryption are the server's.

  The packets as Minecraft 1.19.4 has them before compression: a VarInt length, a VarInt ID, the body. A first packet
  is at most `max_first_packet/0` bytes.

  **Seams**: the relay (`Randogeddon.Gateway.Relay`, its option `minecraft_tunnel`) hands each tunnel's request to a
  function; `admit/2` is that function with its options: `minecraft` (the `Randogeddon.Gateway.Minecraft`),
  `base_domain`, and `session` (the switch's: a session's ID to `t:session/0`, its slot passwords, locked slots and
  directly hosted slots, each a function; `nil`: no such session running). The timings for the tests.
  """

  import Bitwise

  require Logger

  alias Randogeddon.Core.TunnelKeys
  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.Minecraft
  alias Randogeddon.Gateway.Relay

  @protocol_1_19_4 762
  @max_first_packet 4096
  @tunnel_key_header "x-randogeddon-tunnel-key"
  @try_again_later 1013
  @violated_policy 1008

  @timings %{
    # How long a join waits for its server, and how often the client hears something meanwhile
    start_wait: 240_000,
    keep_waiting: 10_000,
    # How often a waiting join looks whether its server runs
    look_every: 1_000,
    # How long the server list's look waits for its ping after the answer
    status_wait: 5_000
  }

  defmodule Packet do
    @moduledoc "One Minecraft packet as it came: its bytes (with its length), its ID, its body."
    @enforce_keys [:raw, :id, :body]
    defstruct [:raw, :id, :body]
    @type t :: %__MODULE__{raw: binary(), id: integer(), body: binary()}
  end

  @typedoc "A tunnel's request as the relay hands it on: the host, the session's path, the slot, the key, the client."
  @type request :: %{
          host: String.t() | nil,
          path: [String.t()],
          slot: String.t(),
          key: String.t() | nil,
          address: String.t()
        }

  @typedoc "A running session as the tunnel needs it (the switch's)."
  @type session :: %{
          id: String.t(),
          passwords: (-> %{optional(String.t()) => String.t()}),
          locked: (-> Enumerable.t()),
          direct: (-> Enumerable.t())
        }

  @typedoc "`admit/2`'s options."
  @type options :: %{
          required(:minecraft) => GenServer.server(),
          required(:session) => (String.t() -> session() | nil),
          optional(:base_domain) => String.t(),
          optional(:timings) => map()
        }

  @typedoc "What a tunnel that is let in starts with (`Randogeddon.Gateway.MinecraftTunnel.Connection`)."
  @type tunnel :: %{minecraft: GenServer.server(), id: String.t(), slot: String.t(), timings: map()}

  @doc "The header with the slot's tunnel key that Randogeddon Bridge's tunnel sends (lowercase, as Plug has it)."
  @spec tunnel_key_header() :: String.t()
  def tunnel_key_header, do: @tunnel_key_header

  @doc "The most a first packet may be (a handshake or a login start is a few dozen bytes)."
  @spec max_first_packet() :: pos_integer()
  def max_first_packet, do: @max_first_packet

  @doc "The timings (ms): `start_wait`, `keep_waiting`, `look_every`, `status_wait`."
  @spec timings() :: map()
  def timings, do: @timings

  @doc """
  A tunnel's path, `…/minecraft/<slot>` (after the session's path, if it has one; empty parts left out): the path
  before it and the slot; `nil`: not a tunnel's.
  """
  @spec minecraft_path([String.t()]) :: {[String.t()], String.t()} | nil
  def minecraft_path(path) do
    case path |> Enum.reject(&(&1 == "")) |> Enum.reverse() do
      [slot, "minecraft" | before] -> {Enum.reverse(before), slot}
      _other -> nil
    end
  end

  @doc """
  Whether `given` is the slot `slot`'s tunnel key (made from its password, compared in constant time), the slot is
  hosted directly (`direct`) and it isn't locked.
  """
  @spec tunnel_allowed?(
          String.t() | nil,
          String.t(),
          (-> %{optional(String.t()) => String.t()}),
          (-> Enumerable.t()),
          (-> Enumerable.t())
        ) :: boolean()
  def tunnel_allowed?(given, slot, passwords, locked, direct) do
    with {:ok, password} <- Map.fetch(passwords.(), slot),
         true <- is_binary(given),
         true <- Plug.Crypto.secure_compare(given, TunnelKeys.minecraft_tunnel_key(password, slot)) do
      Enum.member?(direct.(), slot) and not Enum.member?(locked.(), slot)
    else
      _other -> false
    end
  end

  @doc """
  Whether a tunnel's `request` is let in (Application.kt's part for it): `{:ok, tunnel}`, or the close code and reason
  it gets (1013 "No Minecraft server here": no such session running, or no Minecraft hosted; 1008: a wrong key, a
  locked slot, one not hosted here).
  """
  @spec admit(request(), options()) :: {:ok, tunnel()} | {:refused, non_neg_integer(), String.t()}
  def admit(request, options) do
    id = Relay.session_id_of(request.host, request.path, Map.get(options, :base_domain, ""))
    session = if id, do: options.session.(id)

    cond do
      session == nil or not Minecraft.enabled?(options.minecraft) ->
        {:refused, @try_again_later, "No Minecraft server here"}

      not tunnel_allowed?(request.key, request.slot, session.passwords, session.locked, session.direct) ->
        slot = ConnectionLimits.printable(request.slot)
        Logger.info("Refused a Minecraft tunnel from #{request.address} to #{session.id}'s #{slot}")
        {:refused, @violated_policy, "Wrong key, a locked slot, or not hosted here"}

      true ->
        timings = Map.merge(@timings, Map.get(options, :timings, %{}))
        {:ok, %{minecraft: options.minecraft, id: session.id, slot: request.slot, timings: timings}}
    end
  end

  @doc "`value` as a VarInt (a negative one as its 32 bits unsigned: 5 bytes)."
  @spec write_var_int(integer()) :: binary()
  def write_var_int(value), do: var_int_bytes(band(value, 0xFFFF_FFFF), [])

  defp var_int_bytes(value, acc) when value < 0x80, do: IO.iodata_to_binary(Enum.reverse([value | acc]))
  defp var_int_bytes(value, acc), do: var_int_bytes(bsr(value, 7), [bor(band(value, 0x7F), 0x80) | acc])

  @doc """
  The VarInt at the start of `bytes`: `{:ok, value, length}` (the value as a signed 32-bit number), `:more` where it
  goes on past them, `{:error, why}` where it is longer than 5 bytes.
  """
  @spec take_var_int(binary()) :: {:ok, integer(), 1..5} | :more | {:error, String.t()}
  def take_var_int(bytes), do: var_int(bytes, 0, 0)

  defp var_int(_bytes, 5, _value), do: {:error, "a VarInt longer than 5 bytes"}
  defp var_int(<<>>, _at, _value), do: :more

  defp var_int(<<more::1, bits::7, rest::binary>>, at, value) do
    value = bor(value, bsl(bits, 7 * at))
    if more == 0, do: {:ok, signed_32(value), at + 1}, else: var_int(rest, at + 1, value)
  end

  defp signed_32(value) do
    <<signed::signed-32>> = <<value::32>>
    signed
  end

  @doc "A VarInt at `from` in `bytes`: its value and its length; `ArgumentError` past their end or over 5 bytes."
  @spec read_var_int(binary(), non_neg_integer()) :: {integer(), 1..5}
  def read_var_int(bytes, from) do
    if from > byte_size(bytes), do: raise(ArgumentError, "a VarInt past the packet's end")

    case take_var_int(binary_part(bytes, from, byte_size(bytes) - from)) do
      {:ok, value, length} -> {value, length}
      :more -> raise ArgumentError, "a VarInt past the packet's end"
      {:error, why} -> raise ArgumentError, why
    end
  end

  @doc """
  The next packet of the bytes `buffer` read from a tunnel's messages: `{:ok, packet, rest}` (what was read beyond
  it), `:more` while it isn't whole, `{:error, why}` for one that isn't 1 to `max_first_packet/0` bytes long or whose
  ID is cut off.
  """
  @spec take_packet(binary()) :: {:ok, Packet.t(), binary()} | :more | {:error, String.t()}
  def take_packet(buffer) do
    case take_var_int(buffer) do
      {:ok, length, size} when length in 1..@max_first_packet -> whole_packet(buffer, length, size)
      {:ok, length, _size} -> {:error, "a packet of #{length} bytes"}
      other -> other
    end
  end

  defp whole_packet(buffer, length, size) when byte_size(buffer) < size + length, do: :more

  defp whole_packet(buffer, length, size) do
    body = binary_part(buffer, size, length)
    rest = binary_part(buffer, size + length, byte_size(buffer) - size - length)
    {id, id_length} = read_var_int(body, 0)
    raw = write_var_int(length) <> body
    {:ok, %Packet{raw: raw, id: id, body: binary_part(body, id_length, length - id_length)}, rest}
  rescue
    error in ArgumentError -> {:error, Exception.message(error)}
  end

  @doc "A packet of `id` with `body`, as it goes over the wire (no compression)."
  @spec packet(integer(), binary()) :: binary()
  def packet(id, body) do
    inner = write_var_int(id) <> body
    write_var_int(byte_size(inner)) <> inner
  end

  @doc "A Minecraft string: its UTF-8 length as a VarInt, its bytes."
  @spec mc_string(String.t()) :: binary()
  def mc_string(text), do: write_var_int(byte_size(text)) <> text

  @doc """
  The handshake's next state: 1 the server list's look, 2 a join; `nil`: not a handshake. `ArgumentError` for a
  handshake that leads out of itself.
  """
  @spec next_state(Packet.t()) :: integer() | nil
  def next_state(%Packet{id: 0, body: body}) do
    {_protocol, at} = read_var_int(body, 0)
    {address_length, length_bytes} = read_var_int(body, at)
    # The packet is at most @max_first_packet long: a length past it leads out of the handshake
    if address_length not in 0..@max_first_packet,
      do: raise(ArgumentError, "an address of #{address_length} bytes")

    {state, _length} = read_var_int(body, at + length_bytes + address_length + 2)
    state
  end

  def next_state(%Packet{}), do: nil

  @doc "The server list's answer while the server doesn't run: its state as the description."
  @spec status_response(String.t()) :: binary()
  def status_response(text) do
    status = %{
      "version" => %{"name" => "1.19.4", "protocol" => @protocol_1_19_4},
      "players" => %{"max" => 20, "online" => 0},
      "description" => %{"text" => text}
    }

    packet(0x00, mc_string(JSON.encode!(status)))
  end

  @doc "A login's end with `text` shown to the player (before the server took over)."
  @spec login_disconnect(String.t()) :: binary()
  def login_disconnect(text), do: packet(0x00, mc_string(JSON.encode!(%{"text" => text})))

  @doc "A login plugin request on a channel nobody knows: the client answers \"not understood\", and keeps waiting."
  @spec keep_waiting(integer()) :: binary()
  def keep_waiting(message_id), do: packet(0x04, write_var_int(message_id) <> mc_string("randogeddon:starting"))
end
