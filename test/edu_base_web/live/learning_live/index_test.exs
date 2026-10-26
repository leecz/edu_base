defmodule EduBaseWeb.LearningLive.IndexTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.CoursesFixtures

  alias EduBase.Cognitive
  alias EduBase.Cognitive.ItemMemory
  alias EduBase.Repo
  alias EduBase.Study

  defp learn(user, type, ref_key, payload, opts \\ []) do
    {:ok, :added} = Cognitive.toggle_item(user, type, ref_key, payload)
    item = Study.get_item(type, ref_key)

    if due = opts[:due] do
      offset = if due, do: -3600, else: 3 * 86400

      user
      |> Cognitive.get_memory(item)
      |> ItemMemory.changeset(%{
        next_review_at: DateTime.add(DateTime.utc_now(), offset, :second)
      })
      |> Repo.update!()
    end

    item
  end

  describe "/learning" do
    setup :register_and_log_in_user

    test "requires login" do
      assert {:error, {:redirect, %{to: path}}} = live(build_conn(), ~p"/learning")
      assert path =~ "/users/log-in"
    end

    test "shows an empty state with tool links", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/learning")
      assert has_element?(lv, "#learning-empty")
    end

    test "lists items grouped by type with status", %{conn: conn, user: user} do
      learn(user, "chinese_char", "永", %{"char" => "永", "pinyin" => "yǒng"}, due: true)

      learn(user, "english_word", "apple", %{
        "word" => "apple",
        "phonetic" => "ˈæpl"
      })

      {:ok, lv, _html} = live(conn, ~p"/learning")

      # 分组标题与条目
      assert has_element?(lv, "span", "汉字")
      assert has_element?(lv, "span", "单词")
      assert has_element?(lv, "#learning-item-#{Study.get_item("chinese_char", "永").id}", "永")

      assert has_element?(
               lv,
               "#learning-item-#{Study.get_item("english_word", "apple").id}",
               "apple"
             )

      # 到期项显示「去复习」入口与「今天到期」状态
      assert has_element?(lv, "#go-review")
      assert has_element?(lv, "span", "今天到期")
      assert has_element?(lv, "span", "明天复习")
    end

    test "removes an item from learning", %{conn: conn, user: user} do
      item = learn(user, "chinese_word", "学习", %{"word" => "学习"})

      {:ok, lv, _html} = live(conn, ~p"/learning")
      assert has_element?(lv, "#learning-item-#{item.id}")

      lv |> element("#remove-item-#{item.id}") |> render_click()

      refute has_element?(lv, "#learning-item-#{item.id}")
      assert has_element?(lv, "#learning-empty")
      refute Cognitive.learning?(user, "chinese_word", "学习")
    end

    test "nce_lesson cards link back to the lesson page", %{conn: conn, user: user} do
      book = book_fixture()
      lesson = lesson_fixture(book)

      learn(user, "nce_lesson", to_string(lesson.id), %{
        "title" => lesson.title,
        "book" => book.title,
        "book_id" => book.id
      })

      {:ok, lv, _html} = live(conn, ~p"/learning")

      assert has_element?(
               lv,
               ~s(a[href="/courses/#{book.id}/lessons/#{lesson.id}"])
             )
    end

    test "article items show the 文章 group and link to the article", %{conn: conn, user: user} do
      learn(user, "article", "456", %{
        "title" => "阅读材料",
        "subject" => "english",
        "summary" => "摘要"
      })

      {:ok, lv, _html} = live(conn, ~p"/learning")

      assert has_element?(lv, "span", "文章")
      assert has_element?(lv, "a", "阅读材料")
      assert has_element?(lv, ~s(a[href="/articles/456"]))
    end
  end
end
