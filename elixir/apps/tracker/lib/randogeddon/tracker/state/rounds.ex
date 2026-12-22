defmodule Randogeddon.Tracker.State.Rounds do
  @moduledoc """
  The small rules the live sessions (a later step) use around the session's state, here so they are tested with it:
  which slots the pack's own logic is asked about (LiveSessions.kt's `packAsks`), the key locations handed out one
  by one (`handOut`, with Cheats.kt's console words), a logic warning without its reason (LogicReasons.kt), and the
  checks a slot's panel lists (shared's `shownAvailable`, `checksOf`).
  """

  alias Randogeddon.Tracker.State.PlayerText
  alias Randogeddon.Tracker.State.Views.Handout
  alias Randogeddon.Tracker.State.Views.PlayerDetail
  alias Randogeddon.Tracker.State.Views.Summary

  @typedoc "Every slot's game and the names of its open checks (`Logic.open_checks/1`)."
  @type open :: %{optional(integer()) => {String.t(), [String.t()]}}

  @doc """
  The slots a session asks the pack's own logic about in the background: none while it is finished, its game server
  is asleep or its tracker isn't connected; else those whose game has a pack in use (`games`) and that have checks
  left.
  """
  @spec pack_asks(boolean(), boolean(), boolean(), open(), [String.t()]) :: open()
  def pack_asks(finished, asleep, connected, open, games) do
    if finished or asleep or not connected or games == [],
      do: %{},
      else: Map.filter(open, fn {_slot, {game, checks}} -> game in games and checks != [] end)
  end

  @doc """
  Has the game server check each of `due` with `command` (`/send_location` by the location's number; `false`: no
  game server runs to take it), and tells `taken` the moment it took one. Stops at the first that wasn't taken.
  """
  @spec hand_out([Handout.t()], (String.t() -> boolean()), (integer() -> term())) :: :ok
  def hand_out(due, command, taken) do
    Enum.reduce_while(due, :ok, fn %Handout{} = item, :ok ->
      if command.(location_command(item.slot_name, Integer.to_string(item.location))) do
        _ = taken.(item.location)
        {:cont, :ok}
      else
        {:halt, :ok}
      end
    end)
  end

  @doc "The console command that checks `location` of `slot` (Cheats.kt's `cheatCommand(LOCATION, ...)`)."
  @spec location_command(String.t(), String.t()) :: String.t()
  def location_command(slot, location), do: "/send_location #{console_word(slot)} #{console_word(location)}"

  @doc "`text` as one word of the console: quoted, without control characters, `\\` and `\"` escaped."
  @spec console_word(String.t()) :: String.t()
  def console_word(text) do
    escaped = text |> PlayerText.without_controls() |> String.replace("\\", "\\\\") |> String.replace("\"", "\\\"")
    "\"" <> escaped <> "\""
  end

  @doc "The summary with every slot's logic warning, without its reason (an empty one is a warning without one)."
  @spec without_logic_reasons(Summary.t()) :: Summary.t()
  def without_logic_reasons(%Summary{players: players} = summary) do
    if Enum.all?(players, &(&1.logic_mismatch in [nil, ""])),
      do: summary,
      else: %{summary | players: Enum.map(players, &%{&1 | logic_mismatch: without_reason(&1.logic_mismatch)})}
  end

  @doc "A slot's details with its logic warning, without its reason."
  @spec without_logic_reason(PlayerDetail.t()) :: PlayerDetail.t()
  def without_logic_reason(%PlayerDetail{logic_mismatch: reason} = detail) when reason in [nil, ""], do: detail
  def without_logic_reason(%PlayerDetail{} = detail), do: %{detail | logic_mismatch: ""}

  defp without_reason(nil), do: nil
  defp without_reason(_reason), do: ""

  @doc "The checks a slot's panel lists as available now: the pack's where its count is the pack's, else ours."
  @spec shown_available(PlayerDetail.t()) :: [String.t()]
  def shown_available(%PlayerDetail{} = detail) do
    if detail.pack_available_locations != nil and detail.available_by != :ours,
      do: detail.pack_available_locations,
      else: detail.available_locations
  end

  @doc "The checks of `list` (`:available`, `:missing`) in `detail` as its panel lists them, those with `q` in them."
  @spec checks_of(PlayerDetail.t(), :available | :missing, String.t()) :: [String.t()]
  def checks_of(%PlayerDetail{} = detail, list, q) do
    available = shown_available(detail)
    listed = if list == :available, do: available, else: Enum.reject(detail.missing, &(&1 in available))
    q = String.downcase(q)
    if q == "", do: listed, else: Enum.filter(listed, &String.contains?(String.downcase(&1), q))
  end
end
