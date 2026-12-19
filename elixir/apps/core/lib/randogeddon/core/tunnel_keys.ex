defmodule Randogeddon.Core.TunnelKeys do
  @moduledoc """
  The key that lets Randogeddon Bridge's tunnel reach a directly hosted Minecraft Dig slot's server (TunnelKeys.kt):
  made from the slot's password, so the tracker gives it to the session's players and the gateway checks it without
  anything stored, and nobody gets the password from it.
  """

  @doc "HMAC-SHA256 under the password (UTF-8) of `randogeddon-minecraft-tunnel\\n<slot>`, in lowercase hex."
  @spec minecraft_tunnel_key(String.t(), String.t()) :: String.t()
  def minecraft_tunnel_key(password, slot) do
    mac = :crypto.mac(:hmac, :sha256, password, "randogeddon-minecraft-tunnel\n" <> slot)
    Base.encode16(mac, case: :lower)
  end
end
