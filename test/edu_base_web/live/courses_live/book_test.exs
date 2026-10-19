defmodule EduBaseWeb.CoursesLive.BookTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.CoursesFixtures

  test "entering a book opens its first lesson directly", %{conn: conn} do
    book = book_fixture()
    lesson_fixture(book, %{title: "003&004.Sorry, Sir", position: 2})
    lesson_fixture(book, %{title: "001&002.Excuse Me", position: 1})

    {:ok, lv, _html} = live(conn, ~p"/courses/#{book.id}")

    assert has_element?(lv, "h1", "Excuse Me")
    assert has_element?(lv, "#sentence-audio")
    assert has_element?(lv, "#sentence-list li[data-idx='0']", "Excuse me!")
  end

  test "sidebar lists lessons in position order", %{conn: conn} do
    book = book_fixture()
    lesson_fixture(book, %{title: "003&004.Sorry, Sir", position: 2})
    lesson_fixture(book, %{title: "001&002.Excuse Me", position: 1})

    {:ok, lv, _html} = live(conn, ~p"/courses/#{book.id}")

    assert has_element?(lv, "#lesson-sidebar")

    titles =
      lv
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#lesson-list a span.font-medium")
      |> Enum.map(&LazyHTML.text/1)
      |> Enum.map(&String.trim/1)

    assert titles == ["Excuse Me", "Sorry, Sir"]
  end

  test "clicking a lesson in the sidebar patches the content panel", %{conn: conn} do
    book = book_fixture()
    lesson_fixture(book, %{title: "Excuse Me", position: 1})
    second = lesson_fixture(book, %{title: "Sorry, Sir", position: 2})

    {:ok, lv, _html} = live(conn, ~p"/courses/#{book.id}")

    lv |> element("#lesson-#{second.id}") |> render_click()

    assert_patch(lv, ~p"/courses/#{book.id}/lessons/#{second.id}")
    assert has_element?(lv, "h1", "Sorry, Sir")
  end

  test "lesson view shows player controls and sentences", %{conn: conn} do
    book = book_fixture()
    lesson = lesson_fixture(book, %{title: "Excuse Me"})

    {:ok, lv, _html} = live(conn, ~p"/courses/#{book.id}/lessons/#{lesson.id}")

    assert has_element?(lv, "[data-sentences]")
    assert has_element?(lv, "#sentence-audio[src='https://example.com/audio.mp3']")
    assert has_element?(lv, "#toggle-translation")
    assert has_element?(lv, "#toggle-loop")
    assert has_element?(lv, "#toggle-speed")
    assert has_element?(lv, "#sentence-list li[data-idx='0']", "打扰一下！")
    assert has_element?(lv, "#sentence-list li[data-idx='1']", "Yes?")
  end

  test "sidebar can be collapsed and reopened", %{conn: conn} do
    book = book_fixture()
    lesson_fixture(book)

    {:ok, lv, _html} = live(conn, ~p"/courses/#{book.id}")

    assert has_element?(lv, "#lesson-sidebar")

    lv |> element("#sidebar-toggle") |> render_click()
    refute has_element?(lv, "#lesson-sidebar")

    lv |> element("#sidebar-toggle") |> render_click()
    assert has_element?(lv, "#lesson-sidebar")
  end

  test "book without lessons shows an import hint", %{conn: conn} do
    book = book_fixture()

    {:ok, lv, _html} = live(conn, ~p"/courses/#{book.id}")

    assert has_element?(lv, "#sidebar-toggle")
    refute has_element?(lv, "#sentence-audio")
  end
end
