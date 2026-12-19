defmodule Randogeddon.Core.AddressRange do
  @moduledoc """
  An address, or a range of them in CIDR notation (`10.0.0.0/8`, `fd00::/8`, `203.0.113.7`): whose `X-Forwarded-For`
  is believed (`TRUSTED_PROXIES`). Read as shared's Addresses.kt reads them (shared/src/jvmMain/.../Addresses.kt): only
  literals, nothing is ever looked up.
  """

  import Bitwise

  alias Randogeddon.Core.Parsing

  @enforce_keys [:network, :bits]
  defstruct [:network, :bits]

  @type t :: %__MODULE__{network: binary(), bits: non_neg_integer()}

  @doc """
  The bytes of an address literal (an IPv4 address written as IPv6 is that IPv4 address); `nil` for anything else. As
  Addresses.kt's `addressBytes`: an IPv4 part may have leading zeros (`010` is 10), at most three digits.
  """
  @spec address_bytes(String.t()) :: binary() | nil
  def address_bytes(address) when is_binary(address) do
    host =
      address
      |> String.trim()
      |> String.replace_prefix("[", "")
      |> before("]")
      |> before("%")

    if String.contains?(host, ":"), do: ipv6_bytes(host), else: ipv4_bytes(host)
  end

  @doc "Whether `address` (a literal; anything else isn't in it) is in `range` (AddressRange's `contains`)."
  @spec member?(t(), String.t()) :: boolean()
  def member?(%__MODULE__{network: network, bits: bits}, address) when is_binary(address) do
    case address_bytes(address) do
      given when is_binary(given) and byte_size(given) == byte_size(network) ->
        Enum.all?(0..(bits - 1)//1, fn bit ->
          mask = 0x80 >>> rem(bit, 8)
          band(:binary.at(given, div(bit, 8)), mask) == band(:binary.at(network, div(bit, 8)), mask)
        end)

      _ ->
        false
    end
  end

  @doc "`text` as a range: an address, with `/<bits>` or without (just that address); `nil` if it is neither."
  @spec parse(String.t()) :: t() | nil
  def parse(text) when is_binary(text) do
    [address | rest] = text |> String.trim() |> String.split("/", parts: 2)

    with network when is_binary(network) <- address_bytes(address),
         bits when is_integer(bits) <- bits(rest, network),
         true <- bits in 0..(byte_size(network) * 8) do
      %__MODULE__{network: network, bits: bits}
    else
      _ -> nil
    end
  end

  @doc """
  The comma-separated addresses and ranges of `value` (`TRUSTED_PROXIES`); one that is neither stops the start, since
  it would trust others than meant, or nobody (Addresses.kt's `trustedProxies`).
  """
  @spec trusted_proxies(String.t()) :: {:ok, [t()]} | {:error, String.t()}
  def trusted_proxies(value) when is_binary(value) do
    value
    |> String.split(",")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.reduce_while({:ok, []}, fn item, {:ok, ranges} ->
      case parse(item) do
        nil -> {:halt, {:error, "TRUSTED_PROXIES: #{item} is neither an address nor a CIDR range"}}
        range -> {:cont, {:ok, [range | ranges]}}
      end
    end)
    |> case do
      {:ok, ranges} -> {:ok, Enum.reverse(ranges)}
      error -> error
    end
  end

  defp before(text, separator), do: text |> String.split(separator, parts: 2) |> hd()

  defp bits([], network), do: byte_size(network) * 8
  defp bits([text], _network), do: text |> String.trim() |> Parsing.int_or_nil()

  defp ipv4_bytes(host) do
    parts = String.split(host, ".")
    numbers = Enum.map(parts, &ipv4_part/1)
    if length(parts) == 4 and Enum.all?(numbers, &is_integer/1), do: :binary.list_to_bin(numbers)
  end

  defp ipv4_part(part) do
    case Parsing.int_or_nil(part) do
      value when is_integer(value) and value in 0..255 and byte_size(part) <= 3 -> value
      _ -> nil
    end
  end

  defp ipv6_bytes(host) do
    with true <- host != "" and String.match?(host, ~r/\A[0-9A-Fa-f:.]+\z/),
         {:ok, address} <- :inet.parse_ipv6strict_address(String.to_charlist(host)) do
      case address do
        # Java's InetAddress gives an IPv4-mapped address (::ffff:a.b.c.d) as the IPv4 address itself
        {0, 0, 0, 0, 0, 0xFFFF, high, low} -> <<high::16, low::16>>
        {a, b, c, d, e, f, g, h} -> <<a::16, b::16, c::16, d::16, e::16, f::16, g::16, h::16>>
      end
    else
      _ -> nil
    end
  end
end
