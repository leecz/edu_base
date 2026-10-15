defmodule EduBaseWeb.ReviewLiveTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.CoursesFixtures

  alias EduBase.Cognitive
  alias EduBase.Cognitive.ItemMemory
  alias EduBase.Repo
  alias EduBase.Study

  defp learn_due(user, type, ref_key, payload) do
    {:ok, :added} = Cognitive.toggle_item(user, type, ref_key, payload)
    item = Study.get_item(type, ref_key)

    user
    |> Cognitive.get_memory(item)
    |> ItemMemory.changeset(%{
      next_review_at: DateTime.add(DateTime.utc_now(), -3600, :second)
    })
    |> Repo.update!()

    item
  end

  describe "/review" do
    setup :register_and_log_in_user

    test "requires login" do
      conn = build_conn()
      assert {:error, {:redirect, %{to: path}}} = live(conn, ~p"/review")
      assert path =~ "/users/log-in"
    end

    test "shows an empty state when nothing is due", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/review")
      assert has_element?(lv, "#review-empty")
    end

    test "flip and rate a due card, then the queue empties", %{conn: conn, user: user} do
      learn_due(user, "english_word", "apple", %{
        "word" => "apple",
        "phonetic" => "ˈæpl",
        "translation" => "n. 苹果"
      })

      {:ok, lv, _html} = live(conn, ~p"/review")

      assert has_element?(lv, "#flip-card")
      refute has_element?(lv, "#rate-4")

      lv |> element("#flip-card") |> render_click()
      assert has_element?(lv, "#rate-4")

      lv |> element("#rate-4") |> render_click()
      assert has_element?(lv, "#review-empty")

      memory = Repo.one(ItemMemory)
      assert memory.reps == 1
      assert DateTime.compare(memory.next_review_at, DateTime.utc_now()) == :gt
    end

    test "nce_lesson cards link to dictation instead of self-rating", %{
      conn: conn,
      user: user
    } do
      book = book_fixture()
      lesson = lesson_fixture(book)

      learn_due(user, "nce_lesson", to_string(lesson.id), %{
        "title" => lesson.title,
        "book" => book.title,
        "book_id" => book.id
      })

      {:ok, lv, _html} = live(conn, ~p"/review")

      assert has_element?(
               lv,
               ~s(#go-dictation[href="/courses/#{book.id}/lessons/#{lesson.id}/dictation"])
             )

      refute has_element?(lv, "#flip-card")
    end
  end

  describe "加入学习按钮" do
    setup :register_and_log_in_user

    test "lesson page toggles the lesson in and out of learning", %{conn: conn, user: user} do
      book = book_fixture()
      lesson = lesson_fixture(book)

      {:ok, lv, _html} = live(conn, ~p"/courses/#{book.id}/lessons/#{lesson.id}")

      lv |> element("#learn-btn-nce_lesson", "加入学习") |> render_click()
      assert Cognitive.learning?(user, "nce_lesson", to_string(lesson.id))
      assert has_element?(lv, "#learn-btn-nce_lesson", "移出学习")

      lv |> element("#learn-btn-nce_lesson", "移出学习") |> render_click()
      refute Cognitive.learning?(user, "nce_lesson", to_string(lesson.id))
    end

    test "anonymous visitors never see the learn button", %{conn: _conn} do
      book = book_fixture()
      lesson = lesson_fixture(book)

      {:ok, lv, _html} = live(build_conn(), ~p"/courses/#{book.id}/lessons/#{lesson.id}")
      refute has_element?(lv, "#learn-btn-nce_lesson")
    end
  end

  describe "默写完成同步课文记忆" do
    setup :register_and_log_in_user

    test "finish advances the lesson memory by the average rating", %{
      conn: conn,
      user: user
    } do
      book = book_fixture()
      lesson = lesson_fixture(book)

      {:ok, :added} =
        Cognitive.toggle_item(user, "nce_lesson", to_string(lesson.id), %{
          "title" => lesson.title,
          "book" => book.title,
          "book_id" => book.id
        })

      {:ok, lv, _html} =
        live(conn, ~p"/courses/#{book.id}/lessons/#{lesson.id}/dictation")

      render_hook(lv, "sentence_done", %{
        "index" => 0,
        "english" => "Excuse me!",
        "user_input" => "Excuse me!",
        "mistakes" => 0,
        "hints" => 0,
        "skipped" => false,
        "duration_ms" => 3000,
        "word_count" => 2
      })

      render_hook(lv, "finish", %{})

      item = Study.get_item("nce_lesson", to_string(lesson.id))
      memory = Cognitive.get_memory(user, item)

      assert memory.reps == 1
      assert memory.last_reviewed_at
      assert DateTime.compare(memory.next_review_at, DateTime.utc_now()) == :gt
    end

    test "finish without learning the lesson leaves no memory", %{conn: conn, user: user} do
      book = book_fixture()
      lesson = lesson_fixture(book)

      {:ok, lv, _html} =
        live(conn, ~p"/courses/#{book.id}/lessons/#{lesson.id}/dictation")

      render_hook(lv, "finish", %{})

      item = Study.get_item("nce_lesson", to_string(lesson.id))
      assert Cognitive.get_memory(user, item) == nil
    end
  end
end
