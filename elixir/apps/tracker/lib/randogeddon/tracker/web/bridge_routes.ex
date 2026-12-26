defmodule Randogeddon.Tracker.Web.BridgeRoutes do
  @moduledoc """
  Randogeddon Bridge's routes (BridgeRoutes.kt), outside `/api` (whose cookie login doesn't take a key):

    * `GET /downloads/bridge` (the builds in `BRIDGE_DIR` and their version, no login), `.../SHA256SUMS` (to check a
      download against) and `.../{file}` (a build, or the checksums' signature and its key);
    * with a key (`LoginGuards`' `:bridge_key`): `GET /bridge/info` (the version offered, the user's name, colours,
      mode, language and font: `Randogeddon.Tracker.Web.BridgeInfo`), `GET /bridge/me`
      (`Randogeddon.Tracker.Web.MeRoute`), `GET /bridge/sessions` (`Randogeddon.Tracker.Web.LiveRoutes`),
      `GET /bridge/sessions/{id}/connection` (`Randogeddon.Tracker.Web.ConnectionRoutes`) and `DELETE /bridge/key`
      (the app's logout).

  The builds don't change while the tracker runs: listed and hashed once, when first asked for (kept by the folder in
  `:persistent_term`). A plug per action, as `Randogeddon.Tracker.Health`.
  """

  @behaviour Plug

  import Plug.Conn

  alias Randogeddon.Tracker.Accounts.BridgeKeys
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.BridgeInfo
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Site

  # A build: `randogeddon-bridge-<version>-<os>-<arch>`, `.exe` on Windows (`dev` for a build without a version);
  # without the version the name a bridge from before asks for when it updates
  @version_part "(?:(?:[0-9][0-9A-Za-z.]*(?:-SNAPSHOT)?|dev)-)?"
  @bridge_file ~r/\Arandogeddon-bridge-#{@version_part}(windows|linux|macos)-(amd64|arm64)(\.exe)?\z/

  # What is served beside the builds to check them: the checksums, their signature and the key it is checked with
  @check_files ["SHA256SUMS", "SHA256SUMS.sig", "signing-key.pub"]

  @typedoc "One build (shared `BridgeDownload`)."
  @type download :: %{os: String.t(), arch: String.t(), file: String.t(), bytes: non_neg_integer()}

  @typedoc "The builds offered (shared `BridgeDownloads`)."
  @type downloads :: %{version: String.t() | nil, downloads: [download()], signed: boolean()}

  @doc "The builds in `dir` and their version (its `VERSION` file); none without it (a build without the bridge)."
  @spec downloads(Path.t()) :: downloads()
  def downloads(dir) do
    files =
      case File.ls(dir) do
        {:ok, names} -> names |> Enum.flat_map(&build(dir, &1)) |> Enum.sort_by(&{&1.os, &1.arch})
        {:error, _reason} -> []
      end

    version =
      case File.read(Path.join(dir, "VERSION")) do
        {:ok, text} -> if String.trim(text) != "", do: String.trim(text)
        {:error, _reason} -> nil
      end

    %{
      version: if(files != [], do: version),
      downloads: files,
      signed: File.regular?(Path.join(dir, "SHA256SUMS.sig"))
    }
  end

  defp build(dir, name) do
    path = Path.join(dir, name)

    with [_whole, os, arch | _exe] <- Regex.run(@bridge_file, name),
         {:ok, %File.Stat{type: :regular, size: size}} <- File.stat(path) do
      [%{os: os, arch: arch, file: name, bytes: size}]
    else
      _other -> []
    end
  end

  @doc """
  The build served for the file name `asked`: the build of that name, or for one asked for by another name than it has
  here (without its version, or with another one: a bridge from before that updates) the build for the same system;
  `nil`: not a build's name, or none for its system.
  """
  @spec build_for(downloads(), String.t()) :: download() | nil
  def build_for(%{downloads: builds}, asked) do
    case Regex.run(@bridge_file, asked) do
      [_whole, os, arch | _exe] ->
        Enum.find(builds, &(&1.file == asked)) || Enum.find(builds, &(&1.os == os and &1.arch == arch))

      nil ->
        nil
    end
  end

  @doc """
  The checksums of the builds in `dir`, as `sha256sum` writes and checks them (`<hash>  <file>` per line): the
  build's own file (the one its signature is of), or made here for a build without one.
  """
  @spec checksums(Path.t()) :: String.t()
  def checksums(dir) do
    case File.read(Path.join(dir, "SHA256SUMS")) do
      {:ok, text} -> if String.trim(text) != "", do: text, else: made_checksums(dir)
      {:error, _reason} -> made_checksums(dir)
    end
  end

  defp made_checksums(dir) do
    for build <- downloads(dir).downloads, into: "" do
      hash = :sha256 |> :crypto.hash(File.read!(Path.join(dir, build.file))) |> Base.encode16(case: :lower)
      "#{hash}  #{build.file}\n"
    end
  end

  @doc "`downloads` as `ApiJson` writes shared's `BridgeDownloads`."
  @spec downloads_json(downloads()) :: map()
  def downloads_json(downloads) do
    builds = Enum.map(downloads.downloads, &%{"os" => &1.os, "arch" => &1.arch, "file" => &1.file, "bytes" => &1.bytes})
    base = %{"downloads" => builds, "signed" => downloads.signed}
    if downloads.version, do: Map.put(base, "version", downloads.version), else: base
  end

  @impl Plug
  @spec init(atom()) :: atom()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
  def call(conn, action), do: answer(action, conn, Site.of(conn).config.bridge_dir)

  defp answer(:downloads, conn, dir), do: Answers.json(conn, downloads_json(cached(:downloads, dir)))

  # To check a download against: sha256sum -c SHA256SUMS; and that the checksums are ours: their signature
  # (SHA256SUMS.sig, if the build was signed) against signing-key.pub, with ssh-keygen -Y verify
  defp answer(:checksums, conn, dir) do
    conn |> Answers.attachment("SHA256SUMS") |> Answers.text(cached(:checksums, dir))
  end

  defp answer(:file, conn, dir) do
    asked = conn.path_params["file"] || ""
    name = served_name(cached(:downloads, dir), asked)
    path = name && Path.join(dir, name)

    if path && File.regular?(path),
      do: send_build(Answers.attachment(conn, name), name, path),
      else: Refusals.refuse(conn, 404, :no_file, [])
  end

  defp answer(:info, conn, dir) do
    user = LoginGuards.logged_in(conn).user
    Answers.json(conn, BridgeInfo.json(user, downloads_json(cached(:downloads, dir))))
  end

  defp answer(:logout_key, conn, _dir) do
    :ok = BridgeKeys.logout(LoginGuards.logged_in(conn).user, LoginGuards.bridge_key(conn))
    Answers.no_content(conn)
  end

  defp served_name(downloads, asked) do
    case build_for(downloads, asked) do
      %{file: file} -> file
      nil -> if asked in @check_files, do: asked
    end
  end

  # The signature and the key are text; by their endings they would be something else (.pub: a Publisher file)
  defp send_build(conn, name, path) when name in @check_files, do: Answers.text(conn, File.read!(path))

  defp send_build(conn, _name, path) do
    conn |> put_resp_content_type("application/octet-stream", nil) |> send_file(200, path)
  end

  defp cached(what, dir) do
    key = {__MODULE__, what, dir}

    case :persistent_term.get(key, nil) do
      nil ->
        value = if what == :downloads, do: downloads(dir), else: checksums(dir)
        :ok = :persistent_term.put(key, value)
        value

      value ->
        value
    end
  end
end
