defmodule Randogeddon.Tracker.Test.SessionCast do
  @moduledoc """
  One session with someone in every part, for the tests of who may use its routes: a
  `Randogeddon.Tracker.Test.SessionHarness`'s session with the endpoint (`start/1`). Ada is an Administrator, Mara its
  Session-Manager (she plays the slot Couch too), Stu supports it, Piet plays Piet-HK and Couch, Paul Couch, Wim
  watches it, Olga only has a part in another session.
  """

  alias Randogeddon.Core.Stores.SessionRoles
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Test.EndpointHarness
  alias Randogeddon.Tracker.Test.SessionHarness

  @who [:ada, :mara, :stu, :piet, :paul, :wim, :olga]

  @doc """
  Starts it for one test: the harness's parts, the session's `id`, its `seed`, its routes'
  `path`, the `users`, and each one's login by who they are. `more`: more of `EndpointHarness.start/1`'s parts.
  """
  @spec start(map()) :: map()
  def start(more \\ %{}) do
    parts = Map.merge(SessionHarness.start_sessions(), more)
    :ok = EndpointHarness.start(parts)
    users = Map.new(@who, &{&1, SessionHarness.account("#{String.capitalize(Atom.to_string(&1))}#{parts.n}")})
    :ok = Users.set_admin(users.ada.id, true)
    id = SessionHarness.session(parts, "otter-#{parts.n}", users.mara, users.piet)
    _other = SessionHarness.session(parts, "badger-#{parts.n}", users.olga, users.olga)
    seed = "seed-#{id}"
    couch = Enum.map([users.piet, users.mara, users.paul], & &1.id)
    true = SessionSetup.set_slot_players(seed, "Couch", couch, false)
    true = SessionRoles.add(id, users.stu.id, "support", users.stu.name, users.mara.name)
    true = SessionRoles.add(id, users.wim.id, "watcher", users.wim.name, users.mara.name)
    :ok = LiveSessions.refresh()

    parts
    |> Map.merge(%{id: id, seed: seed, path: "/api/sessions/#{id}", users: users})
    |> Map.merge(Map.new(users, fn {who, user} -> {who, EndpointHarness.log_in(user)} end))
  end

  @doc """
  What each of them is told (`EndpointHarness.told/1`): Ada, Mara, Stu, Piet, Paul, Wim, Olga, then nobody (without a
  login).
  """
  @spec each(map(), atom(), String.t(), keyword()) :: [{pos_integer(), String.t() | nil}]
  def each(cast, method, path, options \\ []) do
    for who <- @who ++ [nil] do
      EndpointHarness.told(EndpointHarness.request(method, path, [as: who && Map.fetch!(cast, who)] ++ options))
    end
  end

  @doc "A share link of the session: its routes' path."
  @spec share(map()) :: String.t()
  def share(cast) do
    %{status: 201} = made = EndpointHarness.request(:post, "#{cast.path}/share", as: cast.piet)
    "/api/watch/#{EndpointHarness.json(made)["token"]}"
  end

  @doc "Mara finishes the session."
  @spec finish(map()) :: :ok
  def finish(cast) do
    %{status: 204} = EndpointHarness.request(:post, "#{cast.path}/manage/finish", as: cast.mara)
    :ok
  end
end
