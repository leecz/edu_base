defmodule EduBaseWeb.HomeLiveTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.AccountsFixtures

  test "renders for anonymous users without redirecting to login", %{conn: conn} do
    {:ok, _lv, html} = live(conn, ~p"/")

    assert html =~ "你好！"
    assert html =~ "中文词典"
    assert html =~ "高等数学"
    assert html =~ ~r/<a[^>]+href="\/advanced-math"[^>]*>/
    assert html =~ "雅思词汇"
  end

  test "greets the logged-in user", %{conn: conn} do
    user = user_fixture(%{display_name: "小明"})

    {:ok, _lv, html} =
      conn
      |> log_in_user(user)
      |> live(~p"/")

    assert html =~ "小明"
  end
end
