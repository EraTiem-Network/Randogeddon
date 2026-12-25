defmodule Randogeddon.Tracker.Web.Requests do
  @moduledoc """
  The bodies the login, account, password reset, admin user and session people routes take, and the choice of a slot's
  logic, read as `ApiJson` reads shared's models (Login.kt, Accounts.kt, Users.kt, SessionPeople.kt, Summary.kt's
  `AvailableByChoice`): unknown keys ignored, a nullable property
  missing or `null` is `nil`, one with a default takes it when missing, and the types strictly (no `null` for what
  isn't nullable, an enum only by one of its names). Each gives a map with the properties by their names here
  (`auto_delete` for `autoDelete`).
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Tracker.Accounts.AccountService
  alias Randogeddon.Tracker.Accounts.AutoDelete
  alias Randogeddon.Tracker.Accounts.Preferences
  alias Randogeddon.Tracker.Sessions.SessionPeople

  @type object :: ApiJson.object()
  @type result :: {:ok, %{optional(atom()) => term()}} | {:error, String.t()}

  # How a property is read: a string it can't be without, a nullable string, a nullable Int, an enum by its names
  # (`:required`, a default when missing, or nullable)
  @type kind ::
          :string
          | :optional_string
          | :optional_int
          | {:enum, [String.t()], :required | String.t()}
          | {:optional_enum, [String.t()]}

  @doc "`POST /api/login` (shared `LoginRequest`)."
  @spec login(object()) :: result()
  def login(object), do: fields(object, username: {"username", :string}, password: {"password", :string})

  @doc "`POST /api/login/code` and the account's two-factor steps (shared `CodeRequest`)."
  @spec code(object()) :: result()
  def code(object), do: fields(object, code: {"code", :string}, pending: {"pending", :optional_string})

  @doc "`POST /api/login/setup` (shared `PendingRequest`)."
  @spec pending(object()) :: result()
  def pending(object), do: fields(object, pending: {"pending", :string})

  @doc "`POST /api/login/link` (shared `LinkLoginRequest`), `POST /api/email/confirm` (shared `TokenRequest`)."
  @spec token(object()) :: result()
  def token(object), do: fields(object, token: {"token", :string})

  @doc "`POST /api/signup` (shared `SignupRequest`)."
  @spec signup(object()) :: result()
  def signup(object) do
    fields(object,
      token: {"token", :string},
      name: {"name", :string},
      password: {"password", :string},
      auto_delete: {"autoDelete", {:enum, AutoDelete.codes(), "never"}}
    )
  end

  @doc "A new address (shared `EmailRequest`)."
  @spec email(object()) :: result()
  def email(object), do: fields(object, email: {"email", :string})

  @doc "`PUT /api/account/name` (shared `NameRequest`)."
  @spec name(object()) :: result()
  def name(object), do: fields(object, name: {"name", :string})

  @doc "`PUT /api/account/password` (shared `PasswordChangeRequest`)."
  @spec password_change(object()) :: result()
  def password_change(object), do: fields(object, current: {"current", :string}, password: {"password", :string})

  @doc "`PUT /api/account/language` (shared `LanguageRequest`): `nil` follows the browser."
  @spec language(object()) :: result()
  def language(object), do: fields(object, language: {"language", {:optional_enum, Preferences.languages()}})

  @doc "`PUT /api/account/theme` (shared `ThemeRequest`)."
  @spec theme(object()) :: result()
  def theme(object) do
    fields(object,
      theme: {"theme", {:optional_enum, Preferences.themes()}},
      mode: {"mode", {:optional_enum, Preferences.theme_modes()}}
    )
  end

  @doc "`PUT /api/account/time-zone` (shared `TimeZoneRequest`)."
  @spec time_zone(object()) :: result()
  def time_zone(object), do: fields(object, zone: {"zone", :string})

  @doc "`PUT /api/account/font` (shared `FontRequest`)."
  @spec font(object()) :: result()
  def font(object) do
    fields(object,
      font: {"font", :optional_string},
      scope: {"scope", {:enum, Preferences.font_scopes(), "auto"}}
    )
  end

  @doc "`PUT /api/account/auto-delete` (shared `AutoDeleteRequest`)."
  @spec auto_delete(object()) :: result()
  def auto_delete(object), do: fields(object, auto_delete: {"autoDelete", {:enum, AutoDelete.codes(), :required}})

  @doc "`POST /api/login/forgot` (shared `ForgotRequest`)."
  @spec forgot(object()) :: result()
  def forgot(object), do: fields(object, account: {"account", :string})

  @doc "`POST /api/login/forgot/send` (shared `ForgotSendRequest`)."
  @spec forgot_send(object()) :: result()
  def forgot_send(object), do: fields(object, account: {"account", :string}, email: {"email", :string})

  @doc "`POST /api/login/reset` (shared `ResetRequest`)."
  @spec reset(object()) :: result()
  def reset(object), do: fields(object, token: {"token", :string}, password: {"password", :string})

  @doc "`POST /api/admin/users` (shared `InviteRequest`)."
  @spec invite(object()) :: result()
  def invite(object), do: fields(object, email: {"email", :string}, suggested_name: {"suggestedName", :optional_string})

  @doc "`PUT /api/admin/users/{user}/session-limit` (shared `SessionLimitRequest`): `nil` is the default again."
  @spec session_limit(object()) :: result()
  def session_limit(object), do: fields(object, limit: {"limit", :optional_int})

  @doc "`POST /api/admin/users/{user}/block` and `.../delete` (shared `AccountActionRequest`)."
  @spec account_action(object()) :: result()
  def account_action(object) do
    fields(object,
      time_out: {"timeOut", {:optional_enum, AccountService.time_out_codes()}},
      reason: {"reason", :optional_string}
    )
  end

  @doc "`POST /api/sessions/{id}/people` (shared `AddPersonRequest`): a role by its code, an account or an address."
  @spec add_person(object()) :: result()
  def add_person(object) do
    fields(object,
      role: {"role", {:enum, SessionPeople.roles(), :required}},
      user_id: {"userId", :optional_string},
      email: {"email", :optional_string},
      suggested_name: {"suggestedName", :optional_string}
    )
  end

  @doc "`PUT /api/sessions/{id}/people/{user}` (shared `RoleRequest`)."
  @spec role(object()) :: result()
  def role(object), do: fields(object, role: {"role", {:enum, SessionPeople.roles(), :required}})

  @doc "`POST /api/sessions/{id}/watchers` (shared `WatcherRequest`): an account or an address."
  @spec watcher(object()) :: result()
  def watcher(object) do
    fields(object,
      user_id: {"userId", :optional_string},
      email: {"email", :optional_string},
      suggested_name: {"suggestedName", :optional_string}
    )
  end

  @doc "`PUT /api/sessions/{id}/player/{slot}/available-by` (shared `AvailableByChoice`): `PACK` or `OURS`."
  @spec available_by(object()) :: result()
  def available_by(object), do: fields(object, by: {"by", {:enum, ["PACK", "OURS"], :required}})

  @doc "The properties `spec` names (name here => {its JSON name, how it is read}) of `object`."
  @spec fields(object(), keyword({String.t(), kind()})) :: result()
  def fields(object, spec) do
    Enum.reduce_while(spec, {:ok, %{}}, fn {name, {key, kind}}, {:ok, read} ->
      case field(object, key, kind) do
        {:ok, value} -> {:cont, {:ok, Map.put(read, name, value)}}
        {:error, why} -> {:halt, {:error, why}}
      end
    end)
  end

  defp field(object, key, :string), do: ApiJson.required_string(object, key)
  defp field(object, key, :optional_string), do: ApiJson.optional_string(object, key)
  defp field(object, key, :optional_int), do: ApiJson.optional_integer(object, key)

  defp field(object, key, {:enum, names, default}) do
    with {:ok, value} <- ApiJson.string(object, key, default), do: one_of(value, names, key)
  end

  defp field(object, key, {:optional_enum, names}) do
    case ApiJson.optional_string(object, key) do
      {:ok, nil} -> {:ok, nil}
      {:ok, value} -> one_of(value, names, key)
      error -> error
    end
  end

  defp one_of(value, names, key), do: if(value in names, do: {:ok, value}, else: {:error, "#{key}: not one of them"})
end
