defmodule Randogeddon.Tracker.Web.CookiesTest do
  # LoginProblemTest.kt, LoginReturnTest.kt: the login problem's cookie, where a provider's login goes back to; and the
  # cookies as Ktor writes and reads them
  use ExUnit.Case, async: true

  import Plug.Conn, only: [put_req_header: 3]
  import Plug.Test

  alias Randogeddon.Tracker.Web.Cookies
  alias Randogeddon.Tracker.Web.LoginRoutes

  @public_url "https://tracker.example"

  defp attributes(header), do: header |> String.split(";") |> tl() |> Enum.map(&String.trim/1)

  test "a login problem reaches the page in a short cookie it can read, as one encoded value" do
    text = "Authentik can't be reached: 1+1 ä; ok"
    header = Cookies.problem_header(text, true)
    [_before, rest] = String.split(header, "randogeddon_login_problem=", parts: 2)
    value = rest |> String.split(";") |> hd()
    # Nothing in it ends the value or starts another attribute; the page decodes it the same way (+ is a space)
    assert Regex.match?(~r/\A[A-Za-z0-9%+._~*'()!-]+\z/, value), value
    assert value |> String.replace("+", " ") |> URI.decode() == text
    attributes = attributes(header)
    assert Enum.all?(["Max-Age=60", "Path=/", "Secure", "SameSite=Lax"], &(&1 in attributes)), header
    # The page's script reads it
    refute Enum.any?(attributes, &(String.downcase(&1) == "httponly")), header
    # Only this host sets it where it is Secure; over plain HTTP (a local demo) the prefix can't be used
    assert String.starts_with?(header, "__Host-randogeddon_login_problem="), header
    refute Enum.any?(attributes, &String.starts_with?(String.downcase(&1), "domain")), header
    assert String.starts_with?(Cookies.problem_header(text, false), "randogeddon_login_problem=")
  end

  test "the browser goes back to the app's sessions, or to its login's problem" do
    assert LoginRoutes.login_return_url(@public_url, false) == "#{@public_url}/#/"
    assert LoginRoutes.login_return_url(@public_url, true) == "#{@public_url}/#/login-problem"
  end

  test "the login cookie: HttpOnly, SameSite=Strict, for every path, Secure with the prefix" do
    expected =
      "__Host-randogeddon_session=abc%2D%5F1; Max-Age=2592000; Path=/; Secure; HttpOnly; SameSite=Strict; " <>
        "$x-enc=URI_ENCODING"

    assert Cookies.session_header("abc-_1", 2_592_000, true) == expected

    assert Cookies.session_header("", 0, false) ==
             "randogeddon_session=; Max-Age=0; Path=/; HttpOnly; SameSite=Strict; $x-enc=URI_ENCODING"

    # The provider's state: on its two paths only without the prefix
    assert Cookies.oidc_header("s", 600, false) =~ "Path=/api/login/oidc;"
    secure = Cookies.oidc_header("s", 600, true)
    assert String.starts_with?(secure, "__Host-randogeddon_oidc=s; Max-Age=600; Path=/; Secure; HttpOnly;"), secure
  end

  test "a request's cookies are read decoded, the last of a name counting, the `$` ones left out" do
    conn =
      conn(:get, "/")
      |> put_req_header("cookie", ~s(a=1; __Host-randogeddon_session=abc%2D%5F1; $Version=1; a="2"; b=x+y; c))

    assert Cookies.all(conn) == %{"a" => "2", "__Host-randogeddon_session" => "abc-_1", "b" => "x y", "c" => ""}
    assert Cookies.get(conn, Cookies.secure_session()) == "abc-_1"
    assert Cookies.get(conn, "missing") == nil
    # One that isn't encoded is taken as it is
    assert Cookies.get(put_req_header(conn(:get, "/"), "cookie", "a=%zz"), "a") == "%zz"
  end

  test "a value encoded and read back is the same" do
    for value <- ["", "plain", "with space", "ä+%;=", "abc-_xyz"] do
      header = Cookies.render("n", value, [])
      [pair | _rest] = String.split(header, ";")
      conn = put_req_header(conn(:get, "/"), "cookie", pair)
      assert Cookies.get(conn, "n") == value
    end
  end
end
