defmodule Randogeddon.Core.Stores.ShareLinks do
  @moduledoc """
  Share links: a session followed without a login. One per session, stored only as the token's SHA-256
  (SessionStores.kt's `ShareLinkStore`); by the session's public ID. The tracker's alone.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.AccountRows
  alias Randogeddon.Core.Stores.SessionRows

  defmodule ShareLinkInfo do
    @moduledoc "A session's share link as it is on: who made it, and when (UTC) (SessionStores.kt's `ShareLinkInfo`)."

    @enforce_keys [:created_by, :created_at]
    defstruct [:created_by, :created_at]

    @type t :: %__MODULE__{created_by: String.t() | nil, created_at: DateTime.t()}
  end

  @replace "UPDATE share_links SET token_hash = $2, created_by = $3, created_at = $4 WHERE session_id = $1"
  @insert "INSERT INTO share_links (session_id, token_hash, created_by, created_at) VALUES ($1, $2, $3, $4) " <>
            "ON CONFLICT DO NOTHING"
  @of "SELECT l.created_by, l.created_at FROM share_links l JOIN sessions s ON s.id = l.session_id " <>
        "WHERE s.public_id = $1"
  @session_with "SELECT s.public_id FROM share_links l JOIN sessions s ON s.id = l.session_id WHERE l.token_hash = $1"

  @doc """
  A new link (its token's hash) for the session `public_id`, made by `by` (the old one stops working); `false` if
  there's no such session. One per session (its primary key): replaced, or made; made by another at the same moment,
  replaced after all.
  """
  @spec replace(String.t(), String.t(), String.t() | nil, DateTime.t()) :: boolean()
  def replace(public_id, token_hash, by, now \\ DateTime.utc_now()) do
    Database.transaction(fn ->
      case SessionRows.key_of_public(public_id) do
        nil -> false
        key -> replace_link([key, token_hash, by, SessionRows.stored(now)])
      end
    end)
  end

  defp replace_link(params) do
    AccountRows.count(@replace, params) > 0 or AccountRows.count(@insert, params) > 0 or
      AccountRows.count(@replace, params) > 0
  end

  @doc "Turns the session's link off; `false` if it had none (or there is no such session)."
  @spec remove(String.t()) :: boolean()
  def remove(public_id) do
    Database.transaction(fn ->
      case SessionRows.key_of_public(public_id) do
        nil -> false
        key -> AccountRows.count("DELETE FROM share_links WHERE session_id = $1", [key]) > 0
      end
    end)
  end

  @doc "The session's link, if it has one."
  @spec of(String.t()) :: ShareLinkInfo.t() | nil
  def of(public_id) do
    Database.transaction(fn ->
      case Database.rows(@of, [public_id]) do
        [[by, at]] -> %ShareLinkInfo{created_by: by, created_at: SessionRows.utc(at)}
        [] -> nil
      end
    end)
  end

  @doc "The public ID of the session whose link has `token_hash`; `nil`: no such link (any more)."
  @spec session_with(String.t()) :: String.t() | nil
  def session_with(token_hash) do
    Database.transaction(fn ->
      case Database.rows(@session_with, [token_hash]) do
        [[id]] -> id
        [] -> nil
      end
    end)
  end
end
