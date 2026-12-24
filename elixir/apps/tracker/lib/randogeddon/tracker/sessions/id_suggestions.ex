defmodule Randogeddon.Tracker.Sessions.IdSuggestions do
  @moduledoc """
  A free ID for the next session (SessionAdmin.kt's `suggestId`): two words that are easy to say (`brave-otter`,
  `friday-chaos`).
  """

  alias Randogeddon.Tracker.Accounts.SecureRandom

  @first ~w(brave quiet lucky swift sleepy bold clever fuzzy golden hidden jolly mighty nimble rapid silent sunny wild
            witty cosmic friday midnight stormy frozen crimson)
  @second ~w(otter falcon badger comet dragon ember fox gecko harbor island lantern meadow nebula owl pixel quest raven
             summit tiger voyage chaos wizard yeti zephyr)
  @tries 50

  @doc "An ID of two words that `taken` says is free; `session-<number>` if the pairs run out."
  @spec suggest((String.t() -> boolean())) :: String.t()
  def suggest(taken) do
    pair = Enum.find_value(1..@tries, fn _try -> free(pair(), taken) end)
    pair || Enum.find_value(Stream.iterate(2, &(&1 + 1)), fn number -> free("session-#{number}", taken) end)
  end

  defp pair, do: "#{word(@first)}-#{word(@second)}"
  defp word(words), do: Enum.fetch!(words, SecureRandom.int(length(words)))
  defp free(id, taken), do: if(not taken.(id), do: id)
end
