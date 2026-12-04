defmodule EduBase.DecksFixtures do
  @moduledoc """
  自定义学习集测试 fixtures。
  """

  alias EduBase.Decks

  def deck_fixture(user, attrs \\ %{}) do
    attrs = Map.merge(%{"title" => "测试学习集#{System.unique_integer()}"}, Map.new(attrs))
    {:ok, deck} = Decks.create_deck(user, attrs)
    deck
  end

  def card_fixture(deck, attrs \\ %{}) do
    unique = System.unique_integer([:positive])

    attrs =
      Map.merge(
        %{"front" => "front-#{unique}", "back" => "back-#{unique}", "note" => ""},
        Map.new(attrs)
      )

    {:ok, card} = Decks.create_card(deck, attrs)
    card
  end
end
