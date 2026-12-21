defmodule Randogeddon.Tracker.Web.Cookies do
  @moduledoc """
  The tracker's cookies as the Kotlin tracker writes and reads them (Ktor's `Cookie`, `renderSetCookieHeader` and
  `RequestCookies`, LoginRoutes.kt and CrossSite.kt):

    * the login cookie (`randogeddon_session`; `__Host-randogeddon_session` where it is Secure): HttpOnly,
      SameSite=Strict, `Path=/`, for as long as the login lasts;
    * the `state` of a login through the provider (`randogeddon_oidc`, 10 minutes, SameSite=Lax);
    * why a login through the provider didn't work (`randogeddon_login_problem`, a minute, readable by the page);
    * the language the web app keeps (`ap-language`, the page's own).

  A value is written URI-encoded as Ktor's default encoding does it (letters and digits as they are, a space as `+`,
  everything else as `%XX`), every header with Ktor's `$x-enc=URI_ENCODING` at its end, and read back decoded, so a
  browser's cookie the Kotlin tracker set is read the same here.
  """

  import Plug.Conn

  @session "randogeddon_session"
  @oidc "randogeddon_oidc"
  @login_problem "randogeddon_login_problem"
  @language "ap-language"

  @doc "The login cookie's name over plain HTTP (a local demo; everywhere before 0.23.5)."
  @spec session() :: String.t()
  def session, do: @session

  @doc "The login cookie's name where it is Secure."
  @spec secure_session() :: String.t()
  def secure_session, do: "__Host-" <> @session

  @doc "The provider login's `state` cookie, before `name/2`."
  @spec oidc() :: String.t()
  def oidc, do: @oidc

  @doc "The login problem's cookie, before `name/2`."
  @spec login_problem() :: String.t()
  def login_problem, do: @login_problem

  @doc "The cookie the web app keeps its language in."
  @spec language() :: String.t()
  def language, do: @language

  @doc """
  `name` with the `__Host-` prefix where the cookie is Secure (a browser then takes it only over HTTPS, from this host,
  for `Path=/`, without a `Domain`); the plain name over plain HTTP (a local demo).
  """
  @spec name(String.t(), boolean()) :: String.t()
  def name(name, true), do: "__Host-" <> name
  def name(name, false), do: name

  @doc "The login cookie's name: `__Host-randogeddon_session` where it is Secure, `randogeddon_session` otherwise."
  @spec session_name(boolean()) :: String.t()
  def session_name(secure), do: name(@session, secure)

  @doc """
  The login cookie with `value` (empty: forgotten) for `max_age` seconds: HttpOnly, SameSite=Strict, `Path=/`, Secure
  unless switched off for a local demo.
  """
  @spec session_header(String.t(), non_neg_integer(), boolean()) :: String.t()
  def session_header(value, max_age, secure) do
    attributes = [max_age: max_age, path: "/", secure: secure, http_only: true, same_site: "Strict"]
    render(session_name(secure), value, attributes)
  end

  @doc "The login cookie of before 0.23.5 (without the prefix), forgotten: it is no login any more."
  @spec old_session_cleared() :: String.t()
  def old_session_cleared do
    render(@session, "", max_age: 0, path: "/", secure: true, http_only: true, same_site: "Strict")
  end

  @doc """
  The provider login's `state` for its callback: with the prefix on every path (which the prefix requires), without it
  (a local demo) only on the provider's two paths; SameSite=Lax, as the provider's redirect back is a top-level
  navigation from another site.
  """
  @spec oidc_header(String.t(), non_neg_integer(), boolean()) :: String.t()
  def oidc_header(value, max_age, secure) do
    path = if secure, do: "/", else: "/api/login/oidc"
    render(name(@oidc, secure), value, max_age: max_age, path: path, secure: secure, http_only: true, same_site: "Lax")
  end

  @doc """
  Why a login through the provider didn't work, for the login form (it reads it at `#/login-problem` and takes it
  away): a minute, readable by the page's script, SameSite=Lax.
  """
  @spec problem_header(String.t(), boolean()) :: String.t()
  def problem_header(text, secure) do
    attributes = [max_age: 60, path: "/", secure: secure, http_only: false, same_site: "Lax"]
    render(name(@login_problem, secure), text, attributes)
  end

  @doc """
  A `Set-Cookie` value as Ktor renders one: `name=value`, `Max-Age`, `Path`, `Secure`, `HttpOnly`, `SameSite`, then
  `$x-enc=URI_ENCODING`; the value URI-encoded (`encode/1`).
  """
  @spec render(String.t(), String.t(), keyword()) :: String.t()
  def render(name, value, attributes) do
    [
      name <> "=" <> encode(value),
      attribute("Max-Age", attributes[:max_age]),
      attribute("Path", attributes[:path]),
      if(attributes[:secure], do: "Secure"),
      if(attributes[:http_only], do: "HttpOnly"),
      attribute("SameSite", attributes[:same_site]),
      "$x-enc=URI_ENCODING"
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join("; ")
  end

  defp attribute(_name, nil), do: nil
  defp attribute(name, value), do: "#{name}=#{value}"

  @doc "Adds the cookie `header` (`render/3`) to `conn`'s answer, beside the others it sets."
  @spec put(Plug.Conn.t(), String.t()) :: Plug.Conn.t()
  def put(conn, header), do: prepend_resp_headers(conn, [{"set-cookie", header}])

  @doc "`value` URI-encoded as Ktor writes a cookie's value: letters and digits as they are, a space as `+`, else %XX."
  @spec encode(String.t()) :: String.t()
  def encode(value) do
    for <<byte <- value>>, into: "", do: encode_byte(byte)
  end

  defp encode_byte(byte) when byte in ?a..?z or byte in ?A..?Z or byte in ?0..?9, do: <<byte>>
  defp encode_byte(?\s), do: "+"
  defp encode_byte(byte), do: "%" <> Base.encode16(<<byte>>)

  @doc """
  The cookies the request carries, by name (Ktor's `parseClientCookiesHeader`): the last of a name counts, names
  starting with `$` are left out, a value's quotes taken away and its URI encoding undone (`+` is a space; a value
  that can't be decoded is taken as it is).
  """
  @spec all(Plug.Conn.t()) :: %{optional(String.t()) => String.t()}
  def all(conn) do
    conn
    |> get_req_header("cookie")
    |> Enum.flat_map(&String.split(&1, ";"))
    |> Enum.flat_map(&pair/1)
    |> Map.new()
  end

  @doc "The request's cookie `name`, decoded; `nil` without one."
  @spec get(Plug.Conn.t(), String.t()) :: String.t() | nil
  def get(conn, name), do: Map.get(all(conn), name)

  defp pair(part) do
    {name, value} =
      case String.split(part, "=", parts: 2) do
        [name, value] -> {String.trim(name), String.trim(value)}
        [name] -> {String.trim(name), ""}
      end

    if name == "" or String.starts_with?(name, "$"), do: [], else: [{name, decode(unquoted(value))}]
  end

  defp unquoted(value) do
    if String.length(value) >= 2 and String.starts_with?(value, "\"") and String.ends_with?(value, "\""),
      do: String.slice(value, 1..-2//1),
      else: value
  end

  defp decode(value) do
    URI.decode(String.replace(value, "+", " "))
  rescue
    ArgumentError -> value
  end
end
