defmodule Randogeddon.Tracker.Web.RefusalsTest do
  # RefusalsTest.kt: a refusal is worded in the request's language with its code and values; ApiCallTest.kt's parts of
  # this step: an account's problem is answered, not failed; wrong codes and passwords count per account
  use ExUnit.Case, async: true

  import Plug.Conn, only: [put_req_header: 3]
  import Plug.Test

  alias Randogeddon.Core.Models.ApiError
  alias Randogeddon.Tracker.Accounts.AccountProblemError
  alias Randogeddon.Tracker.Accounts.LoginAttempts
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Web.AccountRoutes
  alias Randogeddon.Tracker.Web.ProblemTexts
  alias Randogeddon.Tracker.Web.Refusals

  defp answer(headers) do
    conn = Enum.reduce(headers, conn(:get, "/taken"), fn {name, value}, conn -> put_req_header(conn, name, value) end)
    refused = Refusals.refuse(conn, 409, Refusal.of(:name_taken, name: "Ada"))
    assert refused.status == 409
    assert refused.halted
    {:ok, error} = ApiError.from_json(refused.resp_body)
    error
  end

  test "a refusal is worded in the request's language and carries its code and values" do
    english = answer([])
    assert english.message == "The name Ada is taken"
    assert english.code == "NAME_TAKEN"
    assert english.args == %{"name" => "Ada"}
    # The app's cookie first, then the browser's languages
    assert answer([{"cookie", "ap-language=de"}]).message == "Der Name Ada ist vergeben"
    assert answer([{"accept-language", "de-AT,de;q=0.9,en;q=0.8"}]).message == "Der Name Ada ist vergeben"
    assert answer([{"cookie", "ap-language=en"}, {"accept-language", "de"}]).message == "The name Ada is taken"
    assert answer([{"accept-language", "fr"}]).message == "The name Ada is taken"
    # By their quality, not their order
    assert answer([{"accept-language", "fr, en;q=0.5, de;q=0.8"}]).message == "Der Name Ada ist vergeben"
  end

  test "an account's problem is answered with its status and refusal, not failed" do
    conn = conn(:get, "/api/admin/users/x/block")
    answered = Refusals.api_call(conn, fn -> AccountProblemError.raise!(404, :no_account) end)
    assert answered.status == 404
    assert {:ok, %ApiError{code: "NO_ACCOUNT", message: "No such account"}} = ApiError.from_json(answered.resp_body)
    # Anything else still fails
    assert_raise RuntimeError, fn -> Refusals.api_call(conn, fn -> raise "broken" end) end
  end

  test "the texts with values, a reason and the parts of a session" do
    assert ProblemTexts.text("en", Refusal.of(:account_suspended)) == "An Administrator has suspended your account."

    assert ProblemTexts.text("de", Refusal.of(:account_timed_out, until: "1.12.2026", reason: "Spam")) ==
             "Ein Administrator hat dein Konto bis 1.12.2026 gesperrt. Grund: Spam"

    assert ProblemTexts.text("en", Refusal.of(:only_roles, roles: "player,support,manager")) ==
             "Only the session's Player or Support or Session-Manager can do this"

    assert ProblemTexts.text("de", Refusal.of(:only_roles, roles: "watcher")) == "Das können nur Zuschauer der Session"
    # A value that is missing is empty; a problem without words is its code
    assert ProblemTexts.text("en", Refusal.of(:name_taken)) == "The name  is taken"
    assert ProblemTexts.text("en", Refusal.of(:some_later_problem)) == "SOME_LATER_PROBLEM"

    assert ProblemTexts.text("de", Refusal.of(:gateway_too_old, gateway: "0.24.5", tracker: "0.26.23")) ==
             "Das Gateway (0.24.5) kann das noch nicht: es ist älter als der Tracker (0.26.23). " <>
               "Das Image des Gateways in der Version des Trackers bereitstellen."

    # The cheat a refusal names, in words
    assert ProblemTexts.text("en", Refusal.of(:support_cant, action: "RELEASE")) ==
             "Support can give items, check locations and give hints, but not: Release"

    assert ProblemTexts.text("de", Refusal.of(:cheat_picks_action, action: "KEY_HINT")) ==
             "Mehrere auf einmal nur für Items und Orte, nicht: Hinweis auf seinen Schlüssel"

    assert ProblemTexts.text("de", Refusal.of(:no_session, id: "brave-otter")) == "Keine Session brave-otter"
    # A value is taken as it is, and the placeholders the text itself names stay
    placeholder = Refusal.of(:yaml_name_placeholder, file: "a.yaml", name: "P{file}")

    for language <- ["en", "de"], part <- ["a.yaml: ", "P{file}", "{player}", "{number}", "%number%"] do
      assert ProblemTexts.text(language, placeholder) =~ part
    end
  end

  test "every problem worded in English is in German too" do
    for problem <- ProblemTexts.worded() do
      german = ProblemTexts.text("de", Refusal.of(problem))
      assert german != problem |> Atom.to_string() |> String.upcase(), inspect(problem)
    end
  end

  test "wrong codes and wrong passwords count per account, and a blocked account is refused before it is checked" do
    attempts = start_supervised!({LoginAttempts, name: nil}, id: :codes)
    keys = [LoginAttempts.code("id-1")]
    try_wrong = fn -> assert_raise(AccountProblemError, fn -> wrong_code(attempts, keys) end) end

    # Another refusal (an Administrator can't turn it off) isn't a wrong code
    assert_raise AccountProblemError, fn ->
      AccountRoutes.counted_try(attempts, keys, :wrong_code, fn ->
        AccountProblemError.raise!(403, :administrators_need_two_factor)
      end)
    end

    for _try <- 1..LoginAttempts.max(), do: assert(try_wrong.().refusal.problem == :wrong_code)
    blocked = try_wrong.()
    assert {blocked.status, blocked.refusal.problem} == {429, :too_many_attempts}
    assert checked() == LoginAttempts.max()
    # The login's code step counts under the same key
    assert LoginAttempts.blocked?(attempts, LoginAttempts.code("id-1"))
    # A right one goes through while not blocked
    fresh = start_supervised!({LoginAttempts, name: nil}, id: :fresh)
    assert AccountRoutes.counted_try(fresh, keys, :wrong_code, fn -> "codes" end) == "codes"

    # Wrong passwords at a password change count under the account, as the login's do by name and by address
    passwords = start_supervised!({LoginAttempts, name: nil}, id: :passwords)

    for _try <- 1..div(LoginAttempts.max(), 2) do
      :ok = LoginAttempts.failed(passwords, LoginAttempts.password("bob"))
      :ok = LoginAttempts.failed(passwords, LoginAttempts.account_password("id-1"))
      :ok = LoginAttempts.failed(passwords, LoginAttempts.password("bob@example.org"))
      :ok = LoginAttempts.failed(passwords, LoginAttempts.account_password("id-1"))
    end

    refute LoginAttempts.blocked?(passwords, LoginAttempts.password("bob"))
    assert LoginAttempts.blocked?(passwords, LoginAttempts.account_password("id-1"))

    change =
      assert_raise AccountProblemError, fn ->
        AccountRoutes.counted_try(passwords, [LoginAttempts.account_password("id-1")], :wrong_password, fn -> "x" end)
      end

    assert change.status == 429
  end

  # A wrong code, checked (the test is told)
  defp wrong_code(attempts, keys) do
    me = self()

    AccountRoutes.counted_try(attempts, keys, :wrong_code, fn ->
      send(me, :checked)
      AccountProblemError.raise!(403, :wrong_code)
    end)
  end

  defp checked(count \\ 0) do
    receive do
      :checked -> checked(count + 1)
    after
      0 -> count
    end
  end
end
