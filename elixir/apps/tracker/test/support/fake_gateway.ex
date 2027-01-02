defmodule Randogeddon.Tracker.Test.FakeGateway do
  @moduledoc """
  A gateway for the session admin's tests, without a network: `client/1` is a `GameServerClient` whose requests this
  answers (Req's `plug:`), as the gateway's internal API does. It keeps which sessions it has the files of and their
  game servers' status (never a port: the tracker connects to none of them), and every request it got (`calls/1`).

  A generation makes the seed `seed-<id>`, unless `give/3` says how the session's next one ends. One held by `hold/3`
  tells the `test` process (`{:generating, id}`) and waits until `release/2`, or until it is cancelled as the tracker
  cancels it; `deaf: true`: the gateway doesn't know it yet, so a cancel finds nothing there (404). An uploaded seed is
  `seed_token/0`'s with one slot (Ann-HK); it becomes a session's as a generation ends, held in the same way.
  A session has a spoiler log once `spoiler/3` gives it one, and its slots files once `files/3` does.

  What it says of a session's logic is `logic/3`'s. Any route's answer can be given (`answer_with/4`: the logic's
  questions, the PopTrackers, the games' icons are routes it lacks until then), and one request's held, as a generation
  is (`hold_answer/3`, `release_answer/3`); `away/2`: it can't be reached.
  """

  use Agent

  alias Plug.Conn
  alias Randogeddon.Tracker.Sessions.GameServerClient

  @releases %{
    "releases" => [
      %{
        "version" => "0.6.8",
        "games" => [
          %{"game" => "Celeste", "source" => "bundled"},
          %{"game" => "Hollow Knight", "source" => "bundled"},
          %{"game" => "Meadow Quest", "source" => "bundled", "needsFile" => "meadow.sfc"}
        ],
        "failed" => []
      }
    ],
    "apworlds" => []
  }

  @seed_token "0123456789abcdef0123456789abcdef"

  @typedoc "A request it got: its method, its path with the query, its body."
  @type call :: {String.t(), String.t(), String.t()}

  @typedoc "A given answer: a status, a text, a JSON value, or a status with a text."
  @type given :: pos_integer() | String.t() | map() | [term()] | {pos_integer(), String.t()}

  @doc "Starts it; `test`: who is told of the held generations and requests."
  @spec start_link(keyword()) :: Agent.on_start()
  def start_link(opts) do
    test = Keyword.fetch!(opts, :test)
    of_sessions = %{sessions: %{}, spoilers: %{}, levels: %{}, files: %{}, results: %{}, held: %{}, waiting: %{}}
    of_routes = %{logics: %{}, given: %{}, held_routes: [], waiting_routes: %{}, away: false}
    Agent.start_link(fn -> of_sessions |> Map.merge(of_routes) |> Map.merge(%{test: test, calls: []}) end)
  end

  @doc "A client of it, at an address of its own (the client keeps an address's releases for a while)."
  @spec client(pid()) :: GameServerClient.t()
  def client(gateway) do
    api = "http://gateway-#{System.unique_integer([:positive])}.test/"
    GameServerClient.new(api, "internal-token", plug: &answer(&1, gateway))
  end

  @doc "It has the files of session `id`, whose game server is `status` (it sleeps by default)."
  @spec add(pid(), String.t(), String.t()) :: :ok
  def add(gateway, id, status \\ "idle"), do: Agent.update(gateway, &put_in(&1.sessions[id], status))

  @doc "Session `id`'s spoiler log: its text, or the status it answers with instead."
  @spec spoiler(pid(), String.t(), String.t() | pos_integer()) :: :ok
  def spoiler(gateway, id, log), do: Agent.update(gateway, &put_in(&1.spoilers[id], log))

  @doc "The files of session `id`'s slots: `{name, slot, bytes}` each; or the status it answers with instead."
  @spec files(pid(), String.t(), [{String.t(), integer(), String.t()}] | pos_integer()) :: :ok
  def files(gateway, id, files), do: Agent.update(gateway, &put_in(&1.files[id], files))

  @doc "How far it is with session `id`'s spoiler log, which it completes after the seed (`nil`: complete)."
  @spec completing(pid(), String.t(), 1..3 | nil) :: :ok
  def completing(gateway, id, level), do: Agent.update(gateway, &put_in(&1.levels[id], level))

  @doc "The token it keeps an uploaded seed under."
  @spec seed_token() :: String.t()
  def seed_token, do: @seed_token

  @doc "Whether it has files of session `id`."
  @spec has?(pid(), String.t()) :: boolean()
  def has?(gateway, id), do: Agent.get(gateway, &Map.has_key?(&1.sessions, id))

  @doc "How session `id`'s next generation ends (a `GenerateResult`'s object)."
  @spec give(pid(), String.t(), map()) :: :ok
  def give(gateway, id, result), do: Agent.update(gateway, &put_in(&1.results[id], result))

  @doc "Session `id`'s next generation waits (see above)."
  @spec hold(pid(), String.t(), keyword()) :: :ok
  def hold(gateway, id, opts \\ []) do
    deaf = Keyword.get(opts, :deaf, false)
    Agent.update(gateway, &put_in(&1.held[id], %{deaf: deaf}))
  end

  @doc "Session `id`'s held generation goes on."
  @spec release(pid(), String.t()) :: :ok
  def release(gateway, id) do
    %{pid: pid} = Agent.get_and_update(gateway, &pop_in(&1.waiting[id]))
    send(pid, {:gateway, :go})
    :ok
  end

  @doc "Session `id`'s logic from now on, as the listing has it (a `LogicProgress`'s object; `nil`: none)."
  @spec logic(pid(), String.t(), map() | nil) :: :ok
  def logic(gateway, id, progress), do: Agent.update(gateway, &put_in(&1.logics[id], progress))

  @doc """
  What it answers `method` on `path` (what follows `/internal/`, without a query) with from now on.
  """
  @spec answer_with(pid(), String.t(), String.t(), given()) :: :ok
  def answer_with(gateway, method, path, answer), do: Agent.update(gateway, &put_in(&1.given[{method, path}], answer))

  @doc "The next request of `method` on `path` tells the test process (`{:asked, path}`) and waits for its release."
  @spec hold_answer(pid(), String.t(), String.t()) :: :ok
  def hold_answer(gateway, method, path),
    do: Agent.update(gateway, &%{&1 | held_routes: [{method, path} | &1.held_routes]})

  @doc "The held request of `method` on `path` is answered (one that hasn't come yet isn't held any more)."
  @spec release_answer(pid(), String.t(), String.t()) :: :ok
  def release_answer(gateway, method, path) do
    route = {method, path}

    waiting =
      Agent.get_and_update(gateway, fn state ->
        {waiting, others} = Map.pop(state.waiting_routes, route)
        {waiting, %{state | held_routes: List.delete(state.held_routes, route), waiting_routes: others}}
      end)

    _ = if waiting, do: send(waiting, {:gateway, :go})
    :ok
  end

  @doc "Whether it can't be reached from now on."
  @spec away(pid(), boolean()) :: :ok
  def away(gateway, away \\ true), do: Agent.update(gateway, &%{&1 | away: away})

  @doc "The requests it got, in their order."
  @spec calls(pid()) :: [call()]
  def calls(gateway), do: gateway |> Agent.get(& &1.calls) |> Enum.reverse()

  @doc "How often it was asked `method` on `path` (with the query)."
  @spec asked(pid(), String.t(), String.t()) :: non_neg_integer()
  def asked(gateway, method, path) do
    gateway |> calls() |> Enum.count(fn {asked, at, _body} -> {asked, at} == {method, path} end)
  end

  # ------------------------------------------------------------------------------------------------- its answers

  defp answer(conn, gateway) do
    if Agent.get(gateway, & &1.away), do: Req.Test.transport_error(conn, :econnrefused), else: heard(conn, gateway)
  end

  defp heard(conn, gateway) do
    {:ok, body, conn} = Conn.read_body(conn)
    path = if conn.query_string == "", do: conn.request_path, else: "#{conn.request_path}?#{conn.query_string}"
    :ok = Agent.update(gateway, &%{&1 | calls: [{conn.method, path, body} | &1.calls]})
    ["internal" | parts] = String.split(conn.request_path, "/", trim: true)
    route = {conn.method, Enum.join(parts, "/")}
    :ok = wait_for_release(gateway, route)

    case Agent.get(gateway, & &1.given[route]) || answered(conn.method, parts, gateway, conn.query_string) do
      {status, text} -> Conn.send_resp(conn, status, text)
      status when is_integer(status) -> Conn.send_resp(conn, status, "")
      text when is_binary(text) -> Conn.send_resp(conn, 200, text)
      value -> Conn.send_resp(conn, 200, JSON.encode!(value))
    end
  end

  # A held request waits here, in the process that asked
  defp wait_for_release(gateway, {_method, path} = route) do
    me = self()

    case Agent.get_and_update(gateway, &held_route(&1, route, me)) do
      nil ->
        :ok

      test ->
        send(test, {:asked, path})

        receive do
          {:gateway, :go} -> :ok
        end
    end
  end

  defp held_route(state, route, asking) do
    if route in state.held_routes do
      held = List.delete(state.held_routes, route)
      {state.test, %{state | held_routes: held, waiting_routes: Map.put(state.waiting_routes, route, asking)}}
    else
      {nil, state}
    end
  end

  defp answered("GET", ["sessions"], gateway, _query) do
    %{sessions: sessions, levels: levels, logics: logics} = Agent.get(gateway, & &1)

    listed =
      for {id, status} <- sessions do
        session = listed(id, status, levels[id])
        if logics[id], do: Map.put(session, "logic", logics[id]), else: session
      end

    %{"sessions" => listed}
  end

  defp answered("GET", ["versions"], _gateway, _query), do: ["0.6.8"]
  defp answered("GET", ["version"], _gateway, _query), do: "0.26.20"
  defp answered("GET", ["archipelago"], _gateway, _query), do: @releases

  defp answered("POST", ["sessions", id, "generate"], gateway, _query), do: generated(gateway, id, waited(gateway, id))
  defp answered("DELETE", ["sessions", id, "generate"], gateway, _query), do: cancelled(gateway, id)
  defp answered("POST", ["seeds"], _gateway, _query), do: seed("seed-uploaded-#{System.unique_integer([:positive])}")
  defp answered("DELETE", ["seeds", _token], _gateway, _query), do: 204

  defp answered("POST", ["sessions", id, "seed"], gateway, _query),
    do: seed(generated(gateway, id, waited(gateway, id))["seedName"])

  defp answered("GET", ["sessions", _id, "progress"], _gateway, _query), do: ""
  defp answered("GET", ["sessions", _id, "generate", "log"], _gateway, query), do: lines(query, "Creating MultiWorld.")
  defp answered("GET", ["sessions", _id, "generate", "log.txt"], _gateway, _query), do: "Creating MultiWorld.\n"

  defp answered("GET", ["sessions", id, "server"], gateway, _query) do
    case Agent.get(gateway, & &1.sessions[id]) do
      nil -> 404
      status -> state(status)
    end
  end

  defp answered("GET", ["sessions", id, "spoiler"], gateway, _query),
    do: Agent.get(gateway, &Map.get(&1.spoilers, id, 404))

  defp answered("GET", ["sessions", id, "files"], gateway, _query) do
    with files when is_list(files) <- files_of(gateway, id) do
      listed = for {name, slot, bytes} <- files, do: %{"name" => name, "slot" => slot, "size" => byte_size(bytes)}
      %{"files" => listed}
    end
  end

  defp answered("GET", ["sessions", id, "files", name], gateway, _query) do
    with files when is_list(files) <- files_of(gateway, id) do
      case List.keyfind(files, URI.decode(name), 0) do
        {_name, _slot, bytes} -> bytes
        nil -> 404
      end
    end
  end

  defp answered("GET", ["sessions", _id, "server", "log"], _gateway, query), do: lines(query, "Hosting game")

  defp answered("POST", ["sessions", id, "server", "command"], gateway, _query),
    do: if(Agent.get(gateway, & &1.sessions[id]) == "running", do: 204, else: 409)

  defp answered("POST", ["sessions", id, "server", action], gateway, _query) do
    status = if action == "stop", do: "stopped", else: "idle"
    :ok = add(gateway, id, status)
    state(status)
  end

  defp answered("POST", ["sessions", _id, "slots", "locks"], _gateway, _query), do: 204
  defp answered("POST", ["sessions", _id, "slots", _slot, "disconnect"], _gateway, _query), do: 204

  defp answered("DELETE", ["sessions", id], gateway, _query),
    do: if(Agent.get_and_update(gateway, &pop_in(&1.sessions[id])), do: 204, else: 404)

  defp answered(_method, _parts, _gateway, _query), do: 404

  defp files_of(gateway, id), do: Agent.get(gateway, &Map.get(&1.files, id, []))

  defp seed(name) do
    %{
      "token" => @seed_token,
      "seedName" => name,
      "release" => "0.6.8",
      "generatedWith" => "0.6.7",
      "slots" => [%{"name" => "Ann-HK", "game" => "Hollow Knight"}]
    }
  end

  defp listed(id, status, nil), do: %{"id" => id, "state" => state(status)}
  defp listed(id, status, level), do: Map.put(listed(id, status, nil), "spoiler", %{"level" => level})
  defp state(status), do: %{"status" => status, "restarts" => 0}

  # One line, for who hasn't read it yet (`?since=0`)
  defp lines(query, text) do
    since = query |> URI.decode_query() |> Map.get("since", "0")
    line = %{"n" => 1, "ts" => 1_766_217_600_000, "text" => text}
    %{"lines" => if(since == "0", do: [line], else: []), "last" => 1}
  end

  # A held generation waits here, in the process that asked for it
  defp waited(gateway, id) do
    me = self()

    case Agent.get_and_update(gateway, &held(&1, id, me)) do
      nil ->
        :go

      test ->
        send(test, {:generating, id})

        receive do
          {:gateway, how} -> how
        end
    end
  end

  defp held(state, id, asking) do
    case pop_in(state.held[id]) do
      {nil, state} -> {nil, state}
      {held, state} -> {state.test, put_in(state.waiting[id], Map.put(held, :pid, asking))}
    end
  end

  defp generated(_gateway, _id, :cancelled), do: %{"cancelled" => true}

  defp generated(gateway, id, :go) do
    result = Agent.get_and_update(gateway, &pop_in(&1.results[id])) || %{"seedName" => "seed-#{id}"}
    :ok = if result["seedName"], do: add(gateway, id, "stopped"), else: :ok
    result
  end

  defp cancelled(gateway, id) do
    case Agent.get(gateway, & &1.waiting[id]) do
      %{deaf: false, pid: pid} ->
        _ = Agent.update(gateway, &%{&1 | waiting: Map.delete(&1.waiting, id)})
        send(pid, {:gateway, :cancelled})
        204

      _none ->
        404
    end
  end
end
