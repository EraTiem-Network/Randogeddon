defmodule Randogeddon.Tracker.State.History do
  @moduledoc """
  The feed's lines from before those a state has in memory, made again from the session's events: they are replayed onto
  a state of the same slots and names whose own history is empty (`blank/1`, `replay/2`); `older/2` gives the lines
  before the known state's first, numbered down from it. For a session whose lines weren't kept from its start.
  """

  alias Randogeddon.Tracker.State.Player
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.State.Views.FeedEvent

  @kept SessionState.max_events()

  @doc "`s` before its first event: its slots (nobody online), names and hints."
  @spec blank(SessionState.t()) :: SessionState.t()
  def blank(%SessionState{} = s) do
    players = Map.new(s.players, fn {slot, p} -> {slot, %{Player.new(slot, p.name, p.game) | alias: p.alias}} end)

    %{
      s
      | players: players,
        events: [],
        unkept: [],
        event_seq: 0,
        server_cursor: 0,
        saved: nil,
        handouts_sent: %{},
        handouts_shown: %{},
        cheat_sends: %{}
    }
  end

  @doc "`s` with `events` (`SessionEvents`' rows, in their order) heard."
  @spec replay(SessionState.t(), [%{id: integer(), at_ms: integer(), kind: String.t(), packet: String.t()}]) ::
          SessionState.t()
  def replay(%SessionState{} = s, events),
    do: Enum.reduce(events, s, &SessionState.on_server_event(&2, &1.id, &1.at_ms, &1.kind, &1.packet))

  @doc "Of the lines the `replayed` state heard, those before the first `known` has in memory: oldest first."
  @spec older(SessionState.t(), SessionState.t()) :: [FeedEvent.t()]
  def older(%SessionState{} = known, %SessionState{} = replayed) do
    case SessionState.events(known) do
      [] -> replayed.unkept |> Enum.reverse() |> numbered(known.event_seq + 1)
      # Fewer than it keeps: it has them all
      events when length(events) < @kept -> []
      [first | _rest] -> replayed.unkept |> before(first) |> Enum.reverse() |> numbered(first.id)
    end
  end

  # Those heard before `first`, newest first; by their time where it isn't among them
  defp before(lines, first) do
    case Enum.drop_while(lines, &(%{&1 | id: first.id} != first)) do
      [_first | older] -> older
      [] -> Enum.filter(lines, &(&1.ts < first.ts))
    end
  end

  defp numbered(lines, next) do
    from = next - length(lines)
    lines |> Enum.with_index(from) |> Enum.map(fn {line, id} -> %{line | id: id} end)
  end
end
