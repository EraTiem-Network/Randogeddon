defmodule Randogeddon.Gateway.ConnectCheck do
  @moduledoc """
  What happens to a frame a game client sent (ConnectCheck.kt): every frame is parsed completely
  (`Randogeddon.Gateway.ProtocolJson`), never searched for "Connect": MultiServer's parser also decodes escapes like
  `\\u0043onnect`, so a text search could be got around.

  The verdicts (`t:verdict/0`):

    * `:forward` - passes on to MultiServer unchanged
    * `{:only, text}` - before the client's `Connect`: only these packets go on (the allowed ones of the frame as a new
      frame; `nil`: none, the frame is dropped). MultiServer ignores the others from a client that isn't in a slot
    * `{:join, slot}` - a frame with a `Connect` that passed its checks: passes on, the room's password in place of the
      slot's (`with_room_password/2`), and the client is in `slot` from here
    * `{:refuse, slot, why}` - a `Connect` that doesn't pass: answered by the gateway (`answer/1`), MultiServer never
      sees it
    * `{:close, reason}` - not the Archipelago protocol (no JSON array of packets, or too many before a `Connect`): the
      connection is closed
  """

  alias Randogeddon.Gateway.ProtocolJson

  # What Archipelago clients show for a wrong room password; the same field carries the slot's password to the gateway
  @refusal ~s([{"cmd":"ConnectionRefused","errors":["InvalidPassword"]}])
  # A name that is no slot a client connects as: what MultiServer answers a typo with
  @refusal_unknown ~s([{"cmd":"ConnectionRefused","errors":["InvalidSlot"]}])
  # A slot still locked (its key isn't found yet): clients show the error as it is
  @refusal_locked ~s([{"cmd":"ConnectionRefused","errors":["SlotLocked"]}])

  # The commands MultiServer serves a client that isn't in a slot (`process_client_cmd`: everything else only
  # `elif client.auth`)
  @before_connect ["Connect", "GetDataPackage"]

  defmodule Before do
    @moduledoc """
    What a connection may still send before its `Connect` passed (ConnectCheck.kt's `BeforeConnect`): `packets_left`
    in all, over every frame (a real client asks for the data package once, in one packet, then connects), and the
    `frames` it sent so far (counted by the relay, whether the gateway answered them or MultiServer).
    """

    defstruct packets_left: 32, frames: 0

    @type t :: %__MODULE__{packets_left: integer(), frames: non_neg_integer()}

    @doc "`packets` may still come."
    @spec new(non_neg_integer()) :: t()
    def new(packets), do: %__MODULE__{packets_left: packets}
  end

  @typedoc "Why a `Connect` is refused."
  @type why :: :password | :locked | :unknown

  @type verdict ::
          :forward
          | {:only, String.t() | nil}
          | {:join, String.t()}
          | {:refuse, String.t() | nil, why()}
          | {:close, String.t()}

  @typedoc "The slot passwords of the current seed (slot name => password), asked only for a frame with a `Connect`."
  @type passwords :: (-> %{optional(String.t()) => String.t()})

  @typedoc "The slots still locked; `:all`: they couldn't be known, every slot counts as locked (fail closed)."
  @type locked :: (-> MapSet.t(String.t()) | :all)

  @doc "What Archipelago clients show for a wrong room password (the slot's password here)."
  @spec refusal() :: String.t()
  def refusal, do: @refusal

  @doc "What MultiServer answers a name that is no slot with."
  @spec refusal_unknown() :: String.t()
  def refusal_unknown, do: @refusal_unknown

  @doc "A slot still locked."
  @spec refusal_locked() :: String.t()
  def refusal_locked, do: @refusal_locked

  @doc "What the client is told for a refused `Connect`."
  @spec answer(why()) :: String.t()
  def answer(:password), do: @refusal
  def answer(:locked), do: @refusal_locked
  def answer(:unknown), do: @refusal_unknown

  @doc "What the log says of a refused `Connect`."
  @spec logged(why()) :: String.t()
  def logged(:password), do: "wrong password"
  def logged(:locked), do: "still locked"
  def logged(:unknown), do: "no such slot"

  @doc """
  Checks one text frame of a client (ConnectCheck.kt's `checkClientFrame`), with what the client may still send
  (`before`; `nil` once its `Connect` passed) given back as it is after this frame.

  Each `Connect` packet must carry the password of its `name` in `passwords` (asked for only when the frame has a
  `Connect`). A name without a password is refused here with InvalidSlot (a typo, as MultiServer would answer it):
  MultiServer knows more names than the slots, an item link's group among them, and takes a client in under those
  without any password. While no passwords are known at all (no seed yet, database unreachable), every `Connect` is
  refused. A slot still `locked` is refused even with its password, until its key is found. One `Connect` of a frame
  that doesn't pass refuses the frame.

  Every packet must be an object with a `cmd`: MultiServer logs one without whole and ends the connection, so it never
  gets there. Until the client's `Connect` passed (`before` given), the `cmd` must be a string, the packets count
  against `Before`'s `packets_left`, and of a frame without a `Connect` only what MultiServer serves a client outside a
  slot goes on (`{:only, _}`).
  """
  @spec check(String.t(), passwords(), locked(), Before.t() | nil) :: {verdict(), Before.t() | nil}
  def check(text, passwords, locked \\ fn -> MapSet.new() end, before \\ nil) do
    with {:ok, packets} <- packets(text),
         {:ok, before} <- count(packets, before) do
      {verdict(packets, passwords, locked, before), before}
    else
      {:close, reason} -> {{:close, reason}, before}
      {:close, reason, counted} -> {{:close, reason}, counted}
    end
  end

  defp packets(text) do
    case ProtocolJson.decode(text) do
      {:ok, packets} when is_list(packets) ->
        if Enum.all?(packets, &(ProtocolJson.get(&1, "cmd") != :missing)),
          do: {:ok, packets},
          else: {:close, "a packet without a cmd"}

      _ ->
        {:close, "not a JSON array of packets"}
    end
  end

  defp count(_packets, nil), do: {:ok, nil}

  defp count(packets, %Before{} = before) do
    left = before.packets_left - length(packets)

    cond do
      Enum.any?(packets, &(ProtocolJson.string(&1, "cmd") == nil)) ->
        {:close, "a packet without a cmd", before}

      left < 0 ->
        {:close, "more packets than a client sends before its Connect", %{before | packets_left: left}}

      true ->
        {:ok, %{before | packets_left: left}}
    end
  end

  defp verdict(packets, passwords, locked, before) do
    connects = Enum.filter(packets, &(ProtocolJson.string(&1, "cmd") == "Connect"))

    case connects(connects, passwords, locked, nil) do
      {:refuse, _slot, _why} = refused -> refused
      nil -> others(packets, before)
      slot -> {:join, slot}
    end
  end

  # The slot of the last Connect, each one checked; the first that doesn't pass refuses the frame
  defp connects([], _passwords, _locked, joins), do: joins

  defp connects([packet | rest], passwords, locked, _joins) do
    case connect(packet, passwords, locked) do
      {:ok, slot} -> connects(rest, passwords, locked, slot)
      refused -> refused
    end
  end

  defp connect(packet, passwords, locked) do
    slot = ProtocolJson.string(packet, "name")
    known = passwords.()

    cond do
      map_size(known) == 0 -> {:refuse, slot, :password}
      slot == nil -> {:refuse, nil, :unknown}
      not Map.has_key?(known, slot) -> {:refuse, slot, :unknown}
      true -> password(packet, slot, Map.fetch!(known, slot), locked)
    end
  end

  defp password(packet, slot, expected, locked) do
    given = ProtocolJson.string(packet, "password")

    cond do
      given == nil or not Plug.Crypto.secure_compare(given, expected) -> {:refuse, slot, :password}
      locked?(locked.(), slot) -> {:refuse, slot, :locked}
      true -> {:ok, slot}
    end
  end

  defp locked?(:all, _slot), do: true
  defp locked?(locked, slot), do: MapSet.member?(locked, slot)

  defp others(_packets, nil), do: :forward

  defp others(packets, _before) do
    allowed = Enum.filter(packets, &(ProtocolJson.string(&1, "cmd") in @before_connect))

    cond do
      length(allowed) == length(packets) -> :forward
      allowed == [] -> {:only, nil}
      true -> {:only, ProtocolJson.encode(allowed)}
    end
  end

  @doc """
  `text`, a client's frame whose `Connect`s passed (`{:join, _}`), as MultiServer gets it: each `Connect` with the
  room's password `room` (the gateway's, made at each start of the game server) in place of the slot's, which
  MultiServer never needs (it was checked here). The rest of the frame as it was parsed and checked (of a key given
  twice, the last, as MultiServer reads it).
  """
  @spec with_room_password(String.t(), String.t()) :: String.t()
  def with_room_password(text, room) do
    {:ok, packets} = ProtocolJson.decode(text)

    packets
    |> Enum.map(fn packet ->
      if ProtocolJson.string(packet, "cmd") == "Connect", do: ProtocolJson.put(packet, "password", room), else: packet
    end)
    |> ProtocolJson.encode()
  end

  @doc """
  A text frame of MultiServer for a client, its `RoomInfo` saying that a password is needed: every slot has one,
  checked here (MultiServer's own room password is the gateway's, and says so too, but a kept `RoomInfo` of before
  didn't). Some clients send theirs only when the room asks for it and would be refused otherwise. Anything else
  passes as it is.
  """
  @spec asking_for_password(String.t()) :: String.t()
  def asking_for_password(text) do
    case room_info_asking(text) do
      {:changed, asking} -> asking
      :unchanged -> text
    end
  end

  @doc "As `asking_for_password/1`, saying whether the frame held a `RoomInfo` (the relay changes only the first)."
  @spec room_info_asking(String.t()) :: {:changed, String.t()} | :unchanged
  def room_info_asking(text) do
    with true <- String.contains?(text, "RoomInfo"),
         {:ok, packets} when is_list(packets) <- ProtocolJson.decode(text),
         true <- Enum.any?(packets, &room_info?/1) do
      {:changed, packets |> Enum.map(&asking/1) |> ProtocolJson.encode()}
    else
      _ -> :unchanged
    end
  end

  defp room_info?(packet), do: ProtocolJson.string(packet, "cmd") == "RoomInfo"

  defp asking(packet) do
    if room_info?(packet), do: ProtocolJson.put(packet, "password", true), else: packet
  end
end
