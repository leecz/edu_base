defmodule EduBaseWeb.Admin.ArticleLiveTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.AccountsFixtures
  import EduBase.ArticlesFixtures

  alias EduBase.Articles

  describe "access control" do
    test "redirects anonymous users to login", %{conn: conn} do
      assert {:error, {:redirect, %{to: to}}} = live(conn, ~p"/admin/articles")
      assert to == ~p"/users/log-in"
    end

    test "redirects students away", %{conn: conn} do
      conn = log_in_user(conn, user_fixture())
      assert {:error, {:redirect, %{to: to}}} = live(conn, ~p"/admin/articles")
      assert to == ~p"/"
    end

    test "admin layout shows the 文章管理 menu item", %{conn: conn} do
      {:ok, lv, _html} = conn |> log_in_user(admin_fixture()) |> live(~p"/admin/articles")
      assert has_element?(lv, "a", "文章管理")
    end
  end

  describe "article list" do
    setup %{conn: conn} do
      %{conn: log_in_user(conn, admin_fixture())}
    end

    test "lists all articles including drafts, filters by subject", %{conn: conn} do
      en = article_fixture(%{subject: "english", title: "English A"})
      zh = article_fixture(%{subject: "chinese", title: "语文 A"})
      draft = article_fixture(%{published: false, title: "草稿 A"})

      {:ok, lv, _html} = live(conn, ~p"/admin/articles")
      assert has_element?(lv, "#article-#{en.id}", "English A")
      assert has_element?(lv, "#article-#{zh.id}", "语文 A")
      assert has_element?(lv, "#article-#{draft.id}", "草稿")

      {:ok, lv, _html} = live(conn, ~p"/admin/articles?subject=chinese")
      refute has_element?(lv, "#article-#{en.id}")
      assert has_element?(lv, "#article-#{zh.id}")
    end

    test "creates, edits and deletes an article", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admin/articles")

      refute has_element?(lv, "#article-drawer")
      lv |> element("#new-article") |> render_click()
      assert has_element?(lv, "#article-drawer", "新建文章")

      lv
      |> form("#article-form",
        article: %{
          title: "新文章",
          subject: "english",
          summary: "摘要",
          content: "# 你好\n\nHello world.",
          dictation_enabled: "true",
          published: "true",
          position: "5"
        }
      )
      |> render_submit()

      article = Articles.list_all_articles() |> Enum.find(&(&1.title == "新文章"))
      assert article.dictation_enabled
      assert article.published
      assert article.position == 5
      assert has_element?(lv, "#article-#{article.id}", "新文章")

      lv |> element("#edit-#{article.id}") |> render_click()
      assert has_element?(lv, "#article-drawer", "编辑文章")

      lv
      |> form("#article-form", article: %{title: "改名文章", published: "false"})
      |> render_submit()

      assert Articles.get_article!(article.id).title == "改名文章"
      refute Articles.get_article!(article.id).published

      lv |> element("#delete-#{article.id}") |> render_click()
      refute has_element?(lv, "#article-#{article.id}")
      assert Articles.list_all_articles() |> Enum.find(&(&1.id == article.id)) == nil
    end

    test "shows validation errors", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admin/articles")

      lv |> element("#new-article") |> render_click()

      lv
      |> form("#article-form", article: %{title: "", content: "", subject: "english"})
      |> render_submit()

      assert render(lv) =~ "保存失败"
    end

    test "previews an article in a drawer without leaving the admin page", %{conn: conn} do
      article =
        article_fixture(%{title: "预览文章", content: "# 章节\n\n**加粗**正文", published: false})

      {:ok, lv, _html} = live(conn, ~p"/admin/articles")

      lv |> element("#view-#{article.id}") |> render_click()

      assert has_element?(lv, "#article-preview", "预览文章")
      assert has_element?(lv, "#article-preview", "草稿")
      assert has_element?(lv, "#article-preview-content h1", "章节")
      assert has_element?(lv, "#article-preview-content strong", "加粗")

      # 预览抽屉中直接切换到编辑表单
      lv |> element("#preview-edit") |> render_click()
      assert has_element?(lv, "#article-drawer", "编辑文章")
      refute has_element?(lv, "#article-preview")
    end
  end
end
