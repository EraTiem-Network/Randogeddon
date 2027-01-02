defmodule Randogeddon.Tracker.State.Feed do
  @moduledoc """
  What the feed hears: the game server's messages (items sent, hints, goals, releases, joins and leaves, chat, the
  countdown), the links between games, the cheats of the admin panel and the key locations handed out. Each is a line of
  the feed and changes the slots it concerns.
  """

  alias Randogeddon.Tracker.State.IdSet
  alias Randogeddon.Tracker.State.KeyNames
  alias Randogeddon.Tracker.State.Lines.CheatLine
  alias Randogeddon.Tracker.State.Lines.SlotHint
  alias Randogeddon.Tracker.State.Model
  alias Randogeddon.Tracker.State.Names
  alias Randogeddon.Tracker.State.Player
  alias Randogeddon.Tracker.State.PlayerText
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.State.Views.FeedEvent

  # Tags of clients that don't play: trackers (including this one), text clients and hint games
  @non_game_tags ["Tracker", "TextOnly", "HintGame"]

  # The links between games the feed shows: the tracker listens for their `Bounced` packets by these tags
  @link_tags ["DeathLink", "TrapLink"]

  # A release this soon after the slot's goal names the goal: up to a thousand collected items lie between their lines
  @after_goal_ms 60_000

  @doc "The links between games the feed shows (`Bounced` packets with these tags)."
  @spec link_tags() :: [String.t()]
  def link_tags, do: @link_tags

  @doc "The tags of clients that don't play."
  @spec non_game_tags() :: [String.t()]
  def non_game_tags, do: @non_game_tags

  @doc "A `PrintJSON` packet heard at `now` (by default the state's clock)."
  @spec on_print_json(SessionState.t(), Model.packet(), integer() | nil) :: SessionState.t()
  def on_print_json(%SessionState{} = s, packet, now \\ nil) do
    case print(s, Model.string(packet, "type"), packet, now || SessionState.now(s)) do
      :ignored -> s
      changed -> SessionState.touch(changed)
    end
  end

  # A key's handed-out item noted as sent (and as shown, when it goes to the lock slot)
  defp handed_out_seen(s, _location, false, _to_lock), do: s

  defp handed_out_seen(s, location, true, to_lock) do
    s = %{s | handouts_sent: IdSet.put(s.handouts_sent, location)}
    if to_lock, do: %{s | handouts_shown: IdSet.put(s.handouts_shown, location)}, else: s
  end

  defp print(s, type, packet, now) when type in ["ItemSend", "ItemCheat"] do
    item = packet |> Map.get("item") |> Model.network_item!()
    receiver = Model.int!(packet, "receiving")
    send = type == "ItemSend"
    s = if send, do: item_sent(s, item, receiver, now), else: s

    # What the Lockageddon slot sends is a key's handed-out item: its own kind of line, once per location (the
    # tracker's own line may be there already). A key that comes out of a key's location is a key found
    handed_out = send and Names.lock_slot?(s, item.player)
    to_lock = Names.lock_slot?(s, receiver)
    s = handed_out_seen(s, item.location, handed_out, to_lock)

    fields = [
      sender: item.player,
      receiver: receiver,
      item: item.item,
      location: item.location,
      flags: item.flags,
      cheat: type == "ItemCheat"
    ]

    cond do
      to_lock -> add(s, now, :unlock, fields)
      not handed_out -> add(s, now, :item, fields)
      IdSet.member?(s.handouts_shown, item.location) -> s
      true -> %{s | handouts_shown: IdSet.put(s.handouts_shown, item.location)} |> add(now, :handout, fields)
    end
  end

  defp print(s, "Hint", packet, now) do
    item = packet |> Map.get("item") |> Model.network_item!()

    add(s, now, :hint,
      finder: item.player,
      receiver: Model.int(packet, "receiving"),
      item: item.item,
      location: item.location,
      flags: item.flags,
      found: Model.bool(packet, "found") || false
    )
  end

  defp print(s, "Goal", packet, now) do
    slot = Model.int!(packet, "slot")

    s
    |> SessionState.update_player(slot, &at_goal(&1, now))
    |> add(now, :goal, slot: slot)
  end

  defp print(s, "Release", packet, now) do
    slot = Model.int!(packet, "slot")
    after_goal = after_goal?(SessionState.player(s, slot), now)

    s
    |> SessionState.update_player(slot, &%{&1 | released_at: &1.released_at || now})
    |> add(now, :release, slot: slot, after_goal: after_goal || nil)
  end

  defp print(s, "Collect", packet, now), do: add(s, now, :collect, slot: Model.int!(packet, "slot"))

  defp print(s, "Join", packet, now) do
    slot = Model.int!(packet, "slot")
    tags = packet |> Model.array("tags") |> List.wrap() |> Enum.map(&Model.text/1)

    # Trackers and text clients (including us) are noise
    if Enum.any?(tags, &(&1 in @non_game_tags)),
      do: :ignored,
      else: s |> SessionState.update_player(slot, &joined(&1, now)) |> add(now, :join, slot: slot)
  end

  defp print(s, "Part", packet, now) do
    # Part carries no tags, but its text ends with the client's: a tracker or text client leaving (ours too) isn't a
    # game leaving. And only count down what was counted up
    with false <- non_game_left?(packet),
         slot = Model.int!(packet, "slot"),
         %Player{online: online} when online > 0 <- SessionState.player(s, slot) do
      s |> SessionState.update_player(slot, &parted(&1, now)) |> add(now, :part, slot: slot)
    else
      _ignored -> :ignored
    end
  end

  defp print(s, "Chat", packet, now) do
    slot = Model.int(packet, "slot")
    s = if slot, do: SessionState.update_player(s, slot, &seen_playing(&1, now)), else: s
    add(s, now, :chat, slot: slot, message: chat_line(packet))
  end

  defp print(s, "ServerChat", packet, now), do: add(s, now, :chat, slot: 0, message: chat_line(packet))

  defp print(s, "Countdown", packet, now) do
    if Model.int(packet, "countdown") == 0, do: add(s, now, :countdown, message: "GO!"), else: s
  end

  defp print(_s, _type, _packet, _now), do: :ignored

  # An item found at one of the sender's locations: its progress is up to date even before its RoomUpdate
  defp item_sent(s, item, receiver, now) do
    case SessionState.player(s, item.player) do
      nil ->
        s

      _sender ->
        # A location a cheat checked: the cheat's send, neither the player's activity nor a client
        {s, cheated} = cheat_sent(s, item.player, item.location)
        SessionState.update_player(s, item.player, &sender_checked(&1, item, receiver, cheated, now))
    end
  end

  defp sender_checked(sender, item, receiver, cheated, now) do
    sender = %{
      sender
      | last_activity: if(cheated, do: sender.last_activity, else: now),
        last_check_at: now,
        first_check_at: sender.first_check_at || now
    }

    # Only an own item proves the world is being played: collect and release send items for others
    sender = if item.player == receiver and not cheated, do: seen_playing(sender, now), else: sender
    %{sender | checked: IdSet.put(sender.checked, item.location), missing: IdSet.delete(sender.missing, item.location)}
  end

  defp after_goal?(%Player{goal_at: goal}, now) when is_integer(goal), do: (now - goal) in 0..@after_goal_ms
  defp after_goal?(_player, _now), do: false

  defp at_goal(player, now) do
    %{player | status: Model.goal_status(), last_activity: now, goal_at: player.goal_at || now}
  end

  # Seen playing before this Join: that guessed client is this one, the session goes on
  defp joined(player, now) do
    player = if implicit_one?(player), do: %{player | online: 0}, else: player
    player = if player.online == 0, do: Player.go_online(player, now, false), else: player
    %{player | online: player.online + 1, last_activity: now}
  end

  defp implicit_one?(player) do
    match?(%{implicit: true}, Player.open_session(player)) and player.online == 1
  end

  defp parted(player, now) do
    player = %{player | online: player.online - 1}
    if player.online == 0, do: Player.go_offline(player, now), else: player
  end

  # A world shows signs of life although no game client was seen joining (the tracker restarted meanwhile)
  defp seen_playing(%Player{online: 0} = player, now), do: Player.go_online(%{player | online: 1}, now, true)
  defp seen_playing(player, _now), do: player

  # `location` of the world `slot` was a cheat's to check: `true` once, its send has come now
  defp cheat_sent(s, slot, location) do
    due = Map.get(s.cheat_sends, slot, %{})

    if IdSet.member?(due, location) do
      left = IdSet.delete(due, location)
      sends = if left == %{}, do: Map.delete(s.cheat_sends, slot), else: Map.put(s.cheat_sends, slot, left)
      {%{s | cheat_sends: sends}, true}
    else
      {s, false}
    end
  end

  # A `Part` message of a client that doesn't play: MultiServer's text for it ends with the client's tags
  # (`... has stopped tracking the game. Client(0.6.8), ['Tracker'].`). One without a text counts as a game's
  defp non_game_left?(packet) do
    text = packet |> Model.array("data") |> List.wrap() |> Enum.map_join(&part_text/1)

    tags =
      case String.split(text, "Client(") do
        [_only] -> ""
        parts -> List.last(parts)
      end

    Enum.any?(@non_game_tags, &String.contains?(tags, "'#{&1}'"))
  end

  defp part_text(%{} = part), do: Model.string(part, "text") || ""
  defp part_text(_part), do: ""

  # A chat line as its player wrote it, made one line of at most 500 characters
  defp chat_line(packet) do
    case Model.string(packet, "message") do
      nil -> ""
      message -> PlayerText.player_text(message, SessionState.max_chat()) || ""
    end
  end

  @doc """
  A link between games (a `Bounced` packet with one of the link tags): a death or a trap passed on to every game
  linked. Its texts are the sending client's own: cut, one line, without control or direction-changing characters.
  """
  @spec on_bounced(SessionState.t(), Model.packet(), integer() | nil) :: SessionState.t()
  def on_bounced(%SessionState{} = s, packet, now \\ nil) do
    tags = packet |> Model.array("tags") |> List.wrap() |> Enum.filter(&is_binary/1)

    with link when is_binary(link) <- Enum.find(@link_tags, &(&1 in tags)),
         %{} = data <- Map.get(packet, "data") do
      bounced(s, link, data, now || SessionState.now(s))
    else
      _other -> s
    end
  end

  defp bounced(s, link, data, now) do
    death = link == "DeathLink"
    source = link_text(data, "source", 80)
    slot = source && link_slot(s, source)
    detail = if death, do: link_text(data, "cause", 200), else: link_text(data, "trap_name", 80)
    s = if death, do: %{s | deaths: s.deaths + 1}, else: %{s | trap_links: s.trap_links + 1}

    s = if slot, do: SessionState.update_player(s, slot, &linked(&1, death)), else: s
    s |> add(now, :link, slot: slot, message: detail, link: link, link_source: source) |> SessionState.touch()
  end

  defp link_slot(s, source) do
    case Enum.find(SessionState.players(s), fn player -> player.alias == source or player.name == source end) do
      nil -> nil
      player -> player.slot
    end
  end

  defp linked(player, true), do: %{player | deaths: player.deaths + 1}
  defp linked(player, false), do: %{player | trap_links: player.trap_links + 1}

  defp link_text(data, key, max) do
    case Map.get(data, key) do
      text when is_binary(text) -> PlayerText.player_text(text, max)
      _other -> nil
    end
  end

  @doc """
  An admin cheated from the admin panel: a feed line saying who and what. An item hint of only the slot also names
  the copy it hinted (`slot_hint`): a row of the hints from then on, without its location. The locations a location
  cheat checks (`checks`) are the cheat's sends: an own item sent from one of them doesn't make its world online. With
  an empty message there is no line of the cheat: a player's own hint has only its hint's.
  """
  @spec on_cheat(SessionState.t(), CheatLine.t(), integer() | nil) :: SessionState.t()
  def on_cheat(%SessionState{} = s, %CheatLine{} = line, now \\ nil) do
    now = now || SessionState.now(s)
    s = Enum.reduce(line.checks || [], s, &cheat_check/2)
    s = if line.message == "", do: s, else: cheat_line(s, line, now)
    s |> cheat_hint(line.slot_hint, now) |> SessionState.touch()
  end

  defp cheat_check(check, s) do
    due = s.cheat_sends |> Map.get(check.slot, %{}) |> IdSet.put(check.location)
    %{s | cheat_sends: Map.put(s.cheat_sends, check.slot, due)}
  end

  defp cheat_line(s, line, now) do
    s =
      add(s, now, :cheat,
        message: line.message,
        cheat: true,
        cheat_action: line.action,
        cheat_by: line.by,
        cheat_role: line.role,
        cheat_slot: line.slot,
        cheat_value: line.value,
        cheat_count: line.count
      )

    if line.slot && line.action in [:unlock, :key_location],
      do: %{s | unlocked_by_server: IdSet.put(s.unlocked_by_server, line.slot)},
      else: s
  end

  # Its hint line, as Archipelago's hints have one: without a location (no ID, no name)
  defp cheat_hint(s, nil, _now), do: s

  defp cheat_hint(s, hint, now) do
    s
    |> add(now, :hint, finder: hint.finder, receiver: hint.receiver, item: hint.item, flags: slot_hint_flags(s, hint))
    |> on_slot_hint(hint)
  end

  @doc "Progression or not, as scouting says (the item is named anyway); a hint of only the slot has no other flags."
  @spec slot_hint_flags(SessionState.t(), SlotHint.t()) :: integer()
  def slot_hint_flags(%SessionState{} = s, %SlotHint{} = hint) do
    placed = s.progression_placements |> Map.get(hint.finder, %{}) |> Map.get(hint.location)
    if placed == hint.receiver, do: 1, else: 0
  end

  @doc "`hint`'s copy is hinted by its slot alone (once: its cheat's event read back later changes nothing)."
  @spec on_slot_hint(SessionState.t(), SlotHint.t()) :: SessionState.t()
  def on_slot_hint(%SessionState{} = s, %SlotHint{} = hint) do
    key = {hint.finder, hint.location}

    if Map.has_key?(s.slot_hints, key) do
      SessionState.touch(s)
    else
      {hints, order} = SessionState.keep(s.slot_hints, key, hint, s.order)
      SessionState.touch(%{s | slot_hints: hints, order: order})
    end
  end

  @doc """
  The server message of `hint` for every client's chat (`slot_hint_line/3`): the names as the chat has them (the
  worlds' aliases, the item in its receiver's game); a key's names every world it opens.
  """
  @spec chat_line_of(SessionState.t(), SlotHint.t()) :: String.t()
  def chat_line_of(%SessionState{} = s, %SlotHint{} = hint) do
    worlds =
      if Names.lock_slot?(s, hint.receiver),
        do: Names.locked_slots(s, Names.item_name(s, hint.item, hint.receiver)),
        else: []

    finder = Names.player_name(s, hint.finder)

    if worlds == [] do
      receiver = Names.player_name(s, hint.receiver)
      slot_hint_line(receiver, Names.item_name(s, hint.item, hint.receiver), finder)
    else
      key_hint_line(Enum.map(worlds, &Names.player_name(s, &1)), finder)
    end
  end

  @doc """
  The server message of an item hint of only the slot, for every client's chat: it starts with fixed text, so it is
  never a command whatever the names are, and is one line (without control characters).
  """
  @spec slot_hint_line(String.t(), String.t(), String.t()) :: String.t()
  def slot_hint_line(receiver, item, finder) do
    "Hint: #{PlayerText.without_controls(receiver)}'s #{PlayerText.without_controls(item)} is somewhere in " <>
      "#{PlayerText.without_controls(finder)}'s world."
  end

  @doc "The server message of a key hint of only the slot: every world the key opens, the world that holds it."
  @spec key_hint_line([String.t()], String.t()) :: String.t()
  def key_hint_line(worlds, finder) do
    "Hint: the key to #{worlds |> Enum.map(&PlayerText.without_controls/1) |> KeyNames.list()} is somewhere in " <>
      "#{PlayerText.without_controls(finder)}'s world."
  end

  @doc "The game server was told to check `location`: not again, also after a restart."
  @spec mark_handout_sent(SessionState.t(), integer()) :: SessionState.t()
  def mark_handout_sent(%SessionState{} = s, location), do: %{s | handouts_sent: IdSet.put(s.handouts_sent, location)}

  @doc """
  The game server was told to check `location` at `now` (replayed from the events after a restart): the feed gets the
  line of what it hands out, from the scouting, unless the packet made it already.
  """
  @spec on_handout(SessionState.t(), integer(), integer() | nil) :: SessionState.t()
  def on_handout(%SessionState{} = s, location, now \\ nil) do
    now = now || SessionState.now(s)
    s = mark_handout_sent(s, location)
    slot = s |> Names.lock_slots() |> List.first()
    item = Map.get(s.lock_scouted, location)

    s
    |> handed_out(slot, item, location, now)
    |> SessionState.touch()
  end

  defp handed_out(s, nil, _item, _location, _now), do: s
  defp handed_out(s, _slot, nil, _location, _now), do: s

  defp handed_out(s, slot, item, location, now) do
    cond do
      # A key that comes out of a key's location is a key found (the unlock line), not a handed-out item
      Names.lock_slot?(s, item.player) ->
        %{s | handouts_shown: IdSet.put(s.handouts_shown, location)}

      IdSet.member?(s.handouts_shown, location) ->
        s

      true ->
        %{s | handouts_shown: IdSet.put(s.handouts_shown, location)}
        |> add(now, :handout,
          sender: slot,
          receiver: item.player,
          item: item.item,
          location: location,
          flags: item.flags
        )
    end
  end

  @doc "A new line at the end of the feed (its next ID), which has its last 500 in memory."
  @spec add(SessionState.t(), integer(), FeedEvent.type(), keyword()) :: SessionState.t()
  def add(%SessionState{} = s, ts, type, fields \\ []) do
    id = s.event_seq + 1
    event = struct!(%FeedEvent{id: id, ts: ts, type: type}, fields)
    unkept = s.unkept && [event | s.unkept]
    %{s | event_seq: id, events: Enum.take([event | s.events], SessionState.max_events()), unkept: unkept}
  end
end
