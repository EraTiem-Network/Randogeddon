defmodule Randogeddon.Tracker.Web.Requests do
  @moduledoc """
  The bodies the login, account, password reset, admin user and session people routes take, and the choice of a slot's
  logic, read by `ApiJson`: unknown keys ignored, a nullable property missing or `null` is `nil`, one with a default
  takes it when missing, and the types strictly (no `null` for what isn't nullable, an enum only by one of its names).
  Each gives a map with the properties by their names here (`auto_delete` for `autoDelete`).
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Tracker.Accounts.AccountService
  alias Randogeddon.Tracker.Accounts.AutoDelete
  alias Randogeddon.Tracker.Accounts.Preferences
  alias Randogeddon.Tracker.Sessions.SessionPeople

  @type object :: ApiJson.object()
  @type result :: {:ok, %{optional(atom()) => term()}} | {:error, String.t()}

  # How a property is read: a string it can't be without, strings (none when missing), a nullable string, an Int, a
  # nullable one, an enum by its names (`:required`, a default when missing, or nullable)
  @type kind ::
          :string
          | :strings
          | :optional_string
          | :int
          | :optional_int
          | {:enum, [String.t()], :required | String.t()}
          | {:optional_enum, [String.t()]}

  @doc "`POST /api/login`."
  @spec login(object()) :: result()
  def login(object), do: fields(object, username: {"username", :string}, password: {"password", :string})

  @doc "`POST /api/login/code` and the account's two-factor steps."
  @spec code(object()) :: result()
  def code(object), do: fields(object, code: {"code", :string}, pending: {"pending", :optional_string})

  @doc "`POST /api/login/setup`."
  @spec pending(object()) :: result()
  def pending(object), do: fields(object, pending: {"pending", :string})

  @doc "`POST /api/login/link`, `POST /api/email/confirm`."
  @spec token(object()) :: result()
  def token(object), do: fields(object, token: {"token", :string})

  @doc "`POST /api/signup`."
  @spec signup(object()) :: result()
  def signup(object) do
    fields(object,
      token: {"token", :string},
      name: {"name", :string},
      password: {"password", :string},
      auto_delete: {"autoDelete", {:enum, AutoDelete.codes(), "never"}},
      sessions: {"sessions", :strings}
    )
  end

  @doc "A new address."
  @spec email(object()) :: result()
  def email(object), do: fields(object, email: {"email", :string})

  @doc "`PUT /api/account/name`."
  @spec name(object()) :: result()
  def name(object), do: fields(object, name: {"name", :string})

  @doc "`PUT /api/account/password`."
  @spec password_change(object()) :: result()
  def password_change(object), do: fields(object, current: {"current", :string}, password: {"password", :string})

  @doc "`PUT /api/account/language`: `nil` follows the browser."
  @spec language(object()) :: result()
  def language(object), do: fields(object, language: {"language", {:optional_enum, Preferences.languages()}})

  @doc "`PUT /api/account/theme`."
  @spec theme(object()) :: result()
  def theme(object) do
    fields(object,
      theme: {"theme", {:optional_enum, Preferences.themes()}},
      mode: {"mode", {:optional_enum, Preferences.theme_modes()}}
    )
  end

  @doc "`PUT /api/account/time-zone`."
  @spec time_zone(object()) :: result()
  def time_zone(object), do: fields(object, zone: {"zone", :string})

  @doc "`PUT /api/account/font`."
  @spec font(object()) :: result()
  def font(object) do
    fields(object,
      font: {"font", :optional_string},
      scope: {"scope", {:enum, Preferences.font_scopes(), "auto"}}
    )
  end

  @doc "`POST /api/account/avatar`: the picture."
  @spec avatar(object()) :: result()
  def avatar(object), do: fields(object, base64: {"base64", :string})

  @doc "`PUT /api/account/auto-delete`."
  @spec auto_delete(object()) :: result()
  def auto_delete(object), do: fields(object, auto_delete: {"autoDelete", {:enum, AutoDelete.codes(), :required}})

  @doc "`POST /api/login/forgot`."
  @spec forgot(object()) :: result()
  def forgot(object), do: fields(object, account: {"account", :string})

  @doc "`POST /api/login/forgot/send`."
  @spec forgot_send(object()) :: result()
  def forgot_send(object), do: fields(object, account: {"account", :string}, email: {"email", :string})

  @doc "`POST /api/login/reset`."
  @spec reset(object()) :: result()
  def reset(object), do: fields(object, token: {"token", :string}, password: {"password", :string})

  @doc "`POST /api/admin/users`."
  @spec invite(object()) :: result()
  def invite(object), do: fields(object, email: {"email", :string}, suggested_name: {"suggestedName", :optional_string})

  @doc "`PUT /api/admin/users/{user}/session-limit`: `nil` is the default again."
  @spec session_limit(object()) :: result()
  def session_limit(object), do: fields(object, limit: {"limit", :optional_int})

  @doc "`POST /api/admin/users/{user}/block` and `.../delete`."
  @spec account_action(object()) :: result()
  def account_action(object) do
    fields(object,
      time_out: {"timeOut", {:optional_enum, AccountService.time_out_codes()}},
      reason: {"reason", :optional_string}
    )
  end

  @doc "`POST /api/sessions/{id}/people`: a role by its code, an account or an address."
  @spec add_person(object()) :: result()
  def add_person(object) do
    fields(object,
      role: {"role", {:enum, SessionPeople.roles(), :required}},
      user_id: {"userId", :optional_string},
      email: {"email", :optional_string},
      suggested_name: {"suggestedName", :optional_string}
    )
  end

  @doc "`PUT /api/sessions/{id}/people/{user}`."
  @spec role(object()) :: result()
  def role(object), do: fields(object, role: {"role", {:enum, SessionPeople.roles(), :required}})

  @doc "`POST /api/sessions/{id}/watchers`: an account or an address."
  @spec watcher(object()) :: result()
  def watcher(object) do
    fields(object,
      user_id: {"userId", :optional_string},
      email: {"email", :optional_string},
      suggested_name: {"suggestedName", :optional_string}
    )
  end

  @doc "`POST /api/sessions/{id}/hints`: `item` `nil` is a locked slot's key."
  @spec own_hint(object()) :: result()
  def own_hint(object), do: fields(object, slot: {"slot", :string}, item: {"item", :optional_string})

  @doc "`PUT /api/sessions/{id}/manage/hint-picks`."
  @spec hint_picks(object()) :: result()
  def hint_picks(object), do: fields(object, count: {"count", :int})

  @doc "`PUT /api/sessions/{id}/player/{slot}/available-by`: `PACK` or `OURS`."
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
  defp field(object, key, :strings), do: ApiJson.list(object, key, [], &ApiJson.string_value/1)
  defp field(object, key, :optional_string), do: ApiJson.optional_string(object, key)
  defp field(object, key, :int), do: ApiJson.integer(object, key, :required)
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
