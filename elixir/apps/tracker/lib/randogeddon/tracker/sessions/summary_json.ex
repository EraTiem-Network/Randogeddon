defmodule Randogeddon.Tracker.Sessions.SummaryJson do
  @moduledoc """
  What the live sessions serve, as JSON objects (`Randogeddon.Core.ApiJson`'s: the API's names, `nil` left out): a
  session's summary (`Summary`), a slot's details (`PlayerDetail`) and a finished session's archive (the summary, every
  slot's details, who finished it, its slots' last pack items), and what is made of them before they go out: the kept
  summary with who is online now (`with_presence/3`), the last available checks kept (`with_kept_available/2`), the
  people's accounts (`with_accounts/2`), the logic's warnings without their reasons (`without_logic_reasons/1`), a share
  link's (`public/1`), the pack's counts as the last known (`with_pack_not_live/1`), a kept dashboard without the pack
  counts of a slot still locked (`without_locked_packs/1`).

  A live summary is made here from the state's (`Randogeddon.Tracker.State.ViewJson.summary/1`); an archive (and a kept
  dashboard) is read from the database's JSON as it was written (`read_archived/1`), with only a slot status of before
  0.19.11 (`playing`) read as `online`.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Stores.SessionSetup.Setup
  alias Randogeddon.Tracker.State.IdSet

  @typedoc "A summary, a slot's details or an archive, as JSON."
  @type object :: ApiJson.object()

  @typedoc "Who is connected now, by slot: their connections and since when (`nil`: not online)."
  @type presence :: %{optional(integer()) => {non_neg_integer(), integer() | nil}}

  @doc """
  An archive's (or a kept dashboard's) JSON read: the archive without its slots' pack items, and those apart (slot ->
  report, as written); `:error` for what isn't one.
  """
  @spec read_archived(String.t()) :: {:ok, object(), object()} | :error
  def read_archived(text) do
    with {:ok, %{"summary" => %{} = summary} = object} <- JSON.decode(text),
         details when is_list(details) <- Map.get(object, "details", []),
         items when is_map(items) <- Map.get(object, "packItems") || %{} do
      archived = %{"summary" => with_statuses(summary), "details" => details}
      {:ok, put(archived, "finishedBy", object["finishedBy"]), items}
    else
      _other -> :error
    end
  end

  # A slot's status of before 0.19.11 (`playing`) is `online`
  defp with_statuses(summary) do
    case summary["players"] do
      players when is_list(players) -> %{summary | "players" => Enum.map(players, &with_status/1)}
      _none -> summary
    end
  end

  defp with_status(%{"status" => "playing"} = player), do: %{player | "status" => "online"}
  defp with_status(player), do: player

  @doc "An archive as `/archive` answers it (and as the database keeps it): with its slots' pack items."
  @spec archived(object(), [object()], String.t() | nil, object()) :: object()
  def archived(summary, details, finished_by, pack_items \\ %{}) do
    put(%{"summary" => summary, "details" => details, "packItems" => pack_items}, "finishedBy", finished_by)
  end

  @doc "`archive` (`read_archived/1`'s) as `/archive` answers it: its slots' pack items never go with it."
  @spec archive_answer(object()) :: object()
  def archive_answer(archive), do: Map.put(archive, "packItems", %{})

  @doc """
  The kept summary as it is now: who is connected comes from the events the tracker replayed (`presence`), the
  connection's state from the `live` summary.
  """
  @spec with_presence(object(), object(), presence()) :: object()
  def with_presence(kept, live, presence) do
    worlds = Enum.map(kept["players"] || [], &present(&1, presence))
    online = for %{"online" => true, "slot" => slot} <- worlds, do: slot
    people = Enum.map(kept["people"] || [], &person_online(&1, online))
    totals = Map.put(kept["totals"] || %{}, "online", length(online))

    kept
    |> Map.merge(%{"players" => worlds, "people" => people, "totals" => totals})
    |> Map.merge(Map.take(live, ["connected", "version", "startedAt"]))
    |> put("error", live["error"])
  end

  defp person_online(person, online), do: Map.put(person, "online", Enum.any?(person["slots"] || [], &(&1 in online)))

  defp present(world, presence) do
    {online, since} = Map.get(presence, world["slot"], {0, nil})
    world |> Map.merge(%{"online" => online > 0, "connections" => online}) |> put("onlineSince", since)
  end

  @doc """
  The available checks not counted since the tracker's start: the last ones `kept` (an archive's form; `nil`: none),
  with whether the goal was in reach and whether they may be wrong; a pack's count as the last known.
  """
  @spec with_kept_available(object(), object() | nil) :: object()
  def with_kept_available(summary, nil), do: summary

  def with_kept_available(summary, kept) do
    by_slot = Map.new(kept["summary"]["players"] || [], &{&1["slot"], &1})
    Map.put(summary, "players", Enum.map(summary["players"] || [], &kept_available(&1, by_slot)))
  end

  defp kept_available(%{"available" => available} = player, _by_slot) when available != nil, do: player

  defp kept_available(player, by_slot) do
    kept_counts(player, Map.get(by_slot, player["slot"], %{}))
  end

  defp kept_counts(object, kept) do
    object
    |> put("available", kept["available"])
    |> put("availablePack", if(kept["availablePack"] != nil, do: false))
    |> put("finishable", kept["finishable"])
    |> put("logicMismatch", kept["logicMismatch"])
  end

  @doc """
  A slot's details with its last available checks `kept` (as `with_kept_available/2`), those of them still left; as they
  are once they are counted, or without any kept.
  """
  @spec with_kept_detail(object(), object() | nil) :: object()
  def with_kept_detail(%{"available" => available} = detail, _kept) when available != nil, do: detail

  def with_kept_detail(detail, %{"details" => details}) when is_list(details) do
    kept = Enum.find(details, %{}, &(&1["slot"] == detail["slot"]))
    missing = IdSet.new(detail["missing"] || [])

    detail
    |> kept_counts(kept)
    |> put("availableBy", kept["availableBy"])
    |> put("availableLocations", left(kept["availableLocations"] || [], missing))
    |> put("packAvailableLocations", left(kept["packAvailableLocations"], missing))
  end

  def with_kept_detail(detail, _kept), do: detail

  defp left(nil, _missing), do: nil
  defp left(names, missing), do: Enum.filter(names, &IdSet.member?(missing, &1))

  @doc """
  Each person with their account's ID, whether it is deleted and its avatar's hash (also in an archive written before:
  the setup knows who was who).
  """
  @spec with_accounts(object(), Setup.t() | nil) :: object()
  def with_accounts(summary, nil), do: summary

  def with_accounts(summary, %Setup{members: members} = setup) do
    ids = Map.new(members, fn {id, name} -> {name, id} end)
    Map.put(summary, "people", Enum.map(summary["people"] || [], &with_account(&1, ids, setup)))
  end

  defp with_account(person, ids, setup) do
    case Map.get(ids, person["name"]) do
      nil -> person
      id -> person |> put("userId", id) |> put("deleted", id in setup.deleted) |> put("avatar", setup.avatars[id])
    end
  end

  @doc "Every slot's logic warning without its reason (an empty one is a warning without one)."
  @spec without_logic_reasons(object()) :: object()
  def without_logic_reasons(%{"players" => players} = summary) when is_list(players),
    do: %{summary | "players" => Enum.map(players, &without_logic_reason/1)}

  def without_logic_reasons(summary), do: summary

  @doc "A slot's (or a card's) logic warning without its reason."
  @spec without_logic_reason(object()) :: object()
  def without_logic_reason(%{"logicMismatch" => reason} = detail) when reason != nil,
    do: %{detail | "logicMismatch" => ""}

  def without_logic_reason(detail), do: detail

  @doc "An archive with every logic warning, without its reason."
  @spec archive_without_logic_reasons(object()) :: object()
  def archive_without_logic_reasons(archive) do
    %{
      archive
      | "summary" => without_logic_reasons(archive["summary"]),
        "details" => Enum.map(archive["details"], &without_logic_reason/1)
    }
  end

  @doc """
  The summary for a share link: the people without their accounts, no connection error (it names our hosts), of the logic
  only its status (a failed one's problem can name our files) and its warnings without their reasons, no word of a
  Session-Manager kept out.
  """
  @spec public(object()) :: object()
  def public(summary) do
    summary
    |> without_logic_reasons()
    |> Map.delete("error")
    |> put("logic", summary["logic"] && Map.take(summary["logic"], ["status"]))
    |> Map.put("people", Enum.map(summary["people"] || [], &Map.delete(&1, "userId")))
    |> Map.put("managerUnavailable", false)
  end

  @doc "A summary's (or a slot's details') pack counts as the last known: `availablePack` `false` where it was `true`."
  @spec with_pack_not_live(object()) :: object()
  def with_pack_not_live(%{"players" => players} = summary) when is_list(players),
    do: %{summary | "players" => Enum.map(players, &with_pack_not_live/1)}

  def with_pack_not_live(%{"availablePack" => true} = detail), do: %{detail | "availablePack" => false}
  def with_pack_not_live(detail), do: detail

  @doc """
  A kept dashboard (an archive's form) without a pack count for a slot its summary shows still locked: its count is then
  the session's logic's, which is none for a locked slot.
  """
  @spec without_locked_packs(object()) :: object()
  def without_locked_packs(%{"summary" => summary, "details" => details} = archive) do
    locked = for %{"lock" => %{"unlocked" => false}, "slot" => slot} <- summary["players"] || [], do: slot
    players = Enum.map(summary["players"] || [], &unpacked_card(&1, &1["slot"] in locked))
    details = Enum.map(details, &unpacked(&1, &1["slot"] in locked))
    %{archive | "summary" => Map.put(summary, "players", players), "details" => details}
  end

  defp unpacked_card(%{"availablePack" => _pack} = card, true),
    do: card |> Map.delete("availablePack") |> Map.put("available", 0)

  defp unpacked_card(card, _locked), do: card

  defp unpacked(detail, true) do
    if Map.has_key?(detail, "availablePack") or Map.has_key?(detail, "packAvailableLocations"),
      do: detail |> Map.drop(["availablePack", "packAvailableLocations", "availableBy"]) |> Map.put("available", 0),
      else: detail
  end

  defp unpacked(detail, _locked), do: detail

  @doc "`object` with `key` set to `value`; left out where `value` is `nil` (as `ApiJson` writes a model)."
  @spec put(object(), String.t(), term()) :: object()
  def put(object, key, nil), do: Map.delete(object, key)
  def put(object, key, value), do: Map.put(object, key, value)
end
