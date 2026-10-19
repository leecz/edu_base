defmodule EduBaseWeb.DashboardLiveTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.KnowledgeFixtures

  alias EduBase.Cognitive
  alias EduBase.Study

  describe "/dashboard" do
    setup :register_and_log_in_user

    test "requires login" do
      assert {:error, {:redirect, %{to: path}}} = live(build_conn(), ~p"/dashboard")
      assert path =~ "/users/log-in"
    end

    test "shows nodes grouped by subject with four-state stats", %{conn: conn} do
      node = node_fixture(%{name: "一般过去时"})
      link_fixture(node, "nce_lesson", "1")

      {:ok, lv, _html} = live(conn, ~p"/dashboard")

      assert has_element?(lv, "#mastery-stats")
      assert has_element?(lv, "#node-#{node.id}", "一般过去时")
      assert has_element?(lv, "#node-#{node.id}", "未学")
    end

    test "dictation attempts move the node out of unlearned", %{conn: conn, user: user} do
      node = node_fixture(%{name: "一般过去时"})
      link_fixture(node, "nce_lesson", "1")

      {:ok, item} = Study.upsert_item("nce_lesson", "1", %{"title" => "L1"})
      {:ok, session} = Study.start_session(user, "dictation", "english")

      Study.record_attempt(session, user, item, %{}, %{
        mistakes: 0,
        hints: 0,
        duration_ms: 1000,
        word_count: 2
      })

      {:ok, lv, _html} = live(conn, ~p"/dashboard")

      assert has_element?(lv, "#node-#{node.id}", "掌握")
      assert has_element?(lv, "#node-#{node.id}", "作答 1 次")
    end

    test "reviews raise mastery too", %{conn: conn, user: user} do
      node = node_fixture(%{name: "现在进行时"})
      link_fixture(node, "chinese_word", "学习")

      {:ok, :added} = Cognitive.toggle_item(user, "chinese_word", "学习")
      item = Study.get_item("chinese_word", "学习")

      for _ <- 1..5 do
        user |> Cognitive.get_memory(item) |> Cognitive.record_review(4)
      end

      {:ok, lv, _html} = live(conn, ~p"/dashboard")
      assert has_element?(lv, "#node-#{node.id}", "掌握")
    end
  end
end
