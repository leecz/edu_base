defmodule EduBase.ArticlesFixtures do
  @moduledoc false

  def article_fixture(attrs \\ %{}) do
    {:ok, article} =
      attrs
      |> Enum.into(%{
        title: "测试文章 #{System.unique_integer([:positive])}",
        summary: "一篇测试文章",
        content: "# Hello\n\nThis is a test. It has two sentences.\n\n- cat\n- dog",
        subject: "english"
      })
      |> EduBase.Articles.create_article()

    article
  end
end
