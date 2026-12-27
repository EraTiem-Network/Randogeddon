defmodule Randogeddon.Tracker.Web.BridgeInfo do
  @moduledoc """
  What `GET /bridge/info` answers (shared Bridge.kt's `BridgeInfo`, BridgeRoutes.kt): the bridge offered, and how the
  user sees Randogeddon, so the bridge's page looks the same: their theme's two palettes as CSS colours by name, their
  mode and language and the font they read it in; and their name, so a bridge's regular check of its key is this one
  call.

  The themes' looks are `priv/bridge-looks.json`, read when this is compiled: per theme `light` and `dark` (the colours
  the bridge's page uses: `#rrggbb`, `#rrggbbaa` where one is translucent) and `font` (`null`: none of its own;
  `display`: made for headings; `bold`: it has a bold file; `scale`: how large it is drawn). They are the web
  app's (web/src/lib/shared/themes.ts): a test there holds the file to them, as one of the Kotlin server does to its.
  """

  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.Preferences

  @default_theme "randogeddon"
  @looks_file Path.expand("../../../../priv/bridge-looks.json", __DIR__)
  @external_resource @looks_file
  @looks @looks_file |> File.read!() |> JSON.decode!()

  @doc "The themes there are looks of, by their codes."
  @spec themes() :: [String.t()]
  def themes, do: Map.keys(@looks)

  @doc "The answer for `user`, with the `offered` builds as `BridgeRoutes.downloads_json/1` writes them."
  @spec json(User.t(), map()) :: map()
  def json(%User{} = user, offered) do
    theme = Preferences.theme(user.theme) || @default_theme
    look = Map.fetch!(@looks, theme)

    offered
    |> Map.take(["version", "downloads"])
    |> Map.merge(%{
      "light" => look["light"],
      "dark" => look["dark"],
      "mode" => Preferences.theme_mode(user.theme_mode) || "auto",
      "name" => user.name
    })
    |> put("language", Preferences.language(user.language))
    |> put("font", font(theme, user.font, Preferences.font_scope(user.font_scope)))
  end

  defp put(json, _key, nil), do: json
  defp put(json, key, value), do: Map.put(json, key, value)

  @doc """
  The font of the account's `choice` with `theme` (`FontChoice.font`, `bridgeFont`): the original for `original`
  (`nil`), a theme's for its code, else the font `theme` brings itself (`nil`: none); its files among the web app's,
  and whether it is for the headings only (by the font, or the account's `scope`).
  """
  @spec font(String.t(), String.t() | nil, String.t()) :: map() | nil
  def font(theme, choice, scope) do
    from = if choice != nil and Preferences.valid_font?(choice), do: choice, else: theme

    case @looks[from] do
      %{"font" => %{} = font} -> files(from, font, scope)
      _original -> nil
    end
  end

  defp files(theme, font, scope) do
    files = %{
      "regular" => "fonts/#{theme}-regular.ttf",
      "headingsOnly" => scope == "headings" or (scope == "auto" and font["display"]),
      "scale" => font["scale"]
    }

    if font["bold"], do: Map.put(files, "bold", "fonts/#{theme}-bold.ttf"), else: files
  end
end
