defmodule Randogeddon.Tracker.Sessions.ShareLinks do
  @moduledoc """
  A session's share link (ShareLinks.kt): whoever has it follows the session without a login, read-only (for a
  stream): the players' summary, no passwords, no spoiler, no connection. Made and turned off by its players, support
  and Session-Managers; a new link replaces the old one. The token is shown once and stored only as its SHA-256.

  The pages it opens (`/api/watch/{token}/...`) need the live state: they come with a later step (`session_of/2` is
  what they will ask).
  """

  require Logger

  alias Randogeddon.Core.Stores.ShareLinks, as: ShareLinkStore
  alias Randogeddon.Tracker.Accounts.Tokens
  alias Randogeddon.Tracker.Sessions.Directory
  alias Randogeddon.Tracker.Sessions.KnownSession
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Sessions.Views.ShareLinkView

  @doc "Whether session `id` has a link on, by whom and since when."
  @spec view(Directory.t(), String.t()) :: ShareLinkView.t()
  def view(directory, id) do
    session = Directory.require!(directory, id)

    case ShareLinkStore.of(session.id) do
      nil -> %ShareLinkView{}
      link -> %ShareLinkView{on: true, created_by: link.created_by, created_at: millis(link.created_at)}
    end
  end

  @doc """
  A new link for session `id` by `by` (a name; the old one stops working), with its token: the only time it is
  shown.
  """
  @spec create(Directory.t(), String.t(), String.t()) :: ShareLinkView.t()
  def create(directory, id, by) do
    session = Directory.require!(directory, id)
    token = Tokens.new_token()
    if not ShareLinkStore.replace(session.id, Tokens.token_hash(token), by), do: SessionProblemError.no_session!(id)
    Logger.info("#{by} made a new share link for #{session.id}")
    %{view(directory, session.id) | token: token}
  end

  defp millis(%DateTime{} = at), do: DateTime.to_unix(at, :millisecond)

  @doc "Turns session `id`'s link off (by `by`, a name)."
  @spec remove(Directory.t(), String.t(), String.t()) :: :ok
  def remove(directory, id, by) do
    session = Directory.require!(directory, id)
    if ShareLinkStore.remove(session.id), do: Logger.info("#{by} turned the share link of #{session.id} off")
    :ok
  end

  @doc "The session whose link `token` is; `nil`: no such link (any more)."
  @spec session_of(Directory.t(), String.t()) :: KnownSession.t() | nil
  def session_of(directory, token) do
    case ShareLinkStore.session_with(Tokens.token_hash(token)) do
      nil -> nil
      id -> Directory.get(directory, id)
    end
  end
end
