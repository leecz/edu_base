defmodule EduBaseWeb.DeckLiveTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.DecksFixtures

  alias EduBase.{Cognitive, Decks, Repo, Study}
  alias EduBase.Cognitive.ItemMemory

  setup :register_and_log_in_user

  test "requires login" do
    assert {:error, {:redirect, %{to: path}}} = live(build_conn(), ~p"/decks")
    assert path =~ "/users/log-in"
  end

  describe "/decks 学习集列表" do
    test "新建、重命名、删除学习集", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/decks")
      assert has_element?(lv, "#decks-empty")

      lv
      |> form("#new-deck-form", deck: %{title: "英语错题本", description: " weekly"})
      |> render_submit()

      deck = Repo.one(EduBase.Decks.Deck)
      assert deck.title == "英语错题本"
      assert has_element?(lv, "#deck-#{deck.id}")

      lv |> element("#edit-deck-#{deck.id}") |> render_click()
      lv |> form("#edit-deck-form", deck: %{title: "英语错题本（改名）"}) |> render_submit()
      assert Repo.get(EduBase.Decks.Deck, deck.id).title == "英语错题本（改名）"

      lv |> element("#delete-deck-#{deck.id}") |> render_click()
      refute Repo.get(EduBase.Decks.Deck, deck.id)
      assert has_element?(lv, "#decks-empty")
    end
  end

  describe "/decks/:id 卡片管理" do
    setup %{user: user} do
      deck = deck_fixture(user, %{"title" => "单词集"})
      %{deck: deck}
    end

    test "添加、编辑、删除卡片", %{conn: conn, deck: deck} do
      {:ok, lv, _html} = live(conn, ~p"/decks/#{deck.id}")

      lv
      |> form("#new-card-form", card: %{front: "apple", back: "苹果", note: "red"})
      |> render_submit()

      card = Decks.get_card_by_front(deck, "apple")
      assert card.back == "苹果"

      lv |> element("#edit-card-#{card.id}") |> render_click()
      lv |> form("#edit-card-form", card: %{front: "apple", back: "苹果（更新）"}) |> render_submit()
      assert Repo.get(EduBase.Decks.Card, card.id).back == "苹果（更新）"

      lv |> element("#delete-card-#{card.id}") |> render_click()
      refute Repo.get(EduBase.Decks.Card, card.id)
    end

    test "加入/移出学习与整集增量加入", %{conn: conn, user: user, deck: deck} do
      c1 = card_fixture(deck, %{"front" => "one"})
      _c2 = card_fixture(deck, %{"front" => "two"})

      {:ok, lv, _html} = live(conn, ~p"/decks/#{deck.id}")

      lv |> element("#toggle-learn-#{c1.id}") |> render_click()
      assert Decks.memory_for(user, c1)

      lv |> element("#toggle-learn-#{c1.id}") |> render_click()
      refute Decks.memory_for(user, c1)

      lv |> element("#learn-deck") |> render_click()
      assert render(lv) =~ "已加入 2 张卡片，剩余未学 0 张"
      assert Decks.memory_for(user, c1)
    end

    test "批量粘贴导入", %{conn: conn, deck: deck} do
      {:ok, lv, _html} = live(conn, ~p"/decks/#{deck.id}")

      lv
      |> form("#import-form", import: %{text: "apple｜苹果\nbanana｜香蕉\n坏行"})
      |> render_submit()

      assert has_element?(lv, "#import-result")
      assert render(lv) =~ "新增 2 张，更新 0 张"
      assert render(lv) =~ "跳过 1 行格式错误"
      assert Decks.get_card_by_front(deck, "apple")
    end
  end

  describe "/review 自定义卡片复习" do
    test "翻卡显示答案并自评推进 FSRS", %{conn: conn, user: user} do
      deck = deck_fixture(user)

      card =
        card_fixture(deck, %{"front" => "光合作用", "back" => "photosynthesis", "note" => "植物制造养分"})

      {:ok, :added} = Decks.learn_card(user, card)

      item = Study.get_item(Decks.type_ref(), to_string(card.id))

      user
      |> Cognitive.get_memory(item)
      |> ItemMemory.changeset(%{
        next_review_at: DateTime.add(DateTime.utc_now(), -3600, :second)
      })
      |> Repo.update!()

      {:ok, lv, _html} = live(conn, ~p"/review")

      assert has_element?(lv, "p", "光合作用")
      lv |> element("#flip-card") |> render_click()
      assert has_element?(lv, "p", "photosynthesis")
      assert render(lv) =~ "植物制造养分"

      lv |> element("#rate-3") |> render_click()
      assert has_element?(lv, "#review-empty")

      memory = Cognitive.get_memory(user, item)
      assert memory.reps == 1
      assert memory.stability == 2.3065
    end
  end
end
