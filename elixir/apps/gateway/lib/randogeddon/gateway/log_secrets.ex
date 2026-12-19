defmodule Randogeddon.Gateway.LogSecrets do
  @moduledoc """
  What of a game server's log and console is the gateway's alone (GameServer.kt's `withoutPasswords`, `setsPassword`,
  `setsItemCheat`, `oneLine`): MultiServer logs a refused `Connect` whole, with the slot's password in it, answers
  `/option password …` with the new one, lists both passwords for `/options` and names the room password as it
  starts. The log is read in the panel by the session's managers, who don't get the players' slot passwords otherwise,
  nor the room password (the gateway's and the tracker's alone).
  """

  # Inline, not in module attributes: a compiled regex can't be kept in one on OTP 28
  defp password_field, do: ~r/(['"]password['"]\s*:\s*)(['"])(.*?)\2/u
  # A password's value that a cut line (Processes.max_log_line/0) left without its closing quote: up to the line's end
  defp password_open, do: ~r/(['"]password['"]\s*:\s*)(['"])(?:(?!\2).)*$/us
  defp password_option, do: ~r/((?:Set option|\/option|Option)\s+(?:server_)?password(?:\s+(?:to|is set to))?\s+).+/u
  # MultiServer's "Hosting game at <address> (Password: …)" as it starts
  defp password_hosting, do: ~r/(\(Password: )[^)]*/u
  # What Java's Character.isISOControl calls a control character
  defp controls, do: ~r/[\x{0}-\x{1F}\x{7F}-\x{9F}]/u

  @doc "`line` of the game server's log without passwords (see the module's doc)."
  @spec without_passwords(String.t()) :: String.t()
  def without_passwords(line) do
    line
    |> then(&Regex.replace(password_field(), &1, "\\1\\2***\\2"))
    |> then(&Regex.replace(password_open(), &1, "\\1\\2***"))
    |> then(&Regex.replace(password_hosting(), &1, "\\1***"))
    |> then(&Regex.replace(password_option(), &1, "\\1***"))
  end

  @doc """
  Whether console `line` would set MultiServer's room password or its server password (`/option password …`): both
  are the gateway's alone (the room password keeps every client but the gateway's out; without a server password
  `!admin` stays off). Split as MultiServer's console splits it, like a shell: quotes and backslashes don't hide it.
  """
  @spec sets_password?(String.t()) :: boolean()
  def sets_password?(line), do: option_of(line) in ["password", "server_password"]

  @doc """
  Whether console `line` would turn Archipelago's item cheat (`!getitem`) on again (`/option item_cheat …`): it is off
  on every game server (`--disable_item_cheat`); the panel's cheats are the ones there are.
  """
  @spec sets_item_cheat?(String.t()) :: boolean()
  def sets_item_cheat?(line), do: option_of(line) == "item_cheat"

  # The option `/option <name> …` sets, split as MultiServer's console splits it; nil: no /option line
  defp option_of(line) do
    words =
      line
      |> String.trim()
      |> String.split(~r/\s+/u)
      |> Enum.map(&String.replace(&1, ["\"", "'", "\\"], ""))

    case words do
      [first, second | _] -> if String.downcase(first) == "/option", do: second
      _ -> nil
    end
  end

  @doc "`line` as one console line: MultiServer's console takes every line break (`\\r` too) as the end of a command."
  @spec one_line(String.t()) :: String.t()
  def one_line(line), do: Regex.replace(controls(), line, " ")
end
