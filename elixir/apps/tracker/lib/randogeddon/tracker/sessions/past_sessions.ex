defmodule Randogeddon.Tracker.Sessions.PastSessions do
  @moduledoc """
  The lists of sessions: the sessions a user sees, those they have a part in, every session for Administrators
  (`visible_to/3`), each as `entry/4` shows it; and how long a finished one can be reopened (`reopen_until/2`) and when
  it is deleted by itself (`deletes_at/4`). Finished ones are kept until an Administrator or a Session-Manager deletes
  them or their auto-deletion does.

  The times are the database's (UTC without a zone), a list's are epoch milliseconds.
  """

  alias Randogeddon.Core.Models.SessionServers
  alias Randogeddon.Core.Stores.SessionFinish.FinishState
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Sessions.KnownSession
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.LiveViews
  alias Randogeddon.Tracker.Sessions.SessionStatus

  # A finished session can be reopened this long, unless it was completed
  @reopen_days 14

  @typedoc "A session in the lists (`SessionEntry`; `Randogeddon.Tracker.Web.AdminJson` writes it)."
  @type entry :: %{
          id: String.t(),
          seed_name: String.t(),
          spoiler_ready: boolean(),
          title: String.t(),
          status: SessionStatus.t(),
          created_at: integer() | nil,
          finished_at: integer() | nil,
          finished_by: String.t() | nil,
          players: [String.t()],
          my_slots: [String.t()],
          my_role: String.t() | nil,
          slots: integer(),
          percent: number(),
          checked: integer(),
          total: integer(),
          goals: integer(),
          online: integer(),
          avatars: %{optional(String.t()) => String.t()},
          reopen_until: integer() | nil,
          keep: boolean(),
          deletes_at: integer() | nil,
          server: SessionServers.state() | nil
        }

  @doc "How many days a finished session can be reopened (REOPEN_WINDOW)."
  @spec reopen_days() :: pos_integer()
  def reopen_days, do: @reopen_days

  @doc "Until when a session finished at `finished_at` can be reopened; `nil`: not at all, it was `completed` (100 %)."
  @spec reopen_until(NaiveDateTime.t(), boolean()) :: NaiveDateTime.t() | nil
  def reopen_until(_finished_at, true), do: nil
  def reopen_until(finished_at, false), do: NaiveDateTime.add(finished_at, @reopen_days, :day)

  @doc """
  When a session finished at `finished_at` is deleted by itself: `days` after it finished, or after its auto-deletion
  was enabled again (`since`), whichever is later; `nil`: never (`keep`, or no `days`).
  """
  @spec deletes_at(NaiveDateTime.t(), boolean(), integer(), NaiveDateTime.t() | nil) :: NaiveDateTime.t() | nil
  def deletes_at(finished_at, keep, days, since \\ nil)
  def deletes_at(_finished_at, true, _days, _since), do: nil
  def deletes_at(_finished_at, _keep, days, _since) when days <= 0, do: nil

  def deletes_at(finished_at, _keep, days, since) do
    from = if since != nil and NaiveDateTime.compare(since, finished_at) == :gt, do: since, else: finished_at
    NaiveDateTime.add(from, days, :day)
  end

  @doc """
  What becomes of a session with the finish state `finish`, its checks `percent` done, with a retention of `days`
  (epoch ms): until when it can be reopened and when it is deleted; both `nil` while it runs.
  """
  @spec dates(FinishState.t() | nil, number() | nil, integer()) :: %{
          reopen_until: integer() | nil,
          deletes_at: integer() | nil
        }
  def dates(%FinishState{finished_at: %NaiveDateTime{} = at} = finish, percent, days) do
    %{
      reopen_until: at |> reopen_until(SessionStatus.completed?(percent)) |> LiveSession.epoch_ms(),
      deletes_at: at |> deletes_at(finish.keep, days, finish.retained_since) |> LiveSession.epoch_ms()
    }
  end

  def dates(_running, _percent, _days), do: %{reopen_until: nil, deletes_at: nil}

  @doc """
  What `user` may see of the live sessions `sessions` (every session they have a part in; an Administrator all), the
  newest first; `days`: the finished ones' retention. The game server only for those who manage it.
  """
  @spec visible_to(atom(), User.t(), integer()) :: [entry()]
  def visible_to(sessions, %User{} = user, days) do
    for live <- LiveSessions.all(sessions),
        role <- [LiveSession.role_of(live, user)],
        role != nil or user.administrator do
      manages = user.administrator or user.id in KnownSession.managers(LiveSession.known(live))
      entry(sessions, live, days, %{person: LiveSession.person_of(live, user), role: role, admin: manages})
    end
  end

  @doc """
  `live` as the lists show it to someone: `person`, who they are in it; `role`, their part in it; `admin`: with its
  game server.
  """
  @spec entry(atom(), LiveSession.t(), integer(), %{
          person: String.t() | nil,
          role: String.t() | nil,
          admin: boolean()
        }) :: entry()
  def entry(sessions, %LiveSession{finish: finish} = live, days, viewer) do
    summary = summary(sessions, live)
    totals = totals(summary)
    people = LiveSession.people(live)

    finish
    |> dates(totals.percent, days)
    |> Map.merge(totals)
    |> Map.merge(finished(finish))
    |> Map.merge(%{
      id: live.id,
      seed_name: live.record.seed_name,
      spoiler_ready: LiveSession.playthrough_ready?(live),
      title: summary["title"] || LiveSessions.settings(sessions).title,
      status: SessionStatus.status_of(finish, totals.percent),
      created_at: LiveSession.epoch_ms(live.record.created_at),
      players: Enum.map(people, fn {name, _slots} -> name end),
      avatars: avatars(live.setup),
      my_slots: if(viewer.person, do: KnownSession.slots_of(people, viewer.person), else: []),
      my_role: viewer.role,
      server: if(viewer.admin, do: live.server && live.server.state)
    })
  end

  # Its players' avatars, by their names in it
  defp avatars(nil), do: %{}
  defp avatars(setup), do: for({id, name} <- setup.members, hash = setup.avatars[id], into: %{}, do: {name, hash})

  defp totals(summary) do
    totals = summary["totals"] || %{}
    number = &Map.get(totals, &1, 0)

    %{
      slots: number.("players"),
      percent: Map.get(totals, "percent", 0.0),
      checked: number.("checked"),
      total: number.("total"),
      goals: number.("goals"),
      online: number.("online")
    }
  end

  defp finished(nil), do: %{finished_at: nil, finished_by: nil, keep: false}

  defp finished(%FinishState{} = finish),
    do: %{finished_at: LiveSession.epoch_ms(finish.finished_at), finished_by: finish.finished_by, keep: finish.keep}

  # Its summary; nothing of it where it can't be made right now
  defp summary(sessions, live) do
    LiveViews.shown(sessions, live).summary
  rescue
    _problem -> %{}
  catch
    :exit, _gone -> %{}
  end
end
