defmodule Randogeddon.Tracker.Cheats.Cheating do
  @moduledoc """
  Cheats from the admin panel: items, checks, release and collect, and free hints if the session allows them. They go to
  the session's server console; every one is logged with its admin's name and shown in the live feed
  (`Randogeddon.Tracker.Cheats.Carrying`). A hint names one place: a location not hinted yet, or one copy of an item
  that is neither checked nor hinted (with its location, or only the world it is in). Items and locations also go
  several at once, logged and shown once.

  A value is matched with its list (`KnownNames`: items, open locations, a world's incoming locations) and goes on as
  the list has it, a space at its end included. A location goes by its ID where the tracker knows it, else by name.
  """

  alias Randogeddon.Tracker.Cheats.Carrying
  alias Randogeddon.Tracker.Cheats.CheatRequest
  alias Randogeddon.Tracker.Cheats.Commands
  alias Randogeddon.Tracker.Cheats.Hints
  alias Randogeddon.Tracker.Cheats.KnownNames
  alias Randogeddon.Tracker.Cheats.LockCheats
  alias Randogeddon.Tracker.Cheats.Offers
  alias Randogeddon.Tracker.Cheats.Picks
  alias Randogeddon.Tracker.Cheats.Source
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Spoiler.Placements.Placement
  alias Randogeddon.Tracker.Spoiler.Playthrough
  alias Randogeddon.Tracker.State.IdSet
  alias Randogeddon.Tracker.State.Lines.CheckedLocation
  alias Randogeddon.Tracker.State.Lines.SlotHint
  alias Randogeddon.Tracker.State.Logic
  alias Randogeddon.Tracker.State.Queries
  alias Randogeddon.Tracker.State.Views.CheatNames

  @hints [:hint, :hint_location]
  @needs_value [:item, :location, :hint, :hint_location]
  @lock_cheats LockCheats.actions()

  @doc """
  Runs the cheat `asked` in session `id` by `by` (their name and part). `free_hints: true`: hints without the
  session's cheat hints (support gives them). A refused one is a `SessionProblemError`.
  """
  @spec run(Source.t(), String.t(), CheatRequest.t(), Carrying.by(), keyword()) :: :ok
  def run(%Source{} = source, id, %CheatRequest{} = asked, by, options \\ []) do
    live = LiveSessions.require!(source.sessions, id)
    # The slot by the name the game server knows, before anything looks at it
    request = Picks.by_slot_number(asked, &slot_name(source, live, &1))
    if LiveSession.finished?(live), do: SessionProblemError.raise!(409, :session_finished)

    cond do
      request.picks != [] ->
        run_picks(source, live, request, by)

      request.action in @hints and not hints?(live, options) ->
        SessionProblemError.raise!(403, :no_cheat_hints)

      request.action in @lock_cheats ->
        LockCheats.run(source, live, request, by)

      true ->
        run_single(source, live, request, by)
    end
  end

  defp slot_name(source, live, number), do: Source.read(source, live, &Logic.slot_name(&1, number))
  defp hints?(live, options), do: Keyword.get(options, :free_hints, false) or Offers.cheat_hints?(live)

  # ------------------------------------------------------------------------------------------------- one at a time

  defp run_single(source, live, %{slot: slot} = request, by) do
    names =
      case Source.read(source, live, &Queries.cheat_names(&1, slot)) do
        nil -> SessionProblemError.raise!(400, :no_slot, slot: slot)
        %CheatNames{} = names -> names
      end

    if slot not in Source.read(source, live, &Queries.cheat_slots/1),
      do: SessionProblemError.raise!(409, :slot_all_checked, slot: slot)

    if request.action == :location and request.from not in [nil, slot],
      do: check_incoming(source, live, request, by),
      else: cheat(source, live, request, value!(request, names), names, by)
  end

  # A location checked to the slot: one of another world's that holds an item for it; logged as that world's check
  defp check_incoming(source, live, %{from: world, slot: slot} = request, by) do
    incoming = for check <- Offers.names(source, live.id, slot).incoming, check.world == world, do: check.location
    location = found!(incoming, request.value, :not_a_location, world)
    {command, checks} = single_location(source, live, world, location)
    cheat = %{command: command, action: :location, slot: world, shown: location, by: by, about: slot, checks: checks}
    Carrying.carry_out(source, live, cheat)
  end

  # The name as its list has it (a space at its end included); none for the cheats without a value
  defp value!(%{action: action}, _names) when action not in @needs_value, do: nil

  defp value!(%{action: action} = request, names) when action in [:item, :hint],
    do: found!(names.items, request.value, :not_an_item, request.slot)

  defp value!(request, names), do: found!(names.locations, request.value, :not_a_location, request.slot)

  defp found!(names, value, problem, slot) do
    case names |> KnownNames.new() |> KnownNames.find(value) do
      nil -> SessionProblemError.raise!(400, problem, value: Picks.shown(value), slot: slot)
      name -> name
    end
  end

  defp cheat(source, live, %{action: :location, slot: slot}, value, _names, by) do
    {command, checks} = single_location(source, live, slot, value)
    cheat = %{command: command, action: :location, slot: slot, shown: value, by: by, checks: checks}
    Carrying.carry_out(source, live, cheat)
  end

  defp cheat(source, live, %{action: :hint, slot: slot} = request, value, names, by) do
    {command, slot_hint} = item_hint(source, live, request, value, names.items)
    cheat = %{command: command, action: :hint, slot: slot, shown: value, by: by, slot_hint: slot_hint}
    Carrying.carry_out(source, live, cheat)
  end

  defp cheat(source, live, %{action: action, slot: slot}, value, _names, by) do
    if action == :hint_location and hinted?(source, live, slot, value),
      do: SessionProblemError.raise!(409, :already_hinted, value: value, slot: slot)

    cheat = %{command: Commands.command(action, slot, value), action: action, slot: slot, shown: value, by: by}
    Carrying.carry_out(source, live, Map.put(cheat, :checks, own_checks(source, live, action, slot)))
  end

  # The slot's own locations a release or a collect checks: their items for itself don't make it online. A collect's
  # only where the spoiler log says what lies there
  defp own_checks(source, live, :release, slot), do: Source.read(source, live, &Queries.open_checks(&1, slot))

  defp own_checks(source, live, :collect, slot) do
    own = for %{finder: ^slot, location: name} <- Source.placed(source, live, slot) || [], do: name
    {open, ids} = Source.read(source, live, &{Queries.open_checks(&1, slot), Queries.location_ids(&1, slot, own)})
    ids = ids |> Map.values() |> IdSet.new()
    Enum.filter(open, &IdSet.member?(ids, &1.location))
  end

  defp own_checks(_source, _live, _action, _slot), do: []

  defp hinted?(source, live, slot, location),
    do: source |> Source.locations(live, :hinted) |> Map.get(slot, %{}) |> IdSet.member?(location)

  # The console command of a single location cheat: by its ID where the tracker knows the location, else by name. With
  # the location it checks where the tracker knows its ID (none else), for its line kept before the command
  defp single_location(source, live, world, name) do
    {number, ids} =
      Source.read(source, live, &{Queries.slot_number(&1, world), Queries.location_ids(&1, world, [name])})

    id = ids[name]
    checks = if number != nil and id != nil, do: [%CheckedLocation{slot: number, location: id}], else: []
    {Commands.one_location(world, name, id), checks}
  end

  # -------------------------------------------------------------------------------------------------- an item's hint

  @doc """
  One copy of `item` for `slot` by chance, as a hint of only its slot, and the server message for every client's chat;
  refused without the spoiler log's placements, or when no copy is left.
  """
  @spec copy_by_slot(Source.t(), LiveSession.t(), String.t(), String.t()) :: {SlotHint.t(), String.t()}
  def copy_by_slot(source, live, slot, item) do
    with %CheatNames{items: items} <- Source.read(source, live, &Queries.cheat_names(&1, slot)),
         placed when placed != nil <- Source.placed(source, live, slot) do
      item = found!(items, item, :not_an_item, slot)
      copy = copy(source, live, %CheatRequest{action: :hint, slot: slot}, item, items, placed)
      {line, hint} = if copy, do: hint_of(source, live, :slot, copy), else: none_left!(item, slot)
      {hint, line}
    else
      nil -> SessionProblemError.raise!(409, :own_hints_unknown, slot: slot)
    end
  end

  # The command of a hint for an item of the slot, with the copy it hints by its slot alone if it does: one copy of it,
  # neither checked nor hinted. With its location: Archipelago's hint of that location, a copy hinted by its slot
  # alone first (the hint names its location now, its row becomes Archipelago's). Only the slot: a copy not hinted by
  # its slot alone either, and a server message for every client's chat; the copy is recorded with the cheat. Without
  # the spoiler log's placements the tracker can't know where a copy is: Archipelago's own `/hint`, which names every
  # copy with its location, whichever is asked for (the page offers neither choice then)
  defp item_hint(source, live, %{slot: slot} = request, item, items) do
    case Source.placed(source, live, slot) do
      nil ->
        {Commands.command(:hint, slot, item), nil}

      placed ->
        # The next copy is the playthrough's: not before the spoiler log has it (the page doesn't offer it until then)
        if request.pick == :next and not LiveSession.playthrough_ready?(live),
          do: SessionProblemError.raise!(409, :playthrough_not_yet)

        case copy(source, live, request, item, items, placed) do
          nil -> none_left!(item, slot)
          copy -> hint_of(source, live, request.detail, copy)
        end
    end
  end

  @spec none_left!(String.t(), String.t()) :: no_return()
  defp none_left!(item, slot), do: SessionProblemError.raise!(409, :no_unhinted_copy, value: item, slot: slot)

  defp copy(source, live, request, item, items, placed) do
    checked = Source.locations(source, live, :checked)
    placed = Hints.hintable(placed, request.slot, items, Hints.both(Source.locations(source, live, :open), checked))
    hinted = Source.locations(source, live, :hinted)
    slot_hinted = Source.locations(source, live, :slot_hinted)
    options = [pick: request.pick, playthrough: steps(source, live, request.pick), chance: source.chance]

    case request.detail do
      :location -> Hints.pick(placed, {request.slot, item}, checked, hinted, [{:first, slot_hinted} | options])
      :slot -> Hints.pick(placed, {request.slot, item}, checked, Hints.both(hinted, slot_hinted), options)
    end
  end

  # The playthrough's steps in order, sphere by sphere (world and location)
  defp steps(_source, _live, :random), do: []

  defp steps(source, live, :next) do
    case Source.part(source, live, :playthrough) do
      %Playthrough{spheres: spheres} ->
        for sphere <- spheres,
            entry <- sphere.entries,
            {location, world} <- List.wrap(Playthrough.step_location(entry)),
            do: {world, location}

      _none ->
        []
    end
  end

  defp hint_of(_source, _live, :location, copy),
    do: {Commands.command(:hint_location, copy.finder, copy.location), nil}

  defp hint_of(source, live, :slot, %Placement{} = copy) do
    case LockCheats.said(source, live, copy) do
      nil -> none_left!(copy.item, copy.receiver)
      {slot_hint, line} -> {line, slot_hint}
    end
  end

  # -------------------------------------------------------------------------------------------------- several at once

  # Every pick looked at first (one that fails refuses all, nothing sent), then the console commands, and recorded once.
  # One pick of one copy goes as the single cheat. Where the game server stops taking them on the way, what was carried
  # out is recorded, then the refusal goes out
  defp run_picks(source, live, request, by) do
    :ok = Picks.check_action!(request.action)
    picks = Picks.by_slot(request, slot_names(source, live, request.picks))
    slots = Source.read(source, live, &Queries.cheat_slots/1)

    case Picks.plan(request.action, picks, slots, known_names(source, live, request.action, picks)) do
      [%{count: 1} = pick] -> run_pick(source, live, request.action, pick, by)
      planned -> send_picks(source, live, request.action, planned, by)
    end
  end

  # The names of the slots the picks name by their numbers, read once
  defp slot_names(source, live, picks) do
    numbers = picks |> Enum.take(Picks.max_picks()) |> Enum.map(& &1.number) |> Enum.reject(&is_nil/1) |> Enum.uniq()
    names = Source.read(source, live, fn state -> Map.new(numbers, &{&1, Logic.slot_name(state, &1)}) end)
    &Map.get(names, &1)
  end

  defp known_names(source, live, action, picks) do
    for slot <- picks |> Enum.map(& &1.slot) |> Enum.uniq(), into: %{} do
      names = Source.read(source, live, &Queries.cheat_names(&1, slot))
      # The incoming locations (from the spoiler log's placements) only for a slot that has a location checked to it
      incoming = action == :location and Enum.any?(picks, &(&1.slot == slot and &1.from not in [nil, slot]))
      {slot, if(names != nil and incoming, do: Offers.names(source, live.id, slot), else: names)}
    end
  end

  defp run_pick(source, live, action, pick, by) do
    {command, checks} =
      if action == :location,
        do: single_location(source, live, pick.world, pick.value),
        else: {Commands.command(action, pick.world, pick.value), []}

    cheat = %{command: command, action: action, slot: pick.world, shown: pick.value, by: by, checks: checks}
    about = if pick.slot != pick.world, do: pick.slot
    Carrying.carry_out(source, live, Map.put(cheat, :about, about))
  end

  defp send_picks(source, live, action, planned, by) do
    # The locations' IDs, by their world and name: they go several at once (a name the tracker can't place goes alone)
    {ids, checks} = if action == :location, do: ids(source, live, planned), else: {%{}, []}
    # Kept before any command goes: their sends don't make their worlds online (the cheat's line comes after the
    # commands, of what was carried out; what wasn't is harmless)
    :ok = Carrying.keep_checks(source, live, action, checks)
    sent = Picks.send_picks(action, planned, ids, &GameServerClient.command(source.client, live.id, &1))
    :ok = Carrying.record_picks(source, live, action, sent, by)

    cond do
      sent.failure != nil -> raise sent.failure
      sent.stopped -> SessionProblemError.raise!(409, :server_not_running)
      true -> :ok
    end
  end

  defp ids(source, live, planned) do
    worlds = planned |> Enum.group_by(& &1.world, & &1.value) |> Map.to_list()

    found =
      Source.read(source, live, fn state ->
        for {world, names} <- worlds,
            {name, id} <- Queries.location_ids(state, world, names),
            do: {world, name, Queries.slot_number(state, world), id}
      end)

    ids = Map.new(found, fn {world, name, _number, id} -> {{world, name}, id} end)
    {ids, for({_world, _name, number, id} <- found, number != nil, do: %CheckedLocation{slot: number, location: id})}
  end
end
