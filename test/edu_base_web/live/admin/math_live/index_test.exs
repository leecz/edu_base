defmodule EduBaseWeb.Admin.MathLive.IndexTest do
  use EduBaseWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import EduBase.AccountsFixtures
  import EduBase.MathFixtures

  alias EduBase.Knowledge
  alias EduBase.Math

  describe "access control" do
    test "redirects anonymous users to login", %{conn: conn} do
      assert {:error, {:redirect, %{to: to}}} = live(conn, ~p"/admin/math")
      assert to == ~p"/users/log-in"
    end

    test "redirects students away", %{conn: conn} do
      conn = log_in_user(conn, user_fixture())
      assert {:error, {:redirect, %{to: "/"}}} = live(conn, ~p"/admin/math")
    end
  end

  describe "technique management" do
    setup %{conn: conn} do
      techniques_fixture()
      %{conn: log_in_user(conn, admin_fixture())}
    end

    test "lists all techniques", %{conn: conn} do
      {:ok, lv, html} = live(conn, ~p"/admin/math")

      assert html =~ "数数与数位"
      assert html =~ "乘法口诀"
      assert has_element?(lv, "#techniques-table")
    end

    test "creates a technique via drawer and syncs knowledge node", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admin/math")

      assert has_element?(lv, "#technique-drawer-panel.translate-x-full")

      lv |> element("#open-create-drawer") |> render_click()
      assert has_element?(lv, "#technique-drawer-panel.translate-x-0")

      lv
      |> form("#technique-form",
        technique: %{
          code: "time_calc",
          stage: "小学",
          grade: "三年级",
          name: "时间计算",
          summary: "时分秒的换算与推算。",
          kou: "大化小，乘进率。",
          steps_text: "先统一单位。\n再相加减。",
          has_qgen: "false",
          position: "10"
        }
      )
      |> render_submit()

      technique = Math.get_technique_by_code!("time_calc")
      assert technique.steps == ["先统一单位。", "再相加减。"]
      assert technique.questions == []

      # 知识图谱节点与学习项挂载已同步
      node = Knowledge.get_node("math", "time_calc")
      assert node.name == "时间计算"
      assert node.stage == "小学·三年级"
      assert [%{code: "time_calc"}] = Knowledge.nodes_for_item("math_technique", "time_calc")

      # drawer 关闭，列表刷新
      assert has_element?(lv, "#technique-drawer-panel.translate-x-full")
      assert render(lv) =~ "时间计算"
    end

    test "shows validation error when required fields are missing", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admin/math")

      lv |> element("#open-create-drawer") |> render_click()

      result =
        lv
        |> form("#technique-form", technique: %{code: "", name: "", stage: "小学", grade: ""})
        |> render_submit()

      assert result =~ "can&#39;t be blank" or result =~ "can't be blank"
      assert has_element?(lv, "#technique-drawer-panel.translate-x-0")
    end

    test "rejects invalid questions JSON", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admin/math")

      lv |> element("#open-create-drawer") |> render_click()

      result =
        lv
        |> form("#technique-form",
          technique: %{
            code: "bad_json",
            stage: "小学",
            grade: "一年级",
            name: "坏数据",
            questions_text: "{not json"
          }
        )
        |> render_submit()

      assert result =~ "题库不是合法的 JSON"
    end

    test "edits a technique", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admin/math")
      technique = Math.get_technique_by_code!("count")

      lv |> element("#edit-#{technique.id}") |> render_click()
      assert has_element?(lv, "#technique-drawer-panel.translate-x-0")

      lv
      |> form("#technique-form",
        technique: %{
          stage: "小学",
          grade: "一年级",
          name: "数数与数位（修订）",
          steps_text: "第一步。"
        }
      )
      |> render_submit()

      assert Math.get_technique_by_code!("count").name == "数数与数位（修订）"
      assert Knowledge.get_node("math", "count").name == "数数与数位（修订）"
    end

    test "deletes a technique along with its knowledge node", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admin/math")
      technique = Math.get_technique_by_code!("multi")

      lv |> element("#delete-#{technique.id}") |> render_click()

      assert EduBase.Repo.get(Math.Technique, technique.id) == nil
      assert Knowledge.get_node("math", "multi") == nil
      refute has_element?(lv, "#technique-#{technique.id}")
    end
  end
end
