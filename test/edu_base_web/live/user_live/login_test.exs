defmodule EduBaseWeb.UserLive.LoginTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.AccountsFixtures

  describe "login page" do
    test "renders login page", %{conn: conn} do
      {:ok, lv, html} = live(conn, ~p"/users/log-in")

      assert html =~ "登录"
      assert has_element?(lv, "#login_form_password")
    end
  end

  describe "user login - password" do
    test "redirects if user logs in with valid credentials", %{conn: conn} do
      user = user_fixture()

      {:ok, lv, _html} = live(conn, ~p"/users/log-in")

      form =
        form(lv, "#login_form_password",
          user: %{username: user.username, password: valid_user_password(), remember_me: true}
        )

      conn = submit_form(form, conn)

      assert redirected_to(conn) == ~p"/"
    end

    test "redirects to login page with a flash error if credentials are invalid", %{
      conn: conn
    } do
      {:ok, lv, _html} = live(conn, ~p"/users/log-in")

      form =
        form(lv, "#login_form_password", user: %{username: "missing", password: "invalid123"})

      conn = submit_form(form, conn)

      assert Phoenix.Flash.get(conn.assigns.flash, :error) == "用户名或密码错误。"
      assert redirected_to(conn) == ~p"/users/log-in"
    end
  end

  describe "login navigation" do
    test "redirects to home when already logged in via conn", %{conn: conn} do
      user = user_fixture()

      # login through the controller
      conn =
        post(conn, ~p"/users/log-in", %{
          "user" => %{"username" => user.username, "password" => valid_user_password()}
        })

      assert redirected_to(conn) == ~p"/"

      # visiting the login page while logged in still renders (it offers reauthentication)
      {:ok, _lv, html} = conn |> recycle() |> log_in_user(user) |> live(~p"/users/log-in")
      assert html =~ "重新输入密码"
    end
  end
end
