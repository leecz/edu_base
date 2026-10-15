defmodule EduBaseWeb.CoursesLive.DictationTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.CoursesFixtures

  test "lesson page links to the dictation page", %{conn: conn} do
    book = book_fixture()
    lesson = lesson_fixture(book, %{title: "Excuse Me"})

    {:ok, lv, _html} = live(conn, ~p"/courses/#{book.id}/lessons/#{lesson.id}")

    {:ok, _lv, html} =
      lv |> element("#dictation-link") |> render_click() |> follow_redirect(conn)

    assert html =~ "默写练习"
  end

  test "dictation page renders the app container with sentence data", %{conn: conn} do
    book = book_fixture()
    lesson = lesson_fixture(book)

    {:ok, lv, _html} = live(conn, ~p"/courses/#{book.id}/lessons/#{lesson.id}/dictation")

    assert has_element?(lv, "#dictation-app[data-sentences]")
    assert has_element?(lv, "#dictation-app [data-cn]")
    assert has_element?(lv, "#dictation-app [data-words]")
    assert has_element?(lv, "#dictation-app [data-hint]")
    assert has_element?(lv, "#dictation-app [data-skip]")

    sentences =
      lv
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#dictation-app")
      |> LazyHTML.attribute("data-sentences")
      |> hd()
      |> Jason.decode!()

    assert [%{"english" => "Excuse me!", "chinese" => "打扰一下！"} | _] = sentences
  end
end
