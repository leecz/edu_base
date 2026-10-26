defmodule EduBaseWeb.ArticlesLiveTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.AccountsFixtures
  import EduBase.ArticlesFixtures

  alias EduBase.Cognitive

  describe "index" do
    test "lists published articles and hides drafts", %{conn: conn} do
      published = article_fixture(%{title: "Published One"})
      draft = article_fixture(%{title: "Draft One", published: false})

      {:ok, lv, _html} = live(conn, ~p"/articles")

      assert has_element?(lv, "#article-#{published.id}", "Published One")
      refute has_element?(lv, "#article-#{draft.id}")
    end

    test "filters by subject", %{conn: conn} do
      en = article_fixture(%{subject: "english", title: "English One"})
      zh = article_fixture(%{subject: "chinese", title: "语文文章"})

      {:ok, lv, _html} = live(conn, ~p"/articles?subject=chinese")
      refute has_element?(lv, "#article-#{en.id}")
      assert has_element?(lv, "#article-#{zh.id}")
    end

    test "shows dictation badge only when enabled", %{conn: conn} do
      with_d = article_fixture(%{dictation_enabled: true})
      without_d = article_fixture(%{dictation_enabled: false})

      {:ok, _lv, html} = live(conn, ~p"/articles")
      doc = LazyHTML.from_fragment(html)

      assert doc
             |> LazyHTML.query("#article-#{with_d.id}")
             |> LazyHTML.text() =~ "可默写"

      refute doc
             |> LazyHTML.query("#article-#{without_d.id}")
             |> LazyHTML.text() =~ "可默写"
    end
  end

  describe "show" do
    test "renders markdown content", %{conn: conn} do
      article = article_fixture(%{title: "Markdown 文", content: "# 章节\n\n**重点**内容"})

      {:ok, lv, _html} = live(conn, ~p"/articles/#{article.id}")

      assert has_element?(lv, "#article-content h1", "章节")
      assert has_element?(lv, "#article-content strong", "重点")
    end

    test "draft articles are 404", %{conn: conn} do
      draft = article_fixture(%{published: false})

      assert_raise Ecto.NoResultsError, fn ->
        live(conn, ~p"/articles/#{draft.id}")
      end
    end

    test "dictation button follows the flag", %{conn: conn} do
      with_d = article_fixture(%{dictation_enabled: true})
      without_d = article_fixture(%{dictation_enabled: false})

      {:ok, lv, _html} = live(conn, ~p"/articles/#{with_d.id}")
      assert has_element?(lv, "#dictation-link")

      {:ok, lv, _html} = live(conn, ~p"/articles/#{without_d.id}")
      refute has_element?(lv, "#dictation-link")
    end
  end

  describe "加入学习" do
    test "anonymous users see no learn button", %{conn: conn} do
      article = article_fixture()

      {:ok, lv, _html} = live(conn, ~p"/articles/#{article.id}")
      refute has_element?(lv, "#learn-btn-article")
    end

    test "logged-in user toggles learning", %{conn: conn} do
      user = user_fixture()
      conn = log_in_user(conn, user)
      article = article_fixture(%{title: "学习的文章", summary: "摘要"})
      ref_key = to_string(article.id)

      {:ok, lv, _html} = live(conn, ~p"/articles/#{article.id}")

      lv |> element("#learn-btn-article") |> render_click()
      assert Cognitive.learning?(user, "article", ref_key)

      item = EduBase.Study.get_item("article", ref_key)
      assert item.content_payload["title"] == "学习的文章"
      assert item.content_payload["subject"] == "english"

      lv |> element("#learn-btn-article") |> render_click()
      refute Cognitive.learning?(user, "article", ref_key)
    end
  end

  describe "dictation page" do
    test "renders the dictation app with sentences from markdown", %{conn: conn} do
      article =
        article_fixture(%{
          dictation_enabled: true,
          content: "# Day\n\nI get up early. Then I read."
        })

      {:ok, lv, _html} = live(conn, ~p"/articles/#{article.id}/dictation")

      assert has_element?(lv, "#dictation-app[data-sentences]")
      assert has_element?(lv, "#dictation-app [data-words]")

      sentences =
        lv
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#dictation-app")
        |> LazyHTML.attribute("data-sentences")
        |> hd()
        |> Jason.decode!()

      assert [%{"english" => "Day"}, %{"english" => "I get up early."} | _] = sentences
    end

    test "redirects when dictation is disabled", %{conn: conn} do
      article = article_fixture(%{dictation_enabled: false})

      assert {:error, {:live_redirect, %{to: to}}} =
               live(conn, ~p"/articles/#{article.id}/dictation")

      assert to == ~p"/articles/#{article.id}"
    end

    test "draft articles are 404", %{conn: conn} do
      draft = article_fixture(%{published: false, dictation_enabled: true})

      assert_raise Ecto.NoResultsError, fn ->
        live(conn, ~p"/articles/#{draft.id}/dictation")
      end
    end
  end
end
