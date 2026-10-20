defmodule EduBaseWeb.MathLiveTest do
  use EduBaseWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Ecto.Query
  import EduBase.AccountsFixtures
  import EduBase.MathFixtures

  alias EduBase.Knowledge
  alias EduBase.Math

  setup do
    techniques_fixture()
    :ok
  end

  describe "path page /math" do
    test "anonymous user sees all techniques unlocked", %{conn: conn} do
      {:ok, view, html} = live(conn, ~p"/math")

      assert html =~ "数数与数位"
      assert html =~ "乘法口诀"
      assert html =~ "体验模式"
      assert has_element?(view, "#math-toc")
      # 匿名全解锁：没有锁定卡片
      refute has_element?(view, ".hero-lock-closed")
    end

    test "logged-in user unlocks by order within lower grades", %{conn: conn} do
      user = user_fixture()
      conn = log_in_user(conn, user)

      {:ok, _view, html} = live(conn, ~p"/math")

      # 一年级链：count 是入口，addsub 锁定
      assert html =~ "需先掌握：数数与数位"
      # 高中技巧独立入口，不锁定
      assert html =~ "导数"
      refute html =~ "需先掌握：乘法口诀"
    end

    test "mastering a technique unlocks the next one", %{conn: conn} do
      user = user_fixture()
      mastery_fixture(user, "count", "mastered")
      conn = log_in_user(conn, user)

      {:ok, _view, html} = live(conn, ~p"/math")

      assert html =~ "已掌握"
      refute html =~ "需先掌握：数数与数位"
      # 二年级 multi 仍锁定（其年级内首个是入口，无前置）
      assert html =~ "乘法口诀"
    end

    test "renders a grade tree with anchors for every section", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/math")

      assert has_element?(view, "#math-toc")
      assert has_element?(view, ~s(#math-toc a[data-target="grade-小学-一年级"]))
      assert has_element?(view, ~s(#math-toc a[data-target="grade-高中-十一年级"]))
      assert has_element?(view, ~s(#grade-小学-一年级))
      assert has_element?(view, ~s(#grade-高中-十一年级))
    end
  end

  describe "learn page /math/:code" do
    test "renders kou, steps and examples", %{conn: conn} do
      {:ok, view, html} = live(conn, ~p"/math/count")

      assert html =~ "名师口诀"
      assert html =~ "个十位，从右起"
      assert html =~ "解题步骤"
      assert html =~ "典型例题"
      assert html =~ "数位顺序"
      assert has_element?(view, "#learn-actions a", "开始练习")
      assert has_element?(view, "#learn-actions a", "通关测试")
    end

    test "locked technique redirects to path for logged-in user", %{conn: conn} do
      user = user_fixture()
      conn = log_in_user(conn, user)

      assert {:error, {:live_redirect, %{to: "/math", flash: %{"error" => flash}}}} =
               live(conn, ~p"/math/addsub")

      assert flash =~ "先掌握"
    end

    test "unknown code redirects to path", %{conn: conn} do
      assert {:error, {:live_redirect, %{to: "/math"}}} = live(conn, ~p"/math/nope")
    end
  end

  describe "practice page /math/:code/practice" do
    test "renders the practice hook container", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/math/count/practice")

      assert has_element?(view, "#math-practice[data-tech=count][data-mode=practice]")
    end

    test "wrong answer records attempt and weak point; two passes clear it", %{conn: conn} do
      user = user_fixture()
      conn = log_in_user(conn, user)
      technique = Math.get_technique_by_code!("count")

      {:ok, view, _html} = live(conn, ~p"/math/count/practice")

      render_hook(view, "answer", %{
        "correct" => false,
        "question" => "1+1=?",
        "chosen" => "3",
        "answer" => "2",
        "level" => "基础",
        "point" => "加法"
      })

      assert weak_count(user, technique.id) == 1

      render_hook(view, "answer", %{
        "correct" => true,
        "question" => "1+1=?",
        "chosen" => "2",
        "answer" => "2"
      })

      assert weak_count(user, technique.id) == 1

      render_hook(view, "answer", %{
        "correct" => true,
        "question" => "1+1=?",
        "chosen" => "2",
        "answer" => "2"
      })

      assert weak_count(user, technique.id) == 0

      # 作答流水落库
      item = EduBase.Study.get_item("math_technique", "count")

      assert EduBase.Study.Attempt
             |> where(learning_item_id: ^item.id)
             |> EduBase.Repo.aggregate(:count) == 3
    end

    test "gate pass marks the technique mastered and reports next technique", %{conn: conn} do
      user = user_fixture()
      conn = log_in_user(conn, user)

      {:ok, view, _html} = live(conn, ~p"/math/count/practice?#{%{mode: "gate"}}")

      for _ <- 1..8 do
        render_hook(view, "answer", %{
          "correct" => true,
          "question" => "q",
          "chosen" => "a",
          "answer" => "a"
        })
      end

      render_hook(view, "finish", %{"correct" => 8, "total" => 8})
      assert_push_event(view, "gate_result", %{pass: true, next_code: "addsub"})

      node = Knowledge.get_node("math", "count")

      mastery =
        EduBase.Repo.get_by!(Knowledge.ConceptMastery,
          user_id: user.id,
          knowledge_node_id: node.id
        )

      assert mastery.state == "mastered"
    end

    test "gate fails when accuracy below 80%", %{conn: conn} do
      user = user_fixture()
      conn = log_in_user(conn, user)

      {:ok, view, _html} = live(conn, ~p"/math/count/practice?#{%{mode: "gate"}}")

      for _ <- 1..6 do
        render_hook(view, "answer", %{
          "correct" => true,
          "question" => "q",
          "chosen" => "a",
          "answer" => "a"
        })
      end

      for _ <- 1..2 do
        render_hook(view, "answer", %{
          "correct" => false,
          "question" => "q",
          "chosen" => "b",
          "answer" => "a"
        })
      end

      render_hook(view, "finish", %{"correct" => 6, "total" => 8})
      assert_push_event(view, "gate_result", %{pass: false})
    end
  end

  describe "review page /math/review" do
    test "anonymous user is prompted to log in", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/math/review")
      assert html =~ "去登录"
    end

    test "lists uncleared weak points", %{conn: conn} do
      user = user_fixture()
      technique = Math.get_technique_by_code!("count")
      {:ok, _} = Math.record_weak_result(user, technique, false, "practice")
      conn = log_in_user(conn, user)

      {:ok, view, html} = live(conn, ~p"/math/review")

      assert html =~ "数数与数位"
      assert html =~ "错过 1 次"
      assert has_element?(view, "#weak-count a", "去练习")
    end
  end

  describe "progress page /math/progress" do
    test "renders overview and per-stage stats", %{conn: conn} do
      user = user_fixture()
      mastery_fixture(user, "count", "mastered")
      conn = log_in_user(conn, user)

      {:ok, view, html} = live(conn, ~p"/math/progress")

      assert has_element?(view, "#progress-overview")
      assert has_element?(view, "#progress-小学")
      assert has_element?(view, "#progress-高中")
      assert html =~ "已掌握 1/3"
    end
  end
end
