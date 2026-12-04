defmodule EduBase.DecksTest do
  use EduBase.DataCase, async: true

  import EduBase.AccountsFixtures
  import EduBase.DecksFixtures

  alias EduBase.{Cognitive, Decks, Repo, Study}
  alias EduBase.Decks.{Deck, Card}
  alias EduBase.Cognitive.ItemMemory
  alias EduBase.Learning.Item

  describe "学习集 CRUD 与权限" do
    test "创建并按统计列出学习集" do
      user = user_fixture()
      deck = deck_fixture(user, %{"title" => "英语错题"})
      card = card_fixture(deck)

      assert [stats] = Decks.list_decks_with_stats(user)
      assert stats.deck.id == deck.id
      assert stats.cards == 1
      assert stats.lit == 0

      {:ok, _} = Decks.learn_card(user, card)
      [stats] = Decks.list_decks_with_stats(user)
      assert stats.lit == 1
    end

    test "其他用户不能读取学习集与卡片" do
      deck = deck_fixture(user_fixture())
      card = card_fixture(deck)
      other = user_fixture()

      assert_raise Ecto.NoResultsError, fn -> Decks.get_deck!(other, deck.id) end
      assert_raise Ecto.NoResultsError, fn -> Decks.get_card!(other, card.id) end
    end

    test "重命名校验" do
      deck = deck_fixture(user_fixture())

      assert {:error, changeset} = Decks.update_deck(deck, %{"title" => ""})
      assert changeset.errors[:title]
    end
  end

  describe "加入 / 移出学习" do
    setup do
      user = user_fixture()
      deck = deck_fixture(user)
      %{user: user, deck: deck}
    end

    test "learn_card 幂等，unlearn 只删记忆保留学习项", %{user: user, deck: deck} do
      card = card_fixture(deck)

      {:ok, :added} = Decks.learn_card(user, card)
      {:ok, :already} = Decks.learn_card(user, card)

      item = Study.get_item(Decks.type_ref(), to_string(card.id))
      assert Cognitive.get_memory(user, item)

      :ok = Decks.unlearn_card(user, card)
      refute Cognitive.get_memory(user, item)
      # 学习项与注册表保留
      assert Repo.get(Item, item.id)
    end

    test "learn_deck 增量加入且限量", %{user: user, deck: deck} do
      cards = for _ <- 1..4, do: card_fixture(deck)
      first = hd(cards)
      {:ok, :added} = Decks.learn_card(user, first)

      # 未学 3 张，限量 2 → 加入 2，剩余 1
      {added, remaining} = Decks.learn_deck(user, deck, 2)
      assert added == 2
      assert remaining == 1

      {added, remaining} = Decks.learn_deck(user, deck)
      assert added == 1
      assert remaining == 0

      # 已学满后不再新增
      assert Decks.learn_deck(user, deck) == {0, 0}
    end
  end

  describe "编辑与删除" do
    setup do
      user = user_fixture()
      deck = deck_fixture(user)
      card = card_fixture(deck)
      {:ok, :added} = Decks.learn_card(user, card)
      %{user: user, deck: deck, card: card}
    end

    test "编辑卡片刷新复习页展示摘要", %{deck: deck, card: card} do
      {:ok, updated} = Decks.update_card(card, %{"back" => "新的答案"})

      item = Study.get_item(Decks.type_ref(), to_string(card.id))
      assert item.content_payload["back"] == "新的答案"
      assert item.content_payload["deck"] == deck.title
      assert updated.back == "新的答案"
    end

    test "删除卡片清理记忆但保留学习项", %{user: user, card: card} do
      item = Study.get_item(Decks.type_ref(), to_string(card.id))
      {:ok, _} = Decks.delete_card(card)

      refute Repo.get(Card, card.id)
      refute Cognitive.get_memory(user, item)
      assert Repo.get(Item, item.id)
    end

    test "删除学习集清理全部记忆", %{user: user, deck: deck, card: card} do
      other_card = card_fixture(deck)
      {:ok, :added} = Decks.learn_card(user, other_card)

      {:ok, _} = Decks.delete_deck(deck)

      refute Repo.get(Deck, deck.id)
      refute Repo.get(Card, card.id)

      assert Repo.aggregate(
               from(m in ItemMemory, where: m.user_id == ^user.id, select: count(m.id)),
               :count
             ) == 0
    end
  end

  describe "批量导入" do
    setup do
      user = user_fixture()
      %{deck: deck_fixture(user)}
    end

    test "新增、更新、错误行与幂等", %{deck: deck} do
      text = "apple｜苹果｜red fruit\nbanana｜香蕉\n坏行\n｜空的\norange｜橙子"

      {:ok, result} = Decks.import_cards(deck, text)
      assert result.inserted == 3
      assert result.updated == 0
      assert length(result.errors) == 2

      # 重复粘贴：正面相同则更新，不翻倍
      {:ok, result} = Decks.import_cards(deck, "apple｜苹果（更新）\nbanana｜香蕉")
      assert result.inserted == 0
      assert result.updated == 2

      apple = Decks.get_card_by_front(deck, "apple")
      assert apple.back == "苹果（更新）"
      assert apple.note == "red fruit"
      assert Decks.get_card_by_front(deck, "banana").note == nil

      assert Repo.aggregate(
               from(c in Card, where: c.deck_id == ^deck.id, select: count(c.id)),
               :count
             ) ==
               3
    end

    test "半角竖线与空行兼容", %{deck: deck} do
      {:ok, result} = Decks.import_cards(deck, "one | 一\n\n two | 二 | 备注")
      assert result.inserted == 2
      assert result.errors == []
    end

    test "超过行数上限报错", %{deck: deck} do
      text = Enum.map_join(1..501, "\n", &"f#{&1}｜b#{&1}")
      assert {:error, :too_many_lines} = Decks.import_cards(deck, text)
    end
  end
end
