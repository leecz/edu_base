defmodule EduBase.IeltsTest do
  use EduBase.DataCase, async: true

  import EduBase.IeltsFixtures

  alias EduBase.{Cognitive, Ielts, Repo, Study}
  alias EduBase.Cognitive.ItemMemory
  alias EduBase.Ielts.Settings

  defp make_learned(user, word, memory_attrs \\ %{}) do
    {:ok, :added} = Cognitive.toggle_item(user, Ielts.type_ref(), word.slug, Ielts.payload(word))
    item = Study.get_item(Ielts.type_ref(), word.slug)
    memory = Cognitive.get_memory(user, item)

    if memory_attrs != %{} do
      memory |> ItemMemory.changeset(memory_attrs) |> Repo.update!()
    else
      memory
    end
  end

  describe "get_word/neighbor_word" do
    test "按 slug 查询与前后翻页" do
      a = word_fixture(%{slug: "alpha", path_order: 10})
      b = word_fixture(%{slug: "beta", path_order: 11})
      _c = word_fixture(%{slug: "gamma", path_order: 12})

      assert Ielts.get_word("beta").id == b.id
      assert Ielts.neighbor_word(b, :prev).slug == "alpha"
      assert Ielts.neighbor_word(b, :next).slug == "gamma"
      assert Ielts.neighbor_word(a, :prev) == nil
    end
  end

  describe "search/2" do
    setup do
      user = EduBase.AccountsFixtures.user_fixture()

      w1 = word_fixture(%{slug: "apple", word: "apple", cefr: "A1", topic: "daily"})
      w2 = word_fixture(%{slug: "volcano", word: "volcano", cefr: "B2", topic: "nature"})
      _w3 = word_fixture(%{slug: "library", word: "library", cefr: "A1", topic: "education"})

      %{user: user, w1: w1, w2: w2}
    end

    test "按英文模糊搜索", %{user: user} do
      result = Ielts.search(user, %{q: "volc"})
      assert Enum.map(result.entries, & &1.word.slug) == ["volcano"]
      assert result.total == 1
    end

    test "按 CEFR 与话题筛选", %{user: user} do
      result = Ielts.search(user, %{cefr: "A1"})
      assert result.total == 2

      result = Ielts.search(user, %{cefr: "A1", topic: "nature"})
      assert result.total == 0

      result = Ielts.search(user, %{topic: "nature"})
      assert Enum.map(result.entries, & &1.word.slug) == ["volcano"]
    end

    test "按学习状态筛选", %{user: user, w1: w1, w2: w2} do
      make_learned(user, w1)
      make_learned(user, w2, %{stability: 30.0})

      assert [entry] = Ielts.search(user, %{state: "unseen"}).entries
      assert entry.word.slug == "library"
      assert entry.memory == nil

      assert [entry] = Ielts.search(user, %{state: "learning"}).entries
      assert entry.word.slug == "apple"

      assert [entry] = Ielts.search(user, %{state: "mastered"}).entries
      assert entry.word.slug == "volcano"
    end

    test "分页", %{user: user} do
      result = Ielts.search(user, %{per_page: 2, page: 1})
      assert length(result.entries) == 2
      assert result.total == 3

      result = Ielts.search(user, %{per_page: 2, page: 2})
      assert length(result.entries) == 1
    end
  end

  describe "next_new_words/3 与 today_plan/2" do
    test "沿学习路径取词，跳过已点亮，起点之后的级别优先" do
      user = EduBase.AccountsFixtures.user_fixture()
      a1 = word_fixture(%{slug: "w-a1", cefr: "A1", path_order: 1})
      b1 = word_fixture(%{slug: "w-b1", cefr: "B1", path_order: 2})
      b2 = word_fixture(%{slug: "w-b2", cefr: "B2", path_order: 3})

      settings = %Settings{user_id: user.id, daily_new: 10, start_cefr: "B1"}

      assert [w1, w2] = Ielts.next_new_words(user, settings, 2)
      assert w1.slug == "w-b1"
      assert w2.slug == "w-b2"

      # 起点之后的不足时从 A1 补齐
      assert [_, _, w3] = Ielts.next_new_words(user, settings, 3)
      assert w3.slug == "w-a1"

      # 已点亮的词跳过
      make_learned(user, b1)
      assert [w] = Ielts.next_new_words(user, settings, 1)
      assert w.slug == "w-b2"

      _ = {a1, b2}
    end

    test "today_plan 汇总到期与新词" do
      user = EduBase.AccountsFixtures.user_fixture()
      word = word_fixture()

      extra = for i <- 1..6, do: word_fixture(%{slug: "plan-extra-#{i}"})
      settings = %Settings{user_id: user.id, daily_new: 5, start_cefr: "A1"}

      make_learned(user, word, %{
        next_review_at: DateTime.add(DateTime.utc_now(), -3600, :second)
      })

      plan = Ielts.today_plan(user, settings)
      assert [entry] = plan.due
      assert entry.word.slug == word.slug
      # 今天刚点亮的词计入今日新词额度：5 - 1 = 4
      assert length(plan.fresh) == 4
      refute Enum.any?(plan.fresh, &(&1.slug == word.slug))
      extra_slugs = Enum.map(extra, & &1.slug)
      assert Enum.all?(plan.fresh, &(&1.slug in extra_slugs))
    end
  end

  describe "统计" do
    setup do
      user = EduBase.AccountsFixtures.user_fixture()
      w1 = word_fixture(%{slug: "s-one", cefr: "A1"})
      w2 = word_fixture(%{slug: "s-two", cefr: "B1"})

      {:ok, session} = Study.start_session(user, "ielts_quiz")
      item1 = Study.upsert_item(Ielts.type_ref(), w1.slug, Ielts.payload(w1)) |> elem(1)
      item2 = Study.upsert_item(Ielts.type_ref(), w2.slug, Ielts.payload(w2)) |> elem(1)

      {:ok, _} =
        Study.record_graded_attempt(session, user, item1, %{rating: 3, is_correct: true})

      {:ok, _} =
        Study.record_graded_attempt(session, user, item2, %{rating: 1, is_correct: false})

      %{user: user, w1: w1, w2: w2}
    end

    test "lit/mastered/cefr_progress", %{user: user, w1: w1, w2: w2} do
      assert Ielts.lit_count(user) == 0

      make_learned(user, w1)
      make_learned(user, w2, %{stability: 25.0})

      assert Ielts.lit_count(user) == 2
      assert Ielts.mastered_count(user) == 1

      progress = Ielts.cefr_progress(user)
      assert progress["A1"].lit == 1
      assert progress["B1"].mastered == 1
      assert progress["C2"].total == 0
    end

    test "streak 与 overall_accuracy、daily_activity", %{user: user} do
      assert Ielts.streak(user) == 1
      assert %{attempts: 2, correct: 1, accuracy: 50} = Ielts.overall_accuracy(user)

      activity = Ielts.daily_activity(user, 7)
      assert length(activity) == 7
      assert List.last(activity).count == 2
    end
  end

  describe "设置" do
    test "默认设置与更新" do
      user = EduBase.AccountsFixtures.user_fixture()

      assert %Settings{daily_new: 10, start_cefr: "A1"} = Ielts.get_settings(user)

      {:ok, settings} = Ielts.update_settings(user, %{daily_new: 20, start_cefr: "B2"})
      assert settings.daily_new == 20
      assert settings.start_cefr == "B2"
      assert Repo.get_by(Settings, user_id: user.id).daily_new == 20
    end
  end

  describe "words_by_slugs/1" do
    test "按传入顺序返回，忽略不存在的 slug" do
      a = word_fixture(%{slug: "ws-a"})
      b = word_fixture(%{slug: "ws-b"})

      assert [w1, w2] = Ielts.words_by_slugs(["ws-b", "missing", "ws-a"])
      assert w1.id == b.id
      assert w2.id == a.id
    end
  end
end
