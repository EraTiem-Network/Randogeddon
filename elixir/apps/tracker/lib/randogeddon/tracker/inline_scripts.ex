defmodule Randogeddon.Tracker.InlineScripts do
  @moduledoc """
  The web app's content policy (`Randogeddon.Tracker.SecurityHeaders.page_policy/1`) with the inline scripts of its
  index.html allowed by their hashes (WebApp.kt's `InlineScripts`): SvelteKit's build starts the page with one, and no
  hash is written by hand. Read the first time it is asked for, and again when the file has changed since (its time
  and size: a new local build under a running tracker); no file, no hash.

  What was read is kept by the file's path (`:persistent_term`, written only when the file changed).
  """

  alias Randogeddon.Tracker.SecurityHeaders

  @script ~r/<script\b([^>]*)>(.*?)<\/script\s*>/is
  @source ~r/\bsrc\s*=/i

  @doc "The policy for the index.html at `file` as it is now (a file that can't be read: none of its scripts allowed)."
  @spec policy(Path.t()) :: String.t()
  def policy(file) do
    stamp = stamp(file)

    case :persistent_term.get({__MODULE__, file}, nil) do
      {^stamp, policy} ->
        policy

      _changed ->
        policy = SecurityHeaders.page_policy(hashes_of(file, stamp))
        :persistent_term.put({__MODULE__, file}, {stamp, policy})
        policy
    end
  end

  @doc """
  The CSP hash sources (`'sha256-<base64>'`) of the inline scripts in `html`, each once, in their order; a script that
  names its file (`src=`) is no inline one. The browser hashes a script's text as its HTML parser left it: line ends
  as LF (a CR LF or a lone CR becomes one), so they are hashed that way here too.
  """
  @spec hashes(String.t()) :: [String.t()]
  def hashes(html) do
    @script
    |> Regex.scan(html, capture: :all_but_first)
    |> Enum.reject(fn [attributes, _text] -> Regex.match?(@source, attributes) end)
    |> Enum.map(fn [_attributes, text] -> text |> String.replace("\r\n", "\n") |> String.replace("\r", "\n") end)
    |> Enum.reject(&(String.trim(&1) == ""))
    |> Enum.map(fn text -> "'sha256-#{Base.encode64(:crypto.hash(:sha256, text))}'" end)
    |> Enum.uniq()
  end

  # The file's time and size (both nil for a file that isn't there), as WebApp.kt compares them
  defp stamp(file) do
    case File.stat(file, time: :posix) do
      {:ok, %File.Stat{type: :regular, mtime: mtime, size: size}} -> {mtime, size}
      _none -> {nil, nil}
    end
  end

  defp hashes_of(_file, {nil, nil}), do: []

  defp hashes_of(file, _stamp) do
    case File.read(file) do
      {:ok, html} -> hashes(html)
      {:error, _reason} -> []
    end
  end
end
