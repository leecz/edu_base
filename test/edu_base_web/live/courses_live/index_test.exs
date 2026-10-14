defmodule EduBaseWeb.CoursesLive.IndexTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.CoursesFixtures

  test "lists books with lesson counts", %{conn: conn} do
    book = book_fixture(%{title: "新概念英语 第一册"})
    lesson_fixture(book, %{title: "Lesson 1", position: 1})
    lesson_fixture(book, %{title: "Lesson 2", position: 2})

    {:ok, lv, _html} = live(conn, ~p"/courses")

    assert has_element?(lv, "#book-list")
    assert has_element?(lv, "#book-#{book.id}", "新概念英语 第一册")
    assert has_element?(lv, "#book-#{book.id}", "2 篇课文")
  end

  test "navigates to the book page", %{conn: conn} do
    book = book_fixture()

    {:ok, lv, _html} = live(conn, ~p"/courses")

    {:ok, _lv, html} =
      lv |> element("#book-#{book.id}") |> render_click() |> follow_redirect(conn)

    assert html =~ book.title
  end
end
