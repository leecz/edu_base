defmodule EduBaseWeb.Admin.KnowledgeLiveTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.AccountsFixtures
  import EduBase.KnowledgeFixtures

  alias EduBase.Knowledge

  describe "access control" do
    test "redirects anonymous users to login", %{conn: conn} do
      assert {:error, {:redirect, %{to: to}}} = live(conn, ~p"/admin/knowledge")
      assert to == ~p"/users/log-in"
    end

    test "redirects students away", %{conn: conn} do
      conn = log_in_user(conn, user_fixture())
      assert {:error, {:redirect, %{to: to}}} = live(conn, ~p"/admin/knowledge")
      assert to == ~p"/"
    end

    test "admin layout shows the sidebar menu", %{conn: conn} do
      {:ok, lv, _html} = conn |> log_in_user(admin_fixture()) |> live(~p"/admin/knowledge")

      assert has_element?(lv, "a", "知识点图谱")
      assert has_element?(lv, "a", "账号管理")
      assert has_element?(lv, "a", "数据导入")
    end
  end

  describe "node list" do
    setup %{conn: conn} do
      %{conn: log_in_user(conn, admin_fixture())}
    end

    test "lists nodes with link counts and filters by subject", %{conn: conn} do
      en = node_fixture(%{subject: "english", name: "一般过去时"})
      zh = node_fixture(%{subject: "chinese", name: "月亮意象"})
      link_fixture(en, "nce_lesson", "1")

      {:ok, lv, _html} = live(conn, ~p"/admin/knowledge")
      assert has_element?(lv, "#node-#{en.id}", "一般过去时")
      assert has_element?(lv, "#node-#{zh.id}", "月亮意象")

      {:ok, lv, _html} = live(conn, ~p"/admin/knowledge?subject=chinese")
      refute has_element?(lv, "#node-#{en.id}")
      assert has_element?(lv, "#node-#{zh.id}")
    end

    test "creates, edits and deletes a node", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admin/knowledge")

      # 抽屉默认不渲染，点击「新建知识点」后滑出
      refute has_element?(lv, "#node-drawer")
      lv |> element("#new-node") |> render_click()
      assert has_element?(lv, "#node-drawer", "新建知识点")

      lv
      |> form("#node-form",
        node: %{subject: "english", code: "T-1", name: "测试语法点", summary: "概要"}
      )
      |> render_submit()

      node = Knowledge.get_node("english", "T-1")
      assert node.name == "测试语法点"
      assert has_element?(lv, "#node-#{node.id}")
      refute has_element?(lv, "#node-drawer")

      lv |> element("#edit-#{node.id}") |> render_click()
      assert has_element?(lv, "#node-drawer", "编辑知识点")

      lv
      |> form("#node-form", node: %{name: "测试语法点·改"})
      |> render_submit()

      assert Knowledge.get_node("english", "T-1").name == "测试语法点·改"

      lv |> element("#delete-#{node.id}") |> render_click()
      refute Knowledge.get_node("english", "T-1")
      refute has_element?(lv, "#node-#{node.id}")
    end

    test "drawer closes via close button", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admin/knowledge")

      lv |> element("#new-node") |> render_click()
      assert has_element?(lv, "#node-drawer")

      lv |> element("#node-drawer-close") |> render_click()
      refute has_element?(lv, "#node-drawer")
    end

    test "parses misconceptions separated by punctuation", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admin/knowledge")
      lv |> element("#new-node") |> render_click()

      lv
      |> form("#node-form",
        node: %{subject: "english", name: "误区测试", common_misconceptions: "误区一；误区二，误区三"}
      )
      |> render_submit()

      node = Knowledge.list_subject_nodes("english") |> Enum.find(&(&1.name == "误区测试"))
      assert "误区一" in node.common_misconceptions
      assert length(node.common_misconceptions) == 3
    end
  end

  describe "node detail" do
    setup %{conn: conn} do
      %{conn: log_in_user(conn, admin_fixture())}
    end

    test "adds and removes prerequisite edges", %{conn: conn} do
      past = node_fixture(%{subject: "english", name: "一般过去时"})
      perfect = node_fixture(%{subject: "english", name: "现在完成时"})

      {:ok, lv, _html} = live(conn, ~p"/admin/knowledge/#{perfect.id}")

      lv
      |> form("#edge-form", edge: %{direction: "incoming", node_id: past.id})
      |> render_submit()

      assert has_element?(lv, "#incoming-edges", "一般过去时")

      # 通过 outgoing 侧确认边已建立
      past_detail = Knowledge.get_node!(past.id)
      assert [%{target_node: %{id: id}}] = past_detail.outgoing_edges
      assert id == perfect.id

      edge_id = hd(past_detail.outgoing_edges).id
      lv |> element("#remove-edge-#{edge_id}") |> render_click()
      refute has_element?(lv, "#incoming-edges", "一般过去时")
    end

    test "adds and removes item links", %{conn: conn} do
      node = node_fixture(%{subject: "english", name: "一般过去时"})

      {:ok, lv, _html} = live(conn, ~p"/admin/knowledge/#{node.id}")

      lv
      |> form("#link-form",
        link: %{item_type: "nce_lesson", item_ref_key: "42", role: "primary", weight: "0.8"}
      )
      |> render_submit()

      assert [linked] = Knowledge.nodes_for_item("nce_lesson", "42")
      assert linked.id == node.id
      assert has_element?(lv, "#links-table", "42")

      link_id = Knowledge.get_node!(node.id).item_links |> hd() |> Map.get(:id)
      lv |> element("#remove-link-#{link_id}") |> render_click()
      assert Knowledge.nodes_for_item("nce_lesson", "42") == []
    end

    test "rejects self-referencing edge", %{conn: conn} do
      node = node_fixture(%{subject: "english"})

      {:ok, lv, _html} = live(conn, ~p"/admin/knowledge/#{node.id}")

      # 下拉框本就不含自身，这里绕过表单直接打事件验证服务端防御
      html =
        render_hook(lv, "add_edge", %{
          "edge" => %{"direction" => "incoming", "node_id" => to_string(node.id)}
        })

      assert html =~ "不能与自身建立先修关系"
      assert Knowledge.get_node!(node.id).incoming_edges == []
    end
  end
end
