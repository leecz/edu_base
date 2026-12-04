defmodule EduBase.Ielts.SessionTest do
  use EduBase.DataCase, async: true

  import EduBase.IeltsFixtures

  alias EduBase.Ielts
  alias EduBase.Ielts.Session

  describe "build/2 步骤编排" do
    test "复习词在前；新词每 5 个一组先 intro 后乱序测验" do
      due_word = word_fixture(%{slug: "due-one"})
      fresh = for i <- 1..6, do: word_fixture(%{slug: "fresh-#{i}"})

      steps = Session.build([%{word: due_word, memory: nil}], fresh, 42)

      # 1 复习 + 5 intro + 5 quiz + 1 intro + 1 quiz
      assert length(steps) == 13
      assert Enum.at(steps, 0).word.slug == "due-one"
      assert Enum.at(steps, 0).kind != :intro

      first_group = Enum.slice(steps, 1, 5)
      assert Enum.all?(first_group, &(&1.kind == :intro))
      assert Enum.map(first_group, & &1.word.slug) == Enum.map(Enum.take(fresh, 5), & &1.slug)

      quiz_group = Enum.slice(steps, 6, 5)
      assert Enum.all?(quiz_group, &(&1.kind != :intro))

      assert Enum.map(quiz_group, & &1.word.slug) |> Enum.sort() ==
               fresh |> Enum.take(5) |> Enum.map(& &1.slug) |> Enum.sort()

      assert Enum.at(steps, 11).kind == :intro
      assert Enum.at(steps, 12).kind != :intro
    end

    test "选项题都有 4 个选项且包含答案" do
      # 显式连续的 path_order，保证落入干扰项 ±400 窗口
      _pool = for i <- 1..8, do: word_fixture(%{slug: "opt-pool-#{i}", path_order: 510 + i})
      target = word_fixture(%{slug: "opt-target", path_order: 500})

      steps = Session.build([], [target], 7)
      quiz = Enum.find(steps, &(&1.kind != :intro))

      assert length(quiz.options) == 4
      assert Enum.any?(quiz.options, &(&1.slug == target.slug))
    end
  end

  describe "distractors/4" do
    setup do
      target =
        word_fixture(%{
          slug: "dist-target",
          word: "abandon",
          cefr: "B1",
          senses: [%{"pos" => "v.", "zh" => "遗弃；抛弃", "en" => "to leave"}]
        })

      same_meaning =
        word_fixture(%{
          slug: "dist-same",
          senses: [%{"pos" => "v.", "zh" => "遗弃；丢下", "en" => "to desert"}]
        })

      others =
        for i <- 1..6 do
          word_fixture(%{
            slug: "dist-#{i}",
            senses: [%{"pos" => "n.", "zh" => "别的#{i}", "en" => "x"}]
          })
        end

      %{target: target, same_meaning: same_meaning, pool: [target, same_meaning | others]}
    end

    test "取 3 个干扰项与答案混洗成 4 选项，排除同义项", %{
      target: target,
      same_meaning: same_meaning,
      pool: pool
    } do
      options = Session.distractors(pool, target, :meaning, 1)

      assert length(options) == 4
      assert Enum.any?(options, &(&1.slug == target.slug))
      refute Enum.any?(options, &(&1.slug == same_meaning.slug))
      assert options |> Enum.map(& &1.slug) |> Enum.uniq() |> length() == 4
    end

    test "同 seed 结果确定", %{target: target, pool: pool} do
      assert Session.distractors(pool, target, :picture, 99) ==
               Session.distractors(pool, target, :picture, 99)
    end
  end

  describe "grade_for/4" do
    test "错→1，提示→2，慢→2，快拼写→4，其余→3" do
      assert Session.grade_for(:meaning, false, 1000, false) == 1
      assert Session.grade_for(:meaning, true, 1000, true) == 2
      assert Session.grade_for(:meaning, true, 10_000, false) == 2
      assert Session.grade_for(:meaning, true, 3000, false) == 3
      assert Session.grade_for(:spell, true, 21_000, false) == 2
      assert Session.grade_for(:spell, true, 5000, false) == 4
      assert Session.grade_for(:listen, true, 2000, false) == 3
    end
  end

  describe "insert_retry/3" do
    test "答错插到 index+4 处换题型，最多 2 次" do
      _pool = for i <- 1..6, do: word_fixture(%{slug: "rt-pool-#{i}"})
      word = word_fixture(%{slug: "rt-target"})
      [step] = Session.build([%{word: word, memory: nil}], [], 3)

      # 原题型是 meaning 时重练换成 picture（有图），否则换成 meaning
      expected =
        if step.kind == :meaning, do: Session.retry_kind(:meaning, true), else: :meaning

      steps = Session.insert_retry([step], 0, step)
      assert length(steps) == 2
      retry = List.last(steps)
      assert retry.retry == true
      assert retry.kind == expected
      assert retry.word.slug == word.slug

      steps = Session.insert_retry(steps, 0, step)
      assert length(steps) == 3

      # 已达 2 次上限，不再插入
      assert Session.insert_retry(steps, 0, step) == steps
    end
  end

  describe "例句挖空与高亮" do
    test "直接命中" do
      assert %{before: "We had to ", hidden: "abandon", after: " our car in the snow."} =
               Session.gap("We had to abandon our car in the snow.", "abandon")
    end

    test "不规则变形命中（teach → taught）" do
      assert %{hidden: "taught"} = Session.gap("She taught us grammar.", "teach")
    end

    test "词尾变化命中（library → libraries，大小写不敏感）" do
      assert %{hidden: "Libraries"} = Session.gap("Libraries are quiet.", "library")
    end

    test "找不到时返回 nil" do
      assert Session.gap("Nothing here.", "volcano") == nil
    end
  end

  describe "文本工具" do
    test "normalize 统一撇号、破折号、空白与大小写" do
      assert Session.normalize("  Abandon’s  Car—OK ") == "abandon's car-ok"
    end

    test "split_pair 拆分搭配" do
      assert Session.split_pair("public library｜公共图书馆") ==
               %{en: "public library", zh: "公共图书馆"}
    end

    test "session_stats 统计首答成绩" do
      assert Session.session_stats(%{"a" => 3, "b" => 1, "c" => 4}) ==
               %{total: 3, correct: 2, accuracy: 67}

      assert Session.session_stats(%{}) == %{total: 0, correct: 0, accuracy: 0}
    end

    test "hash_seed 与 shuffle 确定性" do
      assert Session.hash_seed("abandon") == Session.hash_seed("abandon")
      assert Session.shuffle([1, 2, 3, 4, 5], 42) == Session.shuffle([1, 2, 3, 4, 5], 42)
      assert Session.shuffle([1, 2, 3, 4, 5], 42) |> Enum.sort() == [1, 2, 3, 4, 5]
    end
  end

  describe "quiz_kind/3" do
    test "新词不会出拼写题" do
      word = word_fixture(%{slug: "qk-new"})

      kinds = for salt <- 0..50, do: Session.quiz_kind(word, 0, salt)
      refute :spell in kinds
      assert Enum.all?(kinds, &(&1 in [:meaning, :picture, :listen]))
    end

    test "熟词会出拼写题" do
      word = word_fixture(%{slug: "qk-old"})

      kinds = for salt <- 0..200, do: Session.quiz_kind(word, 10, salt)
      assert :spell in kinds
    end
  end

  describe "媒体位标志" do
    test "has_media? 按位判断" do
      word = %Ielts.Word{media: 31}
      assert Ielts.Word.has_media?(word, :img)
      assert Ielts.Word.has_media?(word, :ex2)

      assert Ielts.Word.has_media?(%Ielts.Word{media: 0}, :img) == false
    end
  end
end
