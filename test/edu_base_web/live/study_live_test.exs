defmodule EduBaseWeb.StudyLive.StudyFlowTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.CoursesFixtures

  alias EduBase.Repo
  alias EduBase.Study

  describe "dictation reporting" do
    setup :register_and_log_in_user

    test "logged-in dictation creates a session and records attempts", %{
      conn: conn,
      user: user
    } do
      book = book_fixture()
      lesson = lesson_fixture(book)

      {:ok, lv, _html} =
        live(conn, ~p"/courses/#{book.id}/lessons/#{lesson.id}/dictation")

      user_id = user.id

      assert [%{user_id: ^user_id, mode: "dictation", status: "active"}] =
               Repo.all(Study.Session)

      lv
      |> render_hook("sentence_done", %{
        "index" => 0,
        "english" => "Excuse me!",
        "user_input" => "Excuse me!",
        "mistakes" => 0,
        "hints" => 0,
        "skipped" => false,
        "duration_ms" => 3000,
        "word_count" => 2
      })

      [attempt] = Repo.all(Study.Attempt)
      assert attempt.user_id == user.id
      assert attempt.rating == 4
      assert attempt.is_correct
      assert attempt.evaluation_detail["english"] == "Excuse me!"

      render_hook(lv, "finish", %{})

      assert Repo.get!(Study.Session, attempt.study_session_id).status == "completed"
    end

    test "lesson page shows the last dictation result badge", %{conn: conn, user: user} do
      book = book_fixture()
      lesson = lesson_fixture(book)
      {:ok, item} = Study.upsert_item("nce_lesson", to_string(lesson.id))
      {:ok, session} = Study.start_session(user, "dictation", "english")

      Study.record_attempt(session, user, item, %{}, %{
        mistakes: 0,
        hints: 0,
        duration_ms: 100,
        word_count: 1
      })

      {:ok, lv, _html} = live(conn, ~p"/courses/#{book.id}/lessons/#{lesson.id}")

      assert has_element?(lv, "#last-result", "对 1/1")
    end
  end

  test "anonymous dictation does not persist anything", %{conn: conn} do
    book = book_fixture()
    lesson = lesson_fixture(book)

    {:ok, lv, _html} = live(conn, ~p"/courses/#{book.id}/lessons/#{lesson.id}/dictation")

    lv
    |> render_hook("sentence_done", %{
      "index" => 0,
      "english" => "Excuse me!",
      "user_input" => "Excuse me!",
      "mistakes" => 0,
      "hints" => 0,
      "skipped" => false,
      "duration_ms" => 3000,
      "word_count" => 2
    })

    assert Repo.aggregate(Study.Session, :count) == 0
    assert Repo.aggregate(Study.Attempt, :count) == 0
  end

  describe "session history pages" do
    setup :register_and_log_in_user

    test "lists sessions with stats", %{conn: conn, user: user} do
      {:ok, item} = Study.upsert_item("nce_lesson", "1")
      {:ok, session} = Study.start_session(user, "dictation", "english")

      Study.record_attempt(session, user, item, %{}, %{
        mistakes: 0,
        hints: 0,
        duration_ms: 100,
        word_count: 1
      })

      {:ok, lv, _html} = live(conn, ~p"/study/sessions")

      assert has_element?(lv, "#session-#{session.id}", "默写")
      assert has_element?(lv, "#session-#{session.id}", "答对 1/1")
    end

    test "shows attempt details", %{conn: conn, user: user} do
      {:ok, item} = Study.upsert_item("nce_lesson", "1")
      {:ok, session} = Study.start_session(user, "dictation", "english")

      Study.record_attempt(
        session,
        user,
        item,
        %{user_input: "Excuse me", evaluation_detail: %{"index" => 0, "english" => "Excuse me!"}},
        %{mistakes: 1, hints: 0, duration_ms: 4500, word_count: 2}
      )

      {:ok, lv, _html} = live(conn, ~p"/study/sessions/#{session.id}")

      assert has_element?(lv, "#attempt-list li", "Excuse me!")
      assert has_element?(lv, "#attempt-list li", "Excuse me")
      assert has_element?(lv, "#attempt-list li", "困难")
    end

    test "other users' sessions are not accessible", %{conn: conn} do
      other = EduBase.AccountsFixtures.user_fixture()
      {:ok, session} = Study.start_session(other, "dictation", "english")

      assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/study/sessions/#{session.id}") end
    end
  end

  test "history pages require login", %{conn: conn} do
    {:error, {:redirect, %{to: path}}} = live(conn, ~p"/study/sessions")
    assert path =~ "/users/log-in"
  end
end
