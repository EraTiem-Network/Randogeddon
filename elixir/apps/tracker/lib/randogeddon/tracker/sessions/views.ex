defmodule Randogeddon.Tracker.Sessions.Views do
  @moduledoc """
  What the sessions' people and share link services answer with; a role by its code (`manager`), times in milliseconds
  since 1970. The routes write them as JSON with the API's names (`Randogeddon.Tracker.Web.ViewJson`).
  """

  defmodule SessionPerson do
    @moduledoc """
    One person of a session: their account, name in it and role (a Session-Manager who plays is listed once, as
    manager), their slots (players and playing Session-Managers), whether their account is
    gone, their avatar by its hash.
    """

    @enforce_keys [:id, :name, :role]
    defstruct [:id, :name, :role, slots: [], deleted: false, avatar: nil]

    @type t :: %__MODULE__{
            id: String.t(),
            name: String.t(),
            role: String.t(),
            slots: [String.t()],
            deleted: boolean(),
            avatar: String.t() | nil
          }
  end

  defmodule SessionPeople do
    @moduledoc """
    Everyone with a part in a session; `you`: the asking user's ID, and whether they may take their own part as
    Session-Manager (`may_leave`: only an Administrator).
    """

    alias Randogeddon.Tracker.Sessions.Views.SessionPerson

    defstruct people: [], you: nil, may_leave: false

    @type t :: %__MODULE__{people: [SessionPerson.t()], you: String.t() | nil, may_leave: boolean()}
  end

  defmodule UserRef do
    @moduledoc "An account to pick (`UserRef`): its ID, its name, an invited one's address while it has none."

    @enforce_keys [:id]
    defstruct [:id, name: nil, email: nil]

    @type t :: %__MODULE__{id: String.t(), name: String.t() | nil, email: String.t() | nil}

    @doc "What a list shows: the name, else the address, else the ID."
    @spec label(t()) :: String.t()
    def label(%__MODULE__{} = ref), do: ref.name || ref.email || ref.id
  end

  defmodule ShareLinkView do
    @moduledoc """
    A session's share link: whether one is on, by whom and since when (epoch milliseconds); its `token` only in the
    answer that made it.
    """

    defstruct on: false, created_by: nil, created_at: nil, token: nil

    @type t :: %__MODULE__{
            on: boolean(),
            created_by: String.t() | nil,
            created_at: integer() | nil,
            token: String.t() | nil
          }
  end
end
