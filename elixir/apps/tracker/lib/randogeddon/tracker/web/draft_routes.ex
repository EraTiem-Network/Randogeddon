defmodule Randogeddon.Tracker.Web.DraftRoutes do
  @moduledoc """
  The sessions being put together by their players (`/api/drafts`): one's list, a new one, one of them for who takes
  part in it, its people, its slots, its settings, and its session generated (202; asked about as any new session's).
  Who may do what: `Randogeddon.Tracker.Sessions.Drafts`. A plug per action, as `Randogeddon.Tracker.Health`.
  """

  @behaviour Plug

  import Plug.Conn, only: [fetch_query_params: 1]

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Stores.SessionDrafts
  alias Randogeddon.Core.Stores.SessionDrafts.Person
  alias Randogeddon.Core.Stores.SessionDrafts.Slot
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Sessions.Creations
  alias Randogeddon.Tracker.Sessions.Drafts
  alias Randogeddon.Tracker.Sessions.SessionPeople
  alias Randogeddon.Tracker.Sessions.SessionRequests
  alias Randogeddon.Tracker.Sessions.SlotForm
  alias Randogeddon.Tracker.Web.AdminJson
  alias Randogeddon.Tracker.Web.AdminUserRoutes
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Requests
  alias Randogeddon.Tracker.Web.Site
  alias Randogeddon.Tracker.Web.ViewJson

  @impl Plug
  @spec init(atom()) :: atom()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
  def call(conn, action) do
    Refusals.api_call(conn, fn -> answer(action, conn, Site.of(conn).creations, LoginGuards.actor(conn)) end)
  end

  defp answer(:list, conn, _creations, user), do: Answers.json(conn, Enum.map(Drafts.list(user), &listed/1))

  defp answer(:start, conn, creations, user) do
    Answers.with_body(conn, &SessionRequests.draft_start/1, fn conn, request ->
      Answers.json(conn, 201, view(Drafts.start(creations, request, user), user, false))
    end)
  end

  # As `user` sees it; no content while it is what they have (`?seen=`, its `state`)
  defp answer(:view, conn, creations, user) do
    draft = Drafts.of!(id(conn), user)
    view = view(draft, user, Creations.creating?(creations, draft.id))

    if fetch_query_params(conn).query_params["seen"] == view["state"],
      do: Answers.no_content(conn),
      else: Answers.json(conn, view)
  end

  defp answer(:change, conn, creations, user) do
    done(conn, &ApiJson.integer(&1, "slotsEach", :required), &Drafts.set_slots_each(creations, id(conn), &1, user))
  end

  defp answer(:delete, conn, creations, user) do
    :ok = Drafts.delete(creations, id(conn), user)
    Answers.no_content(conn)
  end

  defp answer(:settings, conn, creations, user),
    do: done(conn, &{:ok, &1}, &Drafts.set_settings(creations, id(conn), &1, user))

  # The accounts a manager can add
  defp answer(:choices, conn, _creations, user) do
    draft = Drafts.of!(id(conn), user)
    taken = MapSet.new(draft.people, & &1.id)

    people =
      if Drafts.manager?(draft, user), do: SessionPeople.pickable(&(not MapSet.member?(taken, &1.id))), else: []

    Answers.json(conn, Enum.map(people, &ViewJson.user_ref/1))
  end

  defp answer(:add_person, conn, creations, user) do
    [context, language] = [Site.context(conn), Refusals.language(conn)]
    done(conn, &Requests.add_person/1, &Drafts.add_person(creations, context, id(conn), &1, user, language))
  end

  defp answer(:change_person, conn, creations, user) do
    person = AdminUserRoutes.user_id(conn)
    done(conn, &SessionRequests.draft_person/1, &Drafts.change_person(creations, id(conn), person, &1, user))
  end

  defp answer(:remove_person, conn, creations, user) do
    :ok = Drafts.remove_person(creations, id(conn), AdminUserRoutes.user_id(conn), user)
    Answers.no_content(conn)
  end

  defp answer(:add_slot, conn, creations, user) do
    Answers.with_body(conn, &SessionRequests.draft_slot/1, fn conn, request ->
      Answers.json(conn, 201, %{"id" => Drafts.add_slot(creations, id(conn), request, user)})
    end)
  end

  defp answer(:change_slot, conn, creations, user),
    do: done(conn, &SessionRequests.draft_slot/1, &Drafts.change_slot(creations, id(conn), slot(conn), &1, user))

  defp answer(:remove_slot, conn, creations, user) do
    :ok = Drafts.remove_slot(creations, id(conn), slot(conn), user)
    Answers.no_content(conn)
  end

  defp answer(:generate, conn, creations, user) do
    Answers.with_body(conn, &SessionRequests.draft_generation/1, fn conn, asked ->
      request = Drafts.request!(id(conn), asked, user)
      Answers.json(conn, 202, AdminJson.creation(Creations.create(creations, request, user)))
    end)
  end

  defp done(conn, decoder, change) do
    Answers.with_body(conn, decoder, fn conn, request ->
      :ok = change.(request)
      Answers.no_content(conn)
    end)
  end

  defp id(conn), do: conn.path_params["id"] || ""
  defp slot(conn), do: conn.path_params["slot"] || ""

  @doc "One of the list (`DraftEntry`)."
  @spec listed(SessionDrafts.listed()) :: ApiJson.object()
  def listed(one) do
    %{
      "id" => one.id,
      "manager" => one.manager,
      "confirmed" => one.confirmed,
      "ready" => one.ready,
      "players" => one.players,
      "playersReady" => one.done
    }
  end

  @doc """
  A draft as `user` sees it (`DraftView`): the slots of others by what its visibility shows them (without `slots`:
  nothing), the settings and who declined only for its managers. `state` names exactly this answer.
  """
  @spec view(SessionDrafts.t(), User.t(), boolean()) :: ApiJson.object()
  def view(%SessionDrafts{} = draft, %User{} = user, generating) do
    manager = Drafts.manager?(draft, user)

    view =
      ApiJson.compact(%{
        "id" => draft.id,
        "visibility" => draft.visibility,
        "slotsEach" => draft.slots_each,
        "revision" => draft.revision,
        "you" => user.id,
        "manager" => manager,
        "generating" => generating,
        "people" => Enum.map(draft.people, &person(draft, user, &1)),
        "declined" => if(manager, do: draft.declined),
        "settings" => if(manager and draft.settings != nil, do: JSON.decode!(draft.settings))
      })

    Map.put(view, "state", Base.url_encode64(:crypto.hash(:sha256, :erlang.term_to_binary(view)), padding: false))
  end

  defp person(draft, user, %Person{} = person) do
    seen = for slot <- draft.slots, slot.owner == person.id, do: {Drafts.sight(draft, user, slot), slot}
    shown = draft.visibility != "ready" and Drafts.confirmed?(draft, user)
    hidden = not (shown or person.id == user.id or Drafts.manager?(draft, user))

    ApiJson.compact(%{
      "id" => person.id,
      "name" => person.name,
      "role" => person.role,
      "plays" => person.plays,
      "ready" => person.ready,
      "invited" => person.invited,
      "confirmed" => person.confirmed,
      "addedBy" => person.added_by,
      "avatar" => person.avatar,
      "slots" => if(not hidden, do: Enum.map(seen, &slot_of/1))
    })
  end

  defp slot_of({:game, %Slot{} = slot}), do: %{"id" => slot.id, "name" => slot.name, "game" => slot.game}

  defp slot_of({:all, %Slot{} = slot}) do
    form = Drafts.form(slot)

    {:game, slot}
    |> slot_of()
    |> Map.merge(ApiJson.compact(%{"yaml" => Drafts.yaml(slot), "form" => form && SlotForm.to_object(form)}))
  end
end
