defmodule EduBase.CognitiveTest do
  use EduBase.DataCase, async: true

  import EduBase.AccountsFixtures

  alias EduBase.Cognitive
  alias EduBase.Cognitive.{ItemMemory, Scheduler}
  alias EduBase.Study

  describe "Scheduler.next/3" do
    defp memory(attrs \\ []) do
      Map.merge(
        %{
          reps: 0,
          interval_days: 0,
          ease_factor: 2.5,
          lapses: 0,
          last_reviewed_at: nil
        },
        Map.new(attrs)
      )
    end

    test "rating 1 resets to day 1 and counts a lapse" do
      m = memory(reps: 5, interval_days: 30, lapses: 2)
      now = DateTime.utc_now()

      next = Scheduler.next(m, 1, now)

      assert next.reps == 0
      assert next.interval_days == 1
      assert next.lapses == 3
      assert DateTime.diff(next.next_review_at, now, :day) == 1
    end

    test "good ratings advance the interval 1 -> 3 -> 6 -> ease factor" do
      now = DateTime.utc_now()

      m1 = memory()
      n1 = Scheduler.next(m1, 3, now)
      assert {n1.reps, n1.interval_days} == {1, 1}

      n2 = Scheduler.next(Map.merge(m1, n1), 3, now)
      assert {n2.reps, n2.interval_days} == {2, 3}

      n3 = Scheduler.next(Map.merge(m1, n2), 4, now)
      assert {n3.reps, n3.interval_days} == {3, 6}

      n4 = Scheduler.next(Map.merge(m1, n3), 4, now)
      assert n4.reps == 4
      assert n4.interval_days == round(6 * n4.ease_factor)
    end

    test "rating 4 raises ease factor, rating 2 lowers it" do
      now = DateTime.utc_now()
      m = memory(reps: 3, interval_days: 6)

      assert Scheduler.next(m, 4, now).ease_factor > m.ease_factor
      assert Scheduler.next(m, 2, now).ease_factor < m.ease_factor
    end

    test "retrievability decays with elapsed time over the interval" do
      now = DateTime.utc_now()

      assert Scheduler.next(memory(last_reviewed_at: nil), 3, now).retrievability == 1.0

      m =
        memory(
          interval_days: 10,
          last_reviewed_at: DateTime.add(now, -10 * 86400, :second)
        )

      assert_in_delta Scheduler.next(m, 3, now).retrievability, :math.exp(-1), 0.001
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
