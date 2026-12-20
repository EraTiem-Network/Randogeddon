defmodule Randogeddon.Gateway.Generator.Apworlds do
  @moduledoc """
  What the generator needs of the APWorld library (Apworlds.kt, the next step): the seam it takes it through, a module
  given in its options (`:apworlds`). Until the library is ported, `Randogeddon.Gateway.Generator.NoApworlds` stands
  in; the tests give their own.

    * `release/1`: a release's games (shared's `ReleaseInfo`: each with its APWorld's file, if it isn't bundled, and
      its Python module, to find it in an error; `error` where the games couldn't be listed): the APWorlds a seed is
      generated with, and the games a failed generation may blame.
    * `file_of/2`: the library's file of an APWorld for a release (its hash is kept with the seed).
    * `files/0`: every release's library files (shared's `ApworldFile`: `from`, the release one was copied from).
    * `holding/2`: runs the function with the release's APWorlds as they are (Kotlin's `holding`: a change of the
      library waits for it).
  """

  @typedoc "A game of a release (shared's `GameInfo`, the part the generator reads)."
  @type game :: %{game: String.t(), apworld: String.t() | nil, module: String.t() | nil}

  @typedoc "A release's games (shared's `ReleaseInfo`, the part the generator reads)."
  @type release :: %{version: String.t(), games: [game()], error: String.t() | nil}

  @typedoc "An APWorld of a release's library (shared's `ApworldFile`, the part the generator reads)."
  @type file :: %{file: String.t(), release: String.t(), from: String.t() | nil}

  @callback release(version :: String.t()) :: release()
  @callback file_of(version :: String.t(), file :: String.t()) :: Path.t() | nil
  @callback files() :: [file()]
  @callback holding(version :: String.t(), (-> result)) :: result when result: term()
end

defmodule Randogeddon.Gateway.Generator.NoApworlds do
  @moduledoc """
  The generator's APWorld library until it is ported (`Randogeddon.Gateway.Generator.Apworlds`): no APWorld files
  (a seed keeps only the bundled Lockageddon's hash), and no games listed, so a failed generation blames none.
  """

  @behaviour Randogeddon.Gateway.Generator.Apworlds

  @impl true
  @spec release(String.t()) :: Randogeddon.Gateway.Generator.Apworlds.release()
  def release(version), do: %{version: version, games: [], error: "the APWorld library isn't in this gateway yet"}

  @impl true
  @spec file_of(String.t(), String.t()) :: nil
  def file_of(_version, _file), do: nil

  @impl true
  @spec files() :: []
  def files, do: []

  @impl true
  @spec holding(String.t(), (-> result)) :: result when result: term()
  def holding(_version, fun), do: fun.()
end
