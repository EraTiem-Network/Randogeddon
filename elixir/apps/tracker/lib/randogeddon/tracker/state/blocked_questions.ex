defmodule Randogeddon.Tracker.State.BlockedQuestions do
  @moduledoc """
  The session state's questions about what blocks a check: every slot the logic is asked about with its items and
  checked locations, and the keys found, as for the available checks. A `SessionProblemError` (404) where the state has
  no such slot (a lock slot isn't one), or the slot no such check or item. The routes are
  `Randogeddon.Tracker.Web.BlockedRoutes`.
  """

  alias Randogeddon.Core.Models.BlockedItemRequest
  alias Randogeddon.Core.Models.BlockedRequest
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.State.Logic
  alias Randogeddon.Tracker.State.Queries
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.State.Views.BlockedItemNames

  @typedoc "How far it is followed: the usual tree, resolved fully, or only the nearest way."
  @type how :: :tree | :full | :nearest

  @doc "The question about what blocks `slot`'s check named `location`."
  @spec blocked_question(SessionState.t(), integer(), String.t(), how()) :: BlockedRequest.t()
  def blocked_question(%SessionState{} = s, slot, location, how \\ :tree) do
    name = slot_name!(s, slot)

    case Queries.location_id(s, slot, location) do
      nil ->
        SessionProblemError.raise!(404, :not_a_location, value: location, slot: name)

      id ->
        request = %BlockedRequest{slots: Logic.logic_slots(s), slot: slot, location: id, locks: Logic.locks_found(s)}
        followed(request, how)
    end
  end

  @doc "The question about where `slot`'s item named `item` still lies (by its ID in the slot's game)."
  @spec blocked_item_question(SessionState.t(), integer(), String.t(), how()) :: BlockedItemRequest.t()
  def blocked_item_question(%SessionState{} = s, slot, item, how \\ :tree) do
    name = slot_name!(s, slot)

    case Queries.item_id(s, slot, item) do
      nil ->
        SessionProblemError.raise!(404, :not_an_item, value: item, slot: name)

      id ->
        request = %BlockedItemRequest{slots: Logic.logic_slots(s), slot: slot, item: id, locks: Logic.locks_found(s)}
        followed(request, how)
    end
  end

  @doc "The names of the items `slot` can be asked about: its game's items, each once, sorted without regard to case."
  @spec blocked_item_names(SessionState.t(), integer()) :: BlockedItemNames.t()
  def blocked_item_names(%SessionState{} = s, slot) do
    _name = slot_name!(s, slot)
    names = s |> Queries.item_names_of(slot) |> List.wrap() |> Enum.uniq() |> Enum.sort_by(&{String.downcase(&1), &1})
    %BlockedItemNames{items: names}
  end

  defp followed(request, how), do: %{request | full: how == :full, nearest: how == :nearest}

  defp slot_name!(s, slot) do
    case Logic.slot_name(s, slot) do
      nil -> SessionProblemError.raise!(404, :no_slot, slot: slot)
      name -> name
    end
  end
end
