defmodule Randogeddon.Tracker.Accounts.OidcClient do
  @moduledoc """
  The OpenID Connect provider (Authentik), by its discovery document (Oidc.kt's `OidcClient`), over Req: the link a
  login starts with (authorization code with PKCE), and the code exchanged for a checked ID token; a back-channel
  logout token checked. The discovery document and the keys are kept for an hour; an unknown key fetches them again
  (the provider rotated it), at most once a minute (anyone can send a token with a key of their own to the back-channel
  logout). They are fetched by this process, one at a time; the token exchange runs in the caller.

  A refused token or answer raises `OidcError`; a provider that can't be reached `OidcClient.UnreachableError`
  (the login page says so).
  """

  use GenServer

  alias Randogeddon.Tracker.Accounts.Oidc
  alias Randogeddon.Tracker.Accounts.OidcError
  alias Randogeddon.Tracker.Config.Oidc, as: OidcConfig

  defmodule UnreachableError do
    @moduledoc "The provider couldn't be reached, or didn't answer in time."
    defexception [:message]
  end

  @keep_ms 60 * 60 * 1000
  @reload_at_most_ms 60 * 1000
  @timeout_ms 15_000

  @doc """
  Starts the client. Options: `config:` (the settings' `oidc`), `redirect_uri:` (the callback), `name:`,
  `req_options:` (added to every request, e.g. a test's `plug:`).
  """
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(options) do
    state = %{
      config: Keyword.fetch!(options, :config),
      redirect_uri: Keyword.fetch!(options, :redirect_uri),
      req_options: Keyword.get(options, :req_options, []),
      discovery: nil,
      keys: %{},
      loaded_at: nil
    }

    GenServer.start_link(__MODULE__, state, name: Keyword.get(options, :name, __MODULE__))
  end

  @doc "The provider's login page for this login (`state`, `nonce`, the PKCE `verifier`'s challenge)."
  @spec authorization_url(GenServer.server(), String.t(), String.t(), String.t()) :: String.t()
  def authorization_url(server, state, nonce, verifier) do
    {discovery, _keys, config, redirect_uri, _req} = loaded(server, false)

    params = [
      {"response_type", "code"},
      {"client_id", config.client_id},
      {"redirect_uri", redirect_uri},
      {"scope", "openid email profile"},
      {"state", state},
      {"nonce", nonce},
      {"code_challenge", Oidc.pkce_challenge(verifier)},
      {"code_challenge_method", "S256"}
    ]

    uri = URI.parse(discovery.authorization)
    query = Enum.reject([uri.query, URI.encode_query(params, :rfc3986)], &(&1 in [nil, ""]))
    URI.to_string(%{uri | query: Enum.join(query, "&")})
  end

  @doc "Exchanges the `code` of the callback for the ID token, checked."
  @spec identity(GenServer.server(), String.t(), String.t(), String.t()) :: Oidc.Identity.t()
  def identity(server, code, nonce, verifier) do
    {discovery, _keys, config, redirect_uri, req} = loaded(server, false)

    form = [
      grant_type: "authorization_code",
      code: code,
      redirect_uri: redirect_uri,
      client_id: config.client_id,
      client_secret: config.client_secret,
      code_verifier: verifier
    ]

    response = request(:post, discovery.token, [form: form] ++ req)
    if response.status not in 200..299, do: raise(OidcError, "The token endpoint answered #{response.status}")

    id_token =
      case JSON.decode(response.body) do
        {:ok, %{"id_token" => token}} when is_binary(token) -> token
        _ -> raise OidcError, "No ID token"
      end

    now = DateTime.utc_now()
    with_keys(server, &Oidc.verify_id_token(id_token, &1, discovery.issuer, config.client_id, nonce, now))
  end

  @doc "Checks a back-channel `logout_token` of the provider."
  @spec logout(GenServer.server(), String.t()) :: Oidc.Logout.t()
  def logout(server, logout_token) do
    {discovery, _keys, config, _redirect_uri, _req} = loaded(server, false)
    now = DateTime.utc_now()
    with_keys(server, &Oidc.verify_logout_token(logout_token, &1, discovery.issuer, config.client_id, now))
  end

  # The check with the provider's keys; once more with fresh ones if it names a key not among them (a rotated one)
  defp with_keys(server, check) do
    {_discovery, keys, _config, _redirect_uri, _req} = loaded(server, false)

    try do
      check.(keys)
    rescue
      problem in OidcError ->
        if not String.starts_with?(problem.message, "Unknown key"), do: reraise(problem, __STACKTRACE__)
        {_discovery, fresh, _config, _redirect_uri, _req} = loaded(server, true)
        check.(fresh)
    end
  end

  defp loaded(server, force) do
    case GenServer.call(server, {:loaded, force}, 2 * @timeout_ms + 5_000) do
      {:ok, loaded} -> loaded
      {:error, exception} -> raise exception
    end
  end

  @impl GenServer
  def init(state), do: {:ok, state}

  # The discovery document and the keys: kept for an hour; forced again only after a minute
  @impl GenServer
  def handle_call({:loaded, force}, _from, state) do
    kept = if force, do: @reload_at_most_ms, else: @keep_ms
    now = System.monotonic_time(:millisecond)

    if state.discovery != nil and now - state.loaded_at < kept do
      {:reply, {:ok, answer(state)}, state}
    else
      fresh = load(state)
      state = %{state | discovery: fresh.discovery, keys: fresh.keys, loaded_at: now}
      {:reply, {:ok, answer(state)}, state}
    end
  rescue
    error in [OidcError, UnreachableError] -> {:reply, {:error, error}, state}
  end

  defp answer(state), do: {state.discovery, state.keys, state.config, state.redirect_uri, state.req_options}

  defp load(%{config: %OidcConfig{} = config, req_options: req}) do
    url = String.trim_trailing(config.issuer, "/") <> "/.well-known/openid-configuration"
    discovery = Oidc.discovery(request(:get, url, req).body, config.issuer)
    keys = Oidc.rsa_keys(request(:get, discovery.jwks, req).body)
    %{discovery: discovery, keys: keys}
  end

  defp request(method, url, options) do
    defaults = [method: method, url: url, receive_timeout: @timeout_ms, retry: false, decode_body: false]

    case Req.request(Keyword.merge(defaults, options)) do
      {:ok, %Req.Response{body: body} = response} when is_binary(body) -> response
      {:ok, response} -> %{response | body: IO.iodata_to_binary(response.body)}
      {:error, exception} -> raise UnreachableError, "#{url}: #{Exception.message(exception)}"
    end
  end
end
