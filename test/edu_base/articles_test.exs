defmodule EduBase.ArticlesTest do
  use EduBase.DataCase, async: true

  import EduBase.ArticlesFixtures

  alias EduBase.Articles

  describe "CRUD" do
    test "create_article/1 with valid attrs" do
      assert {:ok, article} =
               Articles.create_article(%{
                 title: "My Article",
                 content: "# Hi\n\nSome text.",
                 subject: "english",
                 dictation_enabled: true,
                 published: false,
                 position: 3
               })

      assert article.title == "My Article"
      assert article.dictation_enabled == true
      assert article.published == false
      assert article.position == 3
    end

    test "create_article/1 requires title, content and a valid subject" do
      assert {:error, changeset} = Articles.create_article(%{})
      assert %{title: _, content: _, subject: _} = errors_on(changeset)

      assert {:error, changeset} =
               Articles.create_article(%{title: "t", content: "c", subject: "pe"})

      assert %{subject: _} = errors_on(changeset)
    end

    test "list_articles/1 only returns published, filtered by subject" do
      en = article_fixture(%{subject: "english"})
      zh = article_fixture(%{subject: "chinese"})
      draft = article_fixture(%{subject: "english", published: false})

      ids = Articles.list_articles() |> Enum.map(& &1.id)
      assert en.id in ids
      assert zh.id in ids
      refute draft.id in ids

      assert Articles.list_articles("chinese") |> Enum.map(& &1.id) == [zh.id]
      assert Articles.list_articles("nonsense") |> length() == 2
    end

    test "get_published_article!/1 raises for drafts" do
      draft = article_fixture(%{published: false})
      assert_raise Ecto.NoResultsError, fn -> Articles.get_published_article!(draft.id) end
    end

    test "update_article/2 and delete_article/1" do
      article = article_fixture()
      assert {:ok, updated} = Articles.update_article(article, %{title: "新标题"})
      assert updated.title == "新标题"

      assert {:ok, _} = Articles.delete_article(updated)
      assert_raise Ecto.NoResultsError, fn -> Articles.get_article!(article.id) end
    end
  end

  describe "render_markdown/1" do
    test "renders headings, emphasis and lists" do
      html = Articles.render_markdown("# 标题\n\n**加粗** 文本\n\n- 项目")

      assert html =~ "<h1>标题</h1>"
      assert html =~ "<strong>加粗</strong>"
      assert html =~ "<li>项目</li>"
    end

    test "sanitizes injected HTML" do
      html = Articles.render_markdown("正文 <script>alert(1)</script>")
      refute html =~ "<script>"
    end
  end

  describe "dictation_sentences/1" do
    test "strips markdown and splits sentences" do
      article = %Articles.Article{
        content: """
        # My Day

        I get up early. Then I **read** a book!

        - I like [cats](https://example.com).
        - Do you?

        > Good night.
        """
      }

      sentences = Articles.dictation_sentences(article)
      english = Enum.map(sentences, & &1["english"])

      assert "My Day" in english
      assert "I get up early." in english
      assert "Then I read a book!" in english
      assert "I like cats." in english
      assert "Do you?" in english
      assert "Good night." in english
      assert Enum.all?(sentences, &(&1["chinese"] == ""))
    end

    test "splits chinese sentences on 。！？" do
      article = %Articles.Article{content: "春天来了。花儿开了！真美啊？"}
      english = Articles.dictation_sentences(article) |> Enum.map(& &1["english"])

      assert english == ["春天来了。", "花儿开了！", "真美啊？"]
    end
  end
end
