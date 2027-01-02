defmodule Randogeddon.Tracker.State.ViewJson do
  @moduledoc """
  The session state's views as JSON objects, as the web app reads them: camelCase names, `nil` left out, defaults
  written, enums by their serial names; and the two kept with the state read back (a feed's event, a connection
  session). Encoded with `Randogeddon.Core.ApiJson.encode/1`. The summary's and a slot's details' samples:
  contract/tracker/summary.json, player_detail.json.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.LogicProgress
  alias Randogeddon.Tracker.State.Lines
  alias Randogeddon.Tracker.State.Views

  @event_types ~w(item hint goal release collect join part chat countdown unlock handout cheat link)a

  @doc "The dashboard's summary."
  @spec summary(Views.Summary.t()) :: ApiJson.object()
  def summary(%Views.Summary{} = s) do
    ApiJson.compact(%{
      "title" => s.title,
      "sessionId" => s.session_id,
      "connected" => s.connected,
      "error" => s.error,
      "errorRefused" => s.error_refused,
      "serverAsleep" => s.server_asleep,
      "spoilerCompleting" => s.spoiler_completing,
      "spoilerReady" => s.spoiler_ready,
      "logic" => s.logic && LogicProgress.fields(s.logic),
      "seedName" => s.seed_name,
      "serverVersion" => s.server_version,
      "generatorVersion" => s.generator_version,
      "hintCost" => s.hint_cost,
      "hintSettings" => hint_settings(s.hint_settings),
      "startedAt" => s.started_at,
      "sessionTimeMs" => s.session_time_ms,
      "sessionRunningSince" => s.session_running_since,
      "finishesAt" => s.finishes_at,
      "finishedAt" => s.finished_at,
      "managerUnavailable" => s.manager_unavailable,
      "createdAt" => s.created_at,
      "releaseMode" => s.release_mode,
      "version" => s.version,
      "totals" => totals(s.totals),
      "people" => Enum.map(s.people, &person/1),
      "players" => Enum.map(s.players, &player_summary/1),
      "events" => Enum.map(s.events, &feed_event/1),
      "hints" => Enum.map(s.hints, &hint_view/1)
    })
  end

  @doc "Which hint systems are in play."
  @spec hint_settings(Views.HintSettings.t()) :: ApiJson.object()
  def hint_settings(%Views.HintSettings{} = h) do
    %{
      "pointHints" => h.point_hints,
      "autoHints" => h.auto_hints,
      "picks" => h.picks,
      "costPercent" => h.cost_percent,
      "checkPoints" => h.check_points
    }
  end

  @doc "The session's totals."
  @spec totals(Views.Totals.t()) :: ApiJson.object()
  def totals(%Views.Totals{} = t) do
    %{
      "checked" => t.checked,
      "total" => t.total,
      "percent" => t.percent,
      "players" => t.players,
      "goals" => t.goals,
      "online" => t.online,
      "locked" => t.locked,
      "lockable" => t.lockable,
      "itemsSent" => t.items_sent,
      "progressionSent" => t.progression_sent,
      "trapsSent" => t.traps_sent,
      "deaths" => t.deaths,
      "trapLinks" => t.trap_links
    }
  end

  @doc "One person and their worlds."
  @spec person(Views.PersonSummary.t()) :: ApiJson.object()
  def person(%Views.PersonSummary{} = p) do
    ApiJson.compact(%{
      "name" => p.name,
      "slots" => p.slots,
      "checked" => p.checked,
      "total" => p.total,
      "percent" => p.percent,
      "goals" => p.goals,
      "online" => p.online,
      "lastActivity" => p.last_activity,
      "playTimeMs" => p.play_time_ms,
      "userId" => p.user_id,
      "deleted" => p.deleted
    })
  end

  @doc "A world's card."
  @spec player_summary(Views.PlayerSummary.t()) :: ApiJson.object()
  def player_summary(%Views.PlayerSummary{} = p) do
    ApiJson.compact(%{
      "slot" => p.slot,
      "name" => p.name,
      "game" => p.game,
      "checked" => p.checked,
      "total" => p.total,
      "percent" => p.percent,
      "status" => Atom.to_string(p.status),
      "online" => p.online,
      "connections" => p.connections,
      "lastActivity" => p.last_activity,
      "itemsReceived" => p.items_received,
      "itemsSent" => p.items_sent,
      "progressionSent" => p.progression_sent,
      "progressionReceived" => p.progression_received,
      "progressionChecks" => p.progression_checks,
      "progressionChecked" => p.progression_checked,
      "sent" => p.sent,
      "available" => p.available,
      "availablePack" => p.available_pack,
      "finishable" => p.finishable,
      "deaths" => p.deaths,
      "trapLinks" => p.trap_links,
      "hintPoints" => p.hint_points,
      "hintCost" => p.hint_cost,
      "person" => p.person,
      "playTimeMs" => p.play_time_ms,
      "onlineSince" => p.online_since,
      "lastOnlineAt" => p.last_online_at,
      "firstCheckAt" => p.first_check_at,
      "goalAt" => p.goal_at,
      "releasedAt" => p.released_at,
      "lastCheckAt" => p.last_check_at,
      "completedAt" => p.completed_at,
      "lock" => p.lock && lock_info(p.lock),
      "logicMismatch" => p.logic_mismatch
    })
  end

  @doc "A world's lock."
  @spec lock_info(Views.LockInfo.t()) :: ApiJson.object()
  def lock_info(%Views.LockInfo{} = l) do
    ApiJson.compact(%{
      "key" => l.key,
      "unlocked" => l.unlocked,
      "foundBy" => l.found_by,
      "foundAt" => l.found_at,
      "hintedAt" => l.hinted_at,
      "hintLocation" => l.hint_location,
      "hintSlot" => l.hint_slot,
      "byServer" => l.by_server
    })
  end

  @doc "One line of the feed."
  @spec feed_event(Views.FeedEvent.t()) :: ApiJson.object()
  def feed_event(%Views.FeedEvent{} = e) do
    ApiJson.compact(%{
      "id" => e.id,
      "ts" => e.ts,
      "type" => Atom.to_string(e.type),
      "slot" => e.slot,
      "sender" => e.sender,
      "receiver" => e.receiver,
      "finder" => e.finder,
      "item" => e.item,
      "location" => e.location,
      "flags" => e.flags,
      "found" => e.found,
      "cheat" => e.cheat,
      "message" => e.message,
      "cheatAction" => e.cheat_action && Lines.cheat_action_name(e.cheat_action),
      "cheatBy" => e.cheat_by,
      "cheatRole" => e.cheat_role,
      "cheatSlot" => e.cheat_slot,
      "cheatValue" => e.cheat_value,
      "cheatCount" => e.cheat_count,
      "link" => e.link,
      "linkSource" => e.link_source,
      "afterGoal" => e.after_goal,
      "playerName" => e.player_name,
      "senderName" => e.sender_name,
      "receiverName" => e.receiver_name,
      "finderName" => e.finder_name,
      "itemName" => e.item_name,
      "locationName" => e.location_name
    })
  end

  @doc "One hint."
  @spec hint_view(Views.HintView.t()) :: ApiJson.object()
  def hint_view(%Views.HintView{} = h) do
    %{
      "receivingPlayer" => h.receiving_player,
      "findingPlayer" => h.finding_player,
      "location" => h.location,
      "item" => h.item,
      "found" => h.found,
      "entrance" => h.entrance,
      "itemFlags" => h.item_flags,
      "status" => h.status,
      "finderName" => h.finder_name,
      "receiverName" => h.receiver_name,
      "itemName" => h.item_name,
      "locationName" => h.location_name,
      "slotOnly" => h.slot_only
    }
  end

  @doc "A stretch of time a game client was connected (`stop` is its `end`)."
  @spec connection_session(Views.ConnectionSession.t()) :: ApiJson.object()
  def connection_session(%Views.ConnectionSession{} = c) do
    ApiJson.compact(%{"start" => c.start, "end" => c.stop, "implicit" => c.implicit, "cut" => c.cut})
  end

  @doc "A slot's details."
  @spec player_detail(Views.PlayerDetail.t()) :: ApiJson.object()
  def player_detail(%Views.PlayerDetail{} = d) do
    ApiJson.compact(%{
      "slot" => d.slot,
      "name" => d.name,
      "game" => d.game,
      "items" => Enum.map(d.items, &item_view/1),
      "missing" => d.missing,
      "checked" => d.checked,
      "total" => d.total,
      "progressionReceived" => d.progression_received,
      "progressionChecks" => d.progression_checks,
      "progressionChecked" => d.progression_checked,
      "sent" => d.sent,
      "available" => d.available,
      "availableLocations" => d.available_locations,
      "availablePack" => d.available_pack,
      "packAvailableLocations" => d.pack_available_locations,
      "availableBy" => d.available_by && available_by_name(d.available_by),
      "availableByChangeable" => d.available_by_changeable,
      "finishable" => d.finishable,
      "deaths" => d.deaths,
      "trapLinks" => d.trap_links,
      "sessions" => Enum.map(d.sessions, &connection_session/1),
      "hintPoints" => d.hint_points,
      "sentItems" => Enum.map(d.sent_items, &sent_view/1),
      "map" => d.map && map_view(d.map),
      "logicMismatch" => d.logic_mismatch
    })
  end

  defp item_view(%Views.ReceivedItemView{} = i),
    do: %{"item" => i.item, "from" => i.from, "location" => i.location, "flags" => i.flags}

  defp sent_view(%Views.SentItemView{} = i),
    do: %{"item" => i.item, "to" => i.to, "location" => i.location, "flags" => i.flags}

  @doc "A slot's status from its name; an archive of before 0.19.11 says `playing` for `online`."
  @spec read_player_status(term()) :: {:ok, Views.PlayerSummary.status()} | :error
  def read_player_status("playing"), do: {:ok, :online}

  def read_player_status(name) do
    case Enum.find(~w(not_started idle locked online complete goal released)a, &(Atom.to_string(&1) == name)) do
      nil -> :error
      status -> {:ok, status}
    end
  end

  @doc "Which logic counts a slot's available checks (`AvailableBy`), by its name."
  @spec available_by_name(:pack | :ours) :: String.t()
  def available_by_name(:pack), do: "PACK"
  def available_by_name(:ours), do: "OURS"

  @doc "`AvailableBy` from its name; `:error` for none."
  @spec available_by(term()) :: {:ok, :pack | :ours} | :error
  def available_by("PACK"), do: {:ok, :pack}
  def available_by("OURS"), do: {:ok, :ours}
  def available_by(_name), do: :error

  @doc "A slot's map."
  @spec map_view(Views.MapView.t()) :: ApiJson.object()
  def map_view(%Views.MapView{} = m) do
    %{
      "regions" => Enum.map(m.regions, &%{"name" => &1.name, "locations" => &1.locations}),
      "links" => m.links,
      "blocked" => m.blocked,
      "needs" => Enum.map(m.needs, &%{"region" => &1.region, "item" => &1.item})
    }
  end

  @doc "A check of the chain of what blocks a check, by names."
  @spec blocked_step(Views.BlockedStep.t()) :: ApiJson.object()
  def blocked_step(%Views.BlockedStep{} = b) do
    ApiJson.compact(%{
      "slot" => b.slot,
      "slotName" => b.slot_name,
      "game" => b.game,
      "location" => b.location,
      "state" => b.state,
      "by" => b.by,
      "needs" => Enum.map(b.needs, &blocked_need/1),
      "more" => b.more,
      "enough" => b.enough,
      "note" => b.note,
      "ref" => b.ref,
      "again" => b.again
    })
  end

  @doc "An item a blocked check waits for, by name."
  @spec blocked_need(Views.BlockedNeed.t()) :: ApiJson.object()
  def blocked_need(%Views.BlockedNeed{} = n) do
    %{
      "item" => n.item,
      "flags" => n.flags,
      "playerName" => n.player_name,
      "at" => Enum.map(n.at, &blocked_step/1),
      "copies" => n.copies
    }
  end

  @doc "Where an item of a slot still lies, by names."
  @spec blocked_item_step(Views.BlockedItemStep.t()) :: ApiJson.object()
  def blocked_item_step(%Views.BlockedItemStep{} = b) do
    %{
      "slot" => b.slot,
      "slotName" => b.slot_name,
      "game" => b.game,
      "need" => blocked_need(b.need),
      "placed" => b.placed
    }
  end

  @doc "The names of the items a slot can be asked about."
  @spec blocked_item_names(Views.BlockedItemNames.t()) :: ApiJson.object()
  def blocked_item_names(%Views.BlockedItemNames{items: items}), do: %{"items" => items}

  @doc "A feed's event as it was kept (its names left out); `{:error, why}` for one that can't be read."
  @spec read_feed_event(term()) :: {:ok, Views.FeedEvent.t()} | {:error, String.t()}
  def read_feed_event(value) do
    with {:ok, o} <- ApiJson.object(value),
         {:ok, id} <- ApiJson.integer(o, "id", :required, 64),
         {:ok, ts} <- ApiJson.integer(o, "ts", :required, 64),
         {:ok, type} <- event_type(Map.get(o, "type")),
         {:ok, ids} <- optional_integers(o, ~w(slot sender receiver finder cheatCount)),
         {:ok, longs} <- optional_integers(o, ~w(item location), 64),
         {:ok, flags} <- ApiJson.integer(o, "flags", 0),
         {:ok, found} <- ApiJson.boolean(o, "found", false),
         {:ok, cheat} <- ApiJson.boolean(o, "cheat", false),
         {:ok, after_goal} <- ApiJson.boolean(o, "afterGoal", false),
         {:ok, texts} <- optional_strings(o),
         {:ok, action} <- cheat_action(Map.get(o, "cheatAction")) do
      event = %Views.FeedEvent{id: id, ts: ts, type: type, flags: flags, found: found, cheat: cheat}
      {:ok, struct!(event, [{:cheat_action, action}, {:after_goal, after_goal || nil} | ids ++ longs ++ texts])}
    end
  end

  @texts ~w(message cheatBy cheatRole cheatSlot cheatValue link linkSource playerName senderName receiverName
            finderName itemName locationName)

  defp event_type(name) when is_binary(name) do
    case Enum.find(@event_types, &(Atom.to_string(&1) == name)) do
      nil -> {:error, "type: not an event's type"}
      type -> {:ok, type}
    end
  end

  defp event_type(_name), do: {:error, "type: missing"}

  defp cheat_action(nil), do: {:ok, nil}

  defp cheat_action(name) do
    case Lines.cheat_action(name) do
      {:ok, action} -> {:ok, action}
      :error -> {:error, "cheatAction: not a cheat's action"}
    end
  end

  defp optional_integers(o, keys, bits \\ 32) do
    Enum.reduce_while(keys, {:ok, []}, fn key, {:ok, acc} ->
      case ApiJson.optional_integer(o, key, bits) do
        {:ok, value} -> {:cont, {:ok, [{field(key), value} | acc]}}
        error -> {:halt, error}
      end
    end)
  end

  defp optional_strings(o) do
    Enum.reduce_while(@texts, {:ok, []}, fn key, {:ok, acc} ->
      case ApiJson.optional_string(o, key) do
        {:ok, value} -> {:cont, {:ok, [{field(key), value} | acc]}}
        error -> {:halt, error}
      end
    end)
  end

  # A JSON name as the struct's field: `cheatCount` is `cheat_count`
  defp field(key), do: key |> Macro.underscore() |> String.to_existing_atom()

  @doc "A connection session as it was kept; `{:error, why}` for one that can't be read."
  @spec read_connection_session(term()) :: {:ok, Views.ConnectionSession.t()} | {:error, String.t()}
  def read_connection_session(value) do
    with {:ok, o} <- ApiJson.object(value),
         {:ok, start} <- ApiJson.integer(o, "start", :required, 64),
         {:ok, stop} <- ApiJson.optional_integer(o, "end", 64),
         {:ok, implicit} <- ApiJson.boolean(o, "implicit", false),
         {:ok, cut} <- ApiJson.boolean(o, "cut", false) do
      {:ok, %Views.ConnectionSession{start: start, stop: stop, implicit: implicit, cut: cut}}
    end
  end
end
