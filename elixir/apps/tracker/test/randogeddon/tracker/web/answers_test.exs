defmodule Randogeddon.Tracker.Web.AnswersTest do
  # A download's name as Ktor writes a header's value: in quotes only where a character would end it, those escaped
  use ExUnit.Case, async: true

  import Plug.Conn, only: [get_resp_header: 2]
  import Plug.Test, only: [conn: 2]

  alias Randogeddon.Tracker.Web.Answers

  defp named(name) do
    ["attachment; filename=" <> value] =
      :get |> conn("/") |> Answers.attachment(name) |> get_resp_header("content-disposition")

    value
  end

  test "a name is quoted only where it has to be" do
    assert named("AP_1_P1_Alice-SM.apsm") == "AP_1_P1_Alice-SM.apsm"
    assert named("AP 1 (2).zip") == ~s|"AP 1 (2).zip"|
    assert named("") == ~s("")
  end

  test "nothing in a name ends it or its header" do
    assert named(~S(a"b\c)) == ~S("a\"b\\c")
    assert named("a\r\nb\tc") == ~S("a\r\nb\tc")
  end
end
