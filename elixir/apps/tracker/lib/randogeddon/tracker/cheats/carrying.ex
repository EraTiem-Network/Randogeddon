defmodule Randogeddon.Tracker.Cheats.Carrying do
  @moduledoc """
  A cheat carried out and recorded (Cheats.kt's `carryOut` and `recordPicks`), each step in its order: a location
  cheat's checks are kept with the session's events before the command goes (their sends come after them among the
  events, and don't make their worlds online); the command goes to the game server's console; only once that took it
  come the line in the tracker's log, the entry in the session's cheat log and the line in its live feed. A refused
  cheat has none of those (its checks, never sent, are harmless and go at the game server's next start).
  """

  require Logger

  alias Randogeddon.Core.Stores.CheatLog
  alias Randogeddon.Core.Stores.CheatLog.CheatEntry
  alias Randogeddon.Tracker.Cheats.Commands
  alias Randogeddon.Tracker.Cheats.Picks
  alias Randogeddon.Tracker.Cheats.PicksSent
  alias Randogeddon.Tracker.Cheats.Source
  alias Randogeddon.Tracker.Cheats.Texts
  alias Randogeddon.Tracker.Live.TrackerService
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.State.Lines.CheatLine
  alias Randogeddon.Tracker.State.Lines.CheckedLocation
  alias Randogeddon.Tracker.State.Lines.SlotHint
  alias Randogeddon.Tracker.State.Views.FeedEvent

  # This many commands of a cheat for several are named in the tracker's log, more only counted
  @named_commands 10

  @typedoc "Who runs a cheat, and in which part: `administrator`, `manager` or `support`."
  @type by :: %{name: String.t(), role: String.t()}

  @typedoc """
  A cheat to carry out: its console `command`, how it is recorded (`action` on `slot` with `shown`, by `by`), the slot
  the tracker's log says it is for (`about`), the copy an item hint of only the slot named (`slot_hint`, whose
  location none of the records has) and the locations it checks (`checks`).
  """
  @type cheat :: %{
          required(:command) => String.t(),
          required(:action) => FeedEvent.cheat_action(),
          required(:slot) => String.t(),
          required(:shown) => String.t() | nil,
          required(:by) => by(),
          optional(:about) => String.t() | nil,
          optional(:slot_hint) => SlotHint.t() | nil,
          optional(:checks) => [CheckedLocation.t()]
        }

  @doc "Runs a cheat's command on the session's console and records it; 409, `SERVER_NOT_RUNNING`, when none runs."
  @spec carry_out(Source.t(), LiveSession.t(), cheat()) :: :ok
  def carry_out(source, live, %{action: action, slot: slot, shown: shown, by: by} = cheat) do
    :ok = keep_checks(source, live, action, Map.get(cheat, :checks, []))

    if not GameServerClient.command(source.client, live.id, cheat.command),
      do: SessionProblemError.raise!(409, :server_not_running)

    Logger.info("#{by.name} cheated in #{live.id}#{about(cheat[:about])}: #{cheat.command}")
    :ok = CheatLog.add(live.record.seed_name, entry(by, action, slot, shown))

    show(source, live, %CheatLine{
      message: Texts.cheat(by.name, action, slot, shown, by.role),
      action: action,
      by: by.name,
      role: by.role,
      slot: slot,
      value: shown,
      slot_hint: cheat[:slot_hint]
    })
  end

  defp about(nil), do: ""
  defp about(slot), do: " for #{Commands.console_text(slot)}"

  defp entry(by, action, slot, value) do
    %CheatEntry{
      at: DateTime.utc_now(),
      admin: by.name,
      action: Picks.name(action),
      slot_name: slot,
      value: value,
      by_role: by.role
    }
  end

  @doc "Keeps the locations a cheat is about to check, before its commands go (`TrackerService.cheat_checks/3`)."
  @spec keep_checks(Source.t(), LiveSession.t(), FeedEvent.cheat_action(), [CheckedLocation.t()]) :: :ok
  def keep_checks(_source, _live, _action, []), do: :ok

  def keep_checks(source, live, action, checks) do
    case tracker(source, live) do
      nil -> :ok
      tracker -> TrackerService.cheat_checks(tracker, action, checks)
    end
  end

  defp show(source, live, line) do
    case tracker(source, live) do
      nil -> :ok
      tracker -> TrackerService.cheat(tracker, line)
    end
  end

  defp tracker(source, live), do: LiveSessions.settings(source.sessions).trackers.whereis(live.id)

  @doc """
  Records what a cheat for several carried out once: a line in the tracker's log (the commands, or their count where
  there are many), one entry in the session's cheat log and one line in its live feed. Nothing for nothing done.
  """
  @spec record_picks(Source.t(), LiveSession.t(), FeedEvent.cheat_action(), PicksSent.t(), by()) :: :ok
  def record_picks(_source, _live, _action, %PicksSent{done: []}, _by), do: :ok

  def record_picks(source, live, action, %PicksSent{} = sent, by) do
    record = Texts.record(sent.done)
    slot = Commands.console_text(record.slot)
    Logger.info("#{by.name} cheated in #{live.id} for #{slot}, #{record.count} at once: #{commands(sent.commands)}")

    entry = %{entry(by, action, record.slot, record.value) | count: record.count, values: record.values}
    :ok = CheatLog.add(live.record.seed_name, entry)

    show(source, live, %CheatLine{
      message: Texts.picks(by.name, action, record, by.role),
      action: action,
      by: by.name,
      role: by.role,
      slot: record.slot,
      value: record.value,
      count: if(record.values != [], do: record.count)
    })
  end

  defp commands(commands) do
    if Enum.count_until(commands, @named_commands + 1) <= @named_commands,
      do: Enum.join(commands, " | "),
      else: "#{length(commands)} commands"
  end
end
