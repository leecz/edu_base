defmodule EduBase.CognitiveTest do
  use EduBase.DataCase, async: true

  import EduBase.AccountsFixtures

  alias EduBase.Cognitive
  alias EduBase.Cognitive.{ItemMemory, Scheduler}
  alias EduBase.Study

  describe "Scheduler.next/3（FSRS-6）" do
    defp memory(attrs \\ []) do
      Map.merge(
        %{
          reps: 0,
          interval_days: 0,
          stability: 0.0,
          difficulty: 0.0,
          lapses: 0,
          last_reviewed_at: nil
        },
        Map.new(attrs)
      )
    end

    test "新卡 Good：稳定度 2.3065，约 2 天后复习" do
      now = DateTime.utc_now()
      next = Scheduler.next(memory(), 3, now)

      assert next.stability == 2.3065
      assert next.interval_days == 2
      assert next.reps == 1
      assert next.lapses == 0
      assert_in_delta next.difficulty, 2.118, 0.01
      assert DateTime.diff(next.next_review_at, now, :day) == 2
      assert next.retrievability == 1.0
    end

    test "新卡 Easy：稳定度 8.2956，难度降到下限 1" do
      next = Scheduler.next(memory(), 4, DateTime.utc_now())

      assert next.stability == 8.2956
      assert next.interval_days == 8
      assert next.difficulty == 1
      assert next.reps == 1
    end

    test "新卡 Again：稳定度 0.212，reps 归零并记 lapse" do
      now = DateTime.utc_now()
      next = Scheduler.next(memory(reps: 5, lapses: 2), 1, now)

      assert next.stability == 0.212
      assert next.interval_days == 1
      assert next.reps == 0
      assert next.lapses == 3
      assert next.consecutive_failures == 1
      assert_in_delta next.difficulty, 6.4133, 0.0001
    end

    test "复习卡 Again：按 FSRS 遗忘稳定度重新调度，稳定度下降" do
      now = DateTime.utc_now()

      m =
        memory(
          reps: 5,
          stability: 30.0,
          difficulty: 4.64,
          lapses: 2,
          last_reviewed_at: DateTime.add(now, -30 * 86400, :second)
        )

      next = Scheduler.next(m, 1, now)

      assert next.reps == 0
      assert next.lapses == 3
      assert next.stability < 30.0
      assert next.stability > 0
      assert next.interval_days >= 1
      assert DateTime.compare(next.next_review_at, now) == :gt
    end

    test "连续 Good：稳定度与间隔递增；同状态下 Hard 的增幅小于 Good" do
      now = DateTime.utc_now()

      m =
        memory(
          reps: 1,
          stability: 2.3065,
          difficulty: 2.118,
          last_reviewed_at: DateTime.add(now, -2 * 86400, :second)
        )

      good = Scheduler.next(m, 3, now)
      assert good.stability > 2.3065
      assert good.reps == 2

      good2 = Scheduler.next(Map.merge(m, good), 3, DateTime.add(now, 4 * 86400, :second))
      assert good2.stability > good.stability

      hard = Scheduler.next(m, 2, now)
      assert hard.stability < good.stability
    end

    test "遗忘曲线：经过时间等于稳定度时 R≈0.9" do
      now = DateTime.utc_now()

      m =
        memory(
          stability: 10.0,
          difficulty: 5.0,
          last_reviewed_at: DateTime.add(now, -10 * 86400, :second)
        )

      assert_in_delta Scheduler.retrievability(m, now), 0.9, 0.001
      assert Scheduler.retrievability(memory(), now) == 1.0
    end
  end

  describe "toggle_item/4" do
    test "adds an item with an initial memory due tomorrow" do
      user = user_fixture()

      assert {:ok, :added} =
               Cognitive.toggle_item(user, "english_word", "apple", %{"word" => "apple"})

      assert Cognitive.learning?(user, "english_word", "apple")

      item = Study.get_item("english_word", "apple")
      memory = Cognitive.get_memory(user, item)
      assert memory.reps == 0
      assert DateTime.diff(memory.next_review_at, DateTime.utc_now(), :hour) in 23..24
    end

    test "toggling again removes the memory" do
      user = user_fixture()
      {:ok, :added} = Cognitive.toggle_item(user, "chinese_char", "永", %{"char" => "永"})

      assert {:ok, :removed} = Cognitive.toggle_item(user, "chinese_char", "永")
      refute Cognitive.learning?(user, "chinese_char", "永")
    end

    test "two users can learn the same item independently" do
      u1 = user_fixture()
      u2 = user_fixture()

      assert {:ok, :added} = Cognitive.toggle_item(u1, "chinese_word", "学习")
      assert {:ok, :added} = Cognitive.toggle_item(u2, "chinese_word", "学习")
      assert {:ok, :removed} = Cognitive.toggle_item(u1, "chinese_word", "学习")
      assert Cognitive.learning?(u2, "chinese_word", "学习")
    end
  end

  describe "due queue" do
    defp learn_due(user, type, ref_key, payload) do
      {:ok, :added} = Cognitive.toggle_item(user, type, ref_key, payload)
      item = Study.get_item(type, ref_key)

      # 把到期时间拨回过去，让它进入到期队列
      item
      |> then(&Cognitive.get_memory(user, &1))
      |> ItemMemory.changeset(%{
        next_review_at: DateTime.add(DateTime.utc_now(), -3600, :second)
      })
      |> Repo.update!()

      item
    end

    test "due_items only returns items past their review time" do
      user = user_fixture()
      due = learn_due(user, "english_word", "apple", %{"word" => "apple"})
      {:ok, :added} = Cognitive.toggle_item(user, "english_word", "banana")
      future = Study.get_item("english_word", "banana")

      assert [%{item: item, memory: %ItemMemory{}}] = Cognitive.due_items(user)
      assert item.id == due.id
      assert Cognitive.due_count(user) == 1

      # 另一用户的队列不受影响
      other = user_fixture()
      assert Cognitive.due_items(other) == []
      refute Cognitive.learning?(other, "english_word", "apple")
      assert Cognitive.get_memory(user, future)
    end

    test "record_review advances next_review_at and drops the item from the queue" do
      user = user_fixture()
      item = learn_due(user, "chinese_word", "学习", %{"word" => "学习"})
      memory = Cognitive.get_memory(user, item)

      {:ok, updated, _gaps} = Cognitive.record_review(memory, 4)

      assert updated.reps == 1
      assert DateTime.compare(updated.next_review_at, DateTime.utc_now()) == :gt
      assert Cognitive.due_items(user) == []
      assert Cognitive.due_count(user) == 0
    end
  end
end
