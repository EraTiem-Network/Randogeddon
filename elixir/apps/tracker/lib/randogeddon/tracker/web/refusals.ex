defmodule Randogeddon.Tracker.Web.Refusals do
  @moduledoc """
  The refusals as the API answers them (Refusals.kt): an `ApiError` worded in the request's language (the web app's
  `ap-language` cookie, else the browser's `Accept-Language`, else English), with its code and values for the web app
  to word it itself; and `api_call/2`, which answers an account's refused step (`AccountProblemError`) with its
  status and refusal instead of failing the request.
  """

  import Plug.Conn, only: [get_req_header: 2, halt: 1]

  alias Randogeddon.Core.Models.ApiError
  alias Randogeddon.Tracker.Accounts.AccountProblemError
  alias Randogeddon.Tracker.Accounts.Preferences
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.Cookies
  alias Randogeddon.Tracker.Web.ProblemTexts

  @doc "The language `conn` is answered in: the app's cookie, else the browser's `Accept-Language`, else English."
  @spec language(Plug.Conn.t()) :: String.t()
  def language(conn) do
    with nil <- Preferences.language(Cookies.get(conn, Cookies.language())),
         nil <- conn |> get_req_header("accept-language") |> accepted() do
      Preferences.default_language()
    end
  end

  @doc """
  The first language of an `Accept-Language` header's items spoken here, by their quality (the highest first, in their
  order otherwise; Ktor's `acceptLanguageItems`); `nil` for none.
  """
  @spec accepted([String.t()]) :: String.t() | nil
  def accepted(headers) do
    headers
    |> Enum.flat_map(&String.split(&1, ","))
    |> Enum.map(&item/1)
    |> Enum.reject(fn {value, _quality} -> value == "" end)
    |> Enum.sort_by(fn {_value, quality} -> quality end, :desc)
    |> Enum.find_value(fn {value, _quality} -> Preferences.language(value) end)
  end

  defp item(text) do
    [value | parameters] = text |> String.split(";") |> Enum.map(&String.trim/1)
    {value, Enum.find_value(parameters, 1.0, &quality/1)}
  end

  defp quality("q=" <> number) do
    case Float.parse(number) do
      {quality, ""} -> quality
      _ -> nil
    end
  end

  defp quality(_parameter), do: nil

  @doc "`refusal` for the answer: worded in the request's language, with its code and values."
  @spec api_error(Plug.Conn.t(), Refusal.t()) :: ApiError.t()
  def api_error(conn, %Refusal{} = refusal), do: worded(refusal, language(conn))

  @doc "`refusal` worded in `language`, as an answer's `ApiError`."
  @spec worded(Refusal.t(), String.t()) :: ApiError.t()
  def worded(%Refusal{} = refusal, language) do
    %ApiError{
      message: ProblemTexts.text(language, refusal),
      code: Refusal.code(refusal),
      args: refusal.args,
      detail: refusal.detail
    }
  end

  @doc "In English, for an exception's message and the log; with what another program said below it."
  @spec english(Refusal.t()) :: String.t()
  def english(%Refusal{} = refusal) do
    ProblemTexts.text("en", refusal) <> if(refusal.detail, do: "\n" <> refusal.detail, else: "")
  end

  @doc "Answers `status` with `refusal` (as JSON, worded in the request's language); the request ends here."
  @spec refuse(Plug.Conn.t(), pos_integer(), Refusal.t()) :: Plug.Conn.t()
  def refuse(conn, status, %Refusal{} = refusal) do
    conn |> Answers.raw_json(status, ApiError.to_json(api_error(conn, refusal))) |> halt()
  end

  @doc "As `refuse/3`, for a problem without values."
  @spec refuse(Plug.Conn.t(), pos_integer(), atom(), keyword()) :: Plug.Conn.t()
  def refuse(conn, status, problem, args) when is_atom(problem), do: refuse(conn, status, Refusal.of(problem, args))

  @doc """
  Runs `answer` (which answers `conn`), answering an account's refused step (`AccountProblemError`, raised by the
  services) with its status and refusal instead of failing the request (Refusals.kt's `apiCall`).
  """
  @spec api_call(Plug.Conn.t(), (-> Plug.Conn.t())) :: Plug.Conn.t()
  def api_call(conn, answer) do
    answer.()
  rescue
    problem in AccountProblemError -> refuse(conn, problem.status, problem.refusal)
  end
end
