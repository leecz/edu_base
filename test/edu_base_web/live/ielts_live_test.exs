defmodule EduBaseWeb.IeltsLiveTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.IeltsFixtures

  alias EduBase.{Cognitive, Ielts, Repo, Study}
  alias EduBase.Cognitive.ItemMemory
  alias EduBase.Study.Attempt

  # 从 LiveView 内部状态取当前步骤（驱动答题）
  defp current_step(lv) do
    state = :sys.get_state(lv.pid)
    assigns = state.socket.assigns
    Enum.at(assigns.steps, assigns.index)
  end

  defp click_option(lv, option) do
    lv |> element(~s(button[phx-value-slug="#{option.slug}"])) |> render_click()
  end

  defp answer_current(lv, :correct) do
    step = current_step(lv)
    click_option(lv, Enum.find(step.options, &(&1.slug == step.word.slug)))
  end

  defp answer_current(lv, :wrong) do
    step = current_step(lv)
    click_option(lv, Enum.find(step.options, &(&1.slug != step.word.slug)))
  end

  describe "/ielts 今日页" do
    test "requires login" do
      assert {:error, {:redirect, %{to: path}}} = live(build_conn(), ~p"/ielts")
      assert path =~ "/users/log-in"
    end

    test "渲染今日计划与统计" do
      %{conn: conn} = register_and_log_in_user(%{conn: build_conn()})
      _w = word_fixture(%{slug: "today-word"})

      {:ok, lv, _html} = live(conn, ~p"/ielts")

      assert has_element?(lv, "#today-plan")
      assert has_element?(lv, "#stats")
      assert has_element?(lv, "#start-session")
      assert has_element?(lv, "#cefr-progress")
      assert has_element?(lv, "#topics")
      assert has_element?(lv, "#ielts-settings-form")
    end

    test "保存学习设置" do
      %{conn: conn, user: user} = register_and_log_in_user(%{conn: build_conn()})

      {:ok, lv, _html} = live(conn, ~p"/ielts")

      lv
      |> form("#ielts-settings-form", settings: %{daily_new: "20", start_cefr: "B1"})
      |> render_change()

      assert render(lv) =~ "设置已保存"
      assert Ielts.get_settings(user).daily_new == 20
      assert Ielts.get_settings(user).start_cefr == "B1"
    end
  end

  describe "/ielts/atlas 图鉴" do
    setup :register_and_log_in_user

    test "搜索与筛选", %{conn: conn} do
      word_fixture(%{slug: "atlas-apple", word: "apple", topic: "daily", cefr: "A1"})
      word_fixture(%{slug: "atlas-volcano", word: "volcano", topic: "nature", cefr: "B2"})

      {:ok, lv, _html} = live(conn, ~p"/ielts/atlas")
      assert has_element?(lv, "#word-card-atlas-apple")
      assert has_element?(lv, "#word-card-atlas-volcano")

      {:ok, lv, _html} = live(conn, ~p"/ielts/atlas?#{%{q: "volc"}}")
      refute has_element?(lv, "#word-card-atlas-apple")
      assert has_element?(lv, "#word-card-atlas-volcano")

      {:ok, lv, _html} = live(conn, ~p"/ielts/atlas?#{%{topic: "nature"}}")
      refute has_element?(lv, "#word-card-atlas-apple")
      assert has_element?(lv, "#word-card-atlas-volcano")

      {:ok, lv, _html} = live(conn, ~p"/ielts/atlas?#{%{cefr: "A1"}}")
      assert has_element?(lv, "#word-card-atlas-apple")
      refute has_element?(lv, "#word-card-atlas-volcano")
    end
  end

  describe "/ielts/word/:id 词卡" do
    setup :register_and_log_in_user

    test "渲染词条详情", %{conn: conn} do
      word_fixture(%{slug: "card-word", word: "cardinal", tip: "一个提示"})

      {:ok, lv, _html} = live(conn, ~p"/ielts/word/card-word")

      assert has_element?(lv, "h1", "cardinal")
      assert has_element?(lv, "#toggle-learn", "点亮这个词")
      assert has_element?(lv, "img[src='/ielts-media/img/card-word.webp']")
      assert has_element?(lv, "#audio-uk")
      assert render(lv) =~ "一个提示"
    end

    test "点亮与移出学习", %{conn: conn, user: user} do
      word_fixture(%{slug: "toggle-word", word: "toggle"})

      {:ok, lv, _html} = live(conn, ~p"/ielts/word/toggle-word")

      lv |> element("#toggle-learn") |> render_click()
      assert Cognitive.learning?(user, Ielts.type_ref(), "toggle-word")
      assert has_element?(lv, "#toggle-learn", "移出学习")

      lv |> element("#toggle-learn") |> render_click()
      refute Cognitive.learning?(user, Ielts.type_ref(), "toggle-word")
    end

    test "词条不存在时重定向到图鉴", %{conn: conn} do
      assert {:error, {:live_redirect, %{to: "/ielts/atlas"}}} =
               live(conn, ~p"/ielts/word/no-such-word")
    end
  end

  describe "/ielts/learn 学习会话" do
    setup :register_and_log_in_user

    test "新词 intro → 测验 → 首答计分 → 完成页", %{conn: conn, user: user} do
      w1 = word_fixture(%{slug: "learn-a", path_order: 1})
      _w2 = word_fixture(%{slug: "learn-b", path_order: 2})

      {:ok, lv, _html} = live(conn, ~p"/ielts/learn")

      # 两个新词：intro、intro、quiz、quiz
      assert has_element?(lv, "#intro-done")
      lv |> element("#intro-done") |> render_click()
      assert has_element?(lv, "#intro-done")
      lv |> element("#intro-done") |> render_click()

      answer_current(lv, :correct)
      assert has_element?(lv, "#continue")
      lv |> element("#continue") |> render_click()

      answer_current(lv, :correct)
      assert has_element?(lv, "#continue")
      lv |> element("#continue") |> render_click()

      assert has_element?(lv, "#session-summary")
      assert render(lv) =~ "首次正确率"

      # 首答落库：记忆 + 作答流水（user_input 记录实际点击的 slug）
      assert Repo.aggregate(ItemMemory, :count) == 2
      assert Repo.aggregate(Attempt, :count) == 2

      attempts = Repo.all(Attempt)
      assert Enum.all?(attempts, & &1.is_correct)
      assert Enum.all?(attempts, &(&1.user_input in [w1.slug, "learn-b"]))

      item = Study.get_item(Ielts.type_ref(), w1.slug)
      assert item.content_payload["word"] == w1.word
      assert Cognitive.get_memory(user, item).reps == 1
    end

    test "答错后插入重练步骤且重练不计分", %{conn: conn} do
      for i <- 1..4, do: word_fixture(%{slug: "retry-#{i}", path_order: i})

      {:ok, lv, _html} = live(conn, ~p"/ielts/learn")

      # 4 个新词 intro
      for _ <- 1..4 do
        lv |> element("#intro-done") |> render_click()
      end

      # 第一题故意答错
      answer_current(lv, :wrong)
      assert render(lv) =~ "再记一次"
      lv |> element("#continue") |> render_click()

      # 剩余 3 题答对
      for _ <- 1..3 do
        answer_current(lv, :correct)
        lv |> element("#continue") |> render_click()
      end

      # 重练步骤（同一词，换题型）
      step = current_step(lv)
      assert step.retry == true
      answer_current(lv, :correct)
      lv |> element("#continue") |> render_click()

      assert has_element?(lv, "#session-summary")
      assert render(lv) =~ "再练 1 个错词"

      # 重练不重复计分：4 个词各一条流水
      assert Repo.aggregate(Attempt, :count) == 4
    end

    test "到期复习词直接进入测验", %{conn: conn, user: user} do
      word = word_fixture(%{slug: "due-quiz", path_order: 1})

      {:ok, :added} =
        Cognitive.toggle_item(user, Ielts.type_ref(), word.slug, Ielts.payload(word))

      item = Study.get_item(Ielts.type_ref(), word.slug)

      user
      |> Cognitive.get_memory(item)
      |> ItemMemory.changeset(%{
        next_review_at: DateTime.add(DateTime.utc_now(), -3600, :second)
      })
      |> Repo.update!()

      {:ok, lv, _html} = live(conn, ~p"/ielts/learn")

      # 没有 intro，直接是测验题（之后还有新词 intro）
      refute has_element?(lv, "#intro-done")
      assert has_element?(lv, "#option-1")

      # 选项值必须用 phx-value-slug：按钮的 DOM value 会覆盖 phx-value-value
      assert has_element?(lv, "button[phx-value-slug]")
      refute has_element?(lv, "button[phx-value-value]")
    end

    test "无可学内容时显示空状态", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/ielts/learn")
      assert has_element?(lv, "#learn-empty")
    end
  end
end
