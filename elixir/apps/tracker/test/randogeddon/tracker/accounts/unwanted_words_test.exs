defmodule Randogeddon.Tracker.Accounts.UnwantedWordsTest do
  # UnwantedWordsTest.kt
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Accounts.AccountRules
  alias Randogeddon.Tracker.Accounts.UnwantedWords

  test "the list is in the build" do
    assert UnwantedWords.size() > 1000, "#{UnwantedWords.size()} words"
  end

  test "a word is found as a part, written together, inside and behind digits" do
    names = ~w(
      shit Shit Big_Shit bigShit shit-show sh1t SH1T_HEAD s_h_i_t
      xXfuckerXx motherfucker99 fuckyou Arschloch arschl0ch hurensohn_1 Hitler h1tler_fan
      nazi Nazi_Hunter NIGGER
      cockwomble Shitposter skurwysyn hijoputa Vaffanculo klootzak_7 orospu perkele
    )

    for name <- names, do: assert(UnwantedWords.hit?(name), name)
  end

  test "ordinary names and words that only contain a short word pass" do
    names = ~w(
      Alice Bob_42 Scunthorpe Cassandra Dickens Hancock Shitake_Fan Therapist Marsch
      Benazir Peter Regina Anita Mama_Bear Sega_Fan hard-mode brave-otter friday-chaos
      Michelle Assassin Analyst Grape Cummings Essex Matsushita
      Pollock Herrero Willy Moreno Guido Fanny Lovell Penisola Kummer Cerveja
      Spagnola Mapache
    )

    for name <- names, do: refute(UnwantedWords.hit?(name), name)
  end

  test "a name's form comes first, then the words" do
    assert AccountRules.name_problem("f u c k").problem == :name_characters
    assert AccountRules.name_problem("fuck_this").problem == :name_unwanted
    assert AccountRules.name_problem("Admin").problem == :name_reserved
    assert AccountRules.name_problem("Alice_HK") == nil
  end
end
