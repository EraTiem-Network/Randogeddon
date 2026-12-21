defmodule Randogeddon.Tracker.Accounts.Preferences do
  @moduledoc """
  What an account chooses to read the app in, by the codes stored with it (shared Language.kt, Themes.kt, Fonts.kt):
  its language, theme and mode, font and where the font shows.
  """

  @languages ["en", "de"]
  @default_language "en"

  @themes ~w(
    randogeddon ocean forest ember contrast midnight sakura terminal sepia nes snes n64 gamecube wii wiiu switch switch2
    ps1 ps2 ps3 ps4 ps5 xbox xbox360 xbox-series steamos
  )
  @theme_modes ["light", "dark", "auto"]
  @font_scopes ["auto", "all", "headings"]
  @original_font "original"

  @doc "The languages spoken here, by their codes."
  @spec languages() :: [String.t()]
  def languages, do: @languages

  @doc "Every theme's code, in their order."
  @spec themes() :: [String.t()]
  def themes, do: @themes

  @doc "The theme modes' codes."
  @spec theme_modes() :: [String.t()]
  def theme_modes, do: @theme_modes

  @doc "Where a font shows, by the codes."
  @spec font_scopes() :: [String.t()]
  def font_scopes, do: @font_scopes

  @doc "The language of `code` (or of a browser's tag like `de-AT`: its first part); `nil` for none or another."
  @spec language(String.t() | nil) :: String.t() | nil
  def language(nil), do: nil

  def language(code) do
    main = code |> String.trim() |> String.split(["-", "_"], parts: 2) |> hd() |> String.downcase()
    if main in @languages, do: main
  end

  @doc "The default language, and what a mail of an account without one is in."
  @spec default_language() :: String.t()
  def default_language, do: @default_language

  @doc "The language an account reads (its own, else `fallback`)."
  @spec language_or(String.t() | nil, String.t()) :: String.t()
  def language_or(code, fallback), do: language(code) || fallback

  @doc "Whether the language writes its dates in digits (German `14.11.2026`)."
  @spec numeric_dates?(String.t()) :: boolean()
  def numeric_dates?(language), do: language == "de"

  @doc "The theme of `code`; `nil` for none or an unknown one."
  @spec theme(String.t() | nil) :: String.t() | nil
  def theme(code), do: if(code in @themes, do: code)

  @doc "The theme mode of `code`; `nil` for none or an unknown one."
  @spec theme_mode(String.t() | nil) :: String.t() | nil
  def theme_mode(code), do: if(code in @theme_modes, do: code)

  @doc "Where the font shows, by its code; `auto` for none or an unknown one."
  @spec font_scope(String.t() | nil) :: String.t()
  def font_scope(code), do: if(code in @font_scopes, do: code, else: "auto")

  @doc """
  Whether a font choice may be stored: nothing (the theme's), `original`, or the code of a theme that brings a font
  (every theme but Randogeddon's own).
  """
  @spec valid_font?(String.t() | nil) :: boolean()
  def valid_font?(nil), do: true
  def valid_font?(@original_font), do: true
  def valid_font?(choice), do: choice in @themes and choice != "randogeddon"
end
