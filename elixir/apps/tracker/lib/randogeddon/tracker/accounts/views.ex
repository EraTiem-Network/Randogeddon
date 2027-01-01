defmodule Randogeddon.Tracker.Accounts.Views do
  @moduledoc """
  What the accounts' services answer with; times in milliseconds since 1970, as the API gives them. The routes write
  them as JSON with the API's names (`pendingEmail` for `pending_email`).
  """

  defmodule AccountView do
    @moduledoc """
    `GET /api/account`: the logged-in user's own account, for the settings page; `avatar` by its hash, and whether they
    can upload one (`avatar_upload`: `on`, `off`, `blocked`).
    """

    @enforce_keys [:id, :name]
    defstruct [
      :id,
      :name,
      email: nil,
      pending_email: nil,
      auto_delete: "never",
      deletes_at: nil,
      administrator: false,
      two_factor: false,
      recovery_codes_left: 0,
      single_sign_on: nil,
      single_sign_on_account: nil,
      language: nil,
      theme: nil,
      theme_mode: nil,
      font: nil,
      font_scope: "auto",
      avatar: nil,
      avatar_upload: "off"
    ]

    @type t :: %__MODULE__{
            id: String.t(),
            name: String.t(),
            email: String.t() | nil,
            pending_email: String.t() | nil,
            auto_delete: String.t(),
            deletes_at: integer() | nil,
            administrator: boolean(),
            two_factor: boolean(),
            recovery_codes_left: non_neg_integer(),
            single_sign_on: String.t() | nil,
            single_sign_on_account: String.t() | nil,
            language: String.t() | nil,
            theme: String.t() | nil,
            theme_mode: String.t() | nil,
            font: String.t() | nil,
            font_scope: String.t(),
            avatar: String.t() | nil,
            avatar_upload: String.t()
          }
  end

  defmodule AccountBlock do
    @moduledoc "An account an Administrator keeps out: since when, until when, why, by whom."

    @enforce_keys [:since]
    defstruct [:since, until: nil, reason: nil, by: nil]

    @type t :: %__MODULE__{since: integer(), until: integer() | nil, reason: String.t() | nil, by: String.t() | nil}
  end

  defmodule AdminUser do
    @moduledoc """
    `GET /api/admin/users`: one account as the admin panel lists it (`AdminUser`); `avatar` by its hash, `avatar_block`
    if an Administrator keeps it from uploading one.
    """

    @enforce_keys [:id]
    defstruct [
      :id,
      name: nil,
      email: nil,
      state: "active",
      administrator: false,
      sessions: [],
      created_at: 0,
      invitation_expires_at: nil,
      block: nil,
      session_limit: nil,
      sessions_running: 0,
      auto_delete: "never",
      deletes_at: nil,
      password: false,
      single_sign_on: false,
      provider: nil,
      email_verified: nil,
      two_factor: false,
      language: nil,
      avatar: nil,
      avatar_block: nil
    ]

    @type t :: %__MODULE__{
            id: String.t(),
            name: String.t() | nil,
            email: String.t() | nil,
            state: String.t(),
            administrator: boolean(),
            sessions: [String.t()],
            created_at: integer(),
            invitation_expires_at: integer() | nil,
            block: Randogeddon.Tracker.Accounts.Views.AccountBlock.t() | nil,
            session_limit: integer() | nil,
            sessions_running: non_neg_integer(),
            auto_delete: String.t(),
            deletes_at: integer() | nil,
            password: boolean(),
            single_sign_on: boolean(),
            provider: String.t() | nil,
            email_verified: boolean() | nil,
            two_factor: boolean(),
            language: String.t() | nil,
            avatar: String.t() | nil,
            avatar_block: %{since: integer(), by: String.t()} | nil
          }
  end

  defmodule InvitationInfo do
    @moduledoc """
    What the sign-up page shows of an invitation link: `sessions`, the ones being put together it asks them to take
    part in; `code` why it doesn't work, `problem` the words for it (the routes fill them in, in the request's language).
    """

    alias Randogeddon.Core.Stores.SessionDrafts

    @enforce_keys [:valid]
    defstruct [:valid, email: nil, suggested_name: nil, sessions: [], problem: nil, code: nil]

    @type t :: %__MODULE__{
            valid: boolean(),
            email: String.t() | nil,
            suggested_name: String.t() | nil,
            sessions: [SessionDrafts.asked()],
            problem: String.t() | nil,
            code: atom() | nil
          }
  end

  defmodule TotpSetup do
    @moduledoc "A new TOTP secret: for typing in, the link to scan, and its QR code (`TotpSetup`)."

    @enforce_keys [:secret, :uri, :svg]
    defstruct [:secret, :uri, :svg, rows: []]

    @type t :: %__MODULE__{secret: String.t(), uri: String.t(), svg: String.t(), rows: [String.t()]}
  end

  defmodule BridgeKey do
    @moduledoc "A new key of Randogeddon Bridge, shown once, and when it expires (`BridgeKey`)."

    @enforce_keys [:key, :expires_at]
    defstruct [:key, :expires_at]

    @type t :: %__MODULE__{key: String.t(), expires_at: integer()}
  end

  defmodule BridgeKeyView do
    @moduledoc "One of a user's bridge keys, by `id` (the start of its hash)."

    @enforce_keys [:id, :created_at, :expires_at]
    defstruct [:id, :created_at, :expires_at, last_used_at: nil]

    @type t :: %__MODULE__{id: String.t(), created_at: integer(), expires_at: integer(), last_used_at: integer() | nil}
  end

  defmodule ResetView do
    @moduledoc "What a password reset link shows: whose password it sets."

    @enforce_keys [:name]
    defstruct [:name]

    @type t :: %__MODULE__{name: String.t()}
  end

  @doc "`at` in milliseconds since 1970; `nil` stays."
  @spec millis(DateTime.t() | nil) :: integer() | nil
  def millis(nil), do: nil
  def millis(%DateTime{} = at), do: DateTime.to_unix(at, :millisecond)
end
