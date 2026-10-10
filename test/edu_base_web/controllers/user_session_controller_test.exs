defmodule EduBaseWeb.UserSessionControllerTest do
  use EduBaseWeb.ConnCase, async: true

  import EduBase.AccountsFixtures
  alias EduBase.Accounts

  setup do
    %{user: user_fixture()}
  end

  describe "POST /users/log-in - username and password" do
    test "logs the user in", %{conn: conn, user: user} do
      conn =
        post(conn, ~p"/users/log-in", %{
          "user" => %{"username" => user.username, "password" => valid_user_password()}
        })

      assert get_session(conn, :user_token)
      assert redirected_to(conn) == ~p"/"

      # Now do a logged in request and assert on the menu
      conn = get(conn, ~p"/")
      response = html_response(conn, 200)
      assert response =~ user.username
      assert response =~ ~p"/users/settings"
      assert response =~ ~p"/users/log-out"
    end

    test "logs the user in with remember me", %{conn: conn, user: user} do
      conn =
        post(conn, ~p"/users/log-in", %{
          "user" => %{
            "username" => user.username,
            "password" => valid_user_password(),
            "remember_me" => "true"
          }
        })

      assert conn.resp_cookies["_edu_base_web_user_remember_me"]
      assert redirected_to(conn) == ~p"/"
    end

    test "logs the user in with return to", %{conn: conn, user: user} do
      conn =
        conn
        |> init_test_session(user_return_to: "/foo/bar")
        |> post(~p"/users/log-in", %{
          "user" => %{
            "username" => user.username,
            "password" => valid_user_password()
          }
        })

      assert redirected_to(conn) == "/foo/bar"
      assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "欢迎回来！"
    end

    test "redirects to login page with invalid credentials", %{conn: conn, user: user} do
      conn =
        post(conn, ~p"/users/log-in", %{
          "user" => %{"username" => user.username, "password" => "invalid_password"}
        })

      assert Phoenix.Flash.get(conn.assigns.flash, :error) == "用户名或密码错误。"
      assert redirected_to(conn) == ~p"/users/log-in"
    end

    test "keeps the username in flash on failed login", %{conn: conn} do
      conn =
        post(conn, ~p"/users/log-in", %{
          "user" => %{"username" => "missing_user", "password" => "invalid_password"}
        })

      assert Phoenix.Flash.get(conn.assigns.flash, :username) == "missing_user"
      assert redirected_to(conn) == ~p"/users/log-in"
    end

    test "rejects deactivated users with a hint", %{conn: conn, user: user} do
      {:ok, {_user, _tokens}} = Accounts.deactivate_user(user)

      conn =
        post(conn, ~p"/users/log-in", %{
          "user" => %{"username" => user.username, "password" => valid_user_password()}
        })

      assert Phoenix.Flash.get(conn.assigns.flash, :error) == "账号已被停用，请联系管理员。"
      refute get_session(conn, :user_token)
      assert redirected_to(conn) == ~p"/users/log-in"
    end
  end

  describe "POST /users/update-password" do
    test "updates the password and logs the user back in", %{conn: conn, user: user} do
      new_password = "new valid password"

      conn =
        conn
        |> log_in_user(user)
        |> post(~p"/users/update-password", %{
          "user" => %{
            "password" => new_password,
            "password_confirmation" => new_password
          }
        })

      assert redirected_to(conn) == ~p"/users/settings"
      assert get_session(conn, :user_token)
      assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "密码修改成功！"

      assert Accounts.get_user_by_username_and_password(user.username, new_password)
    end
  end

  describe "DELETE /users/log-out" do
    test "logs the user out", %{conn: conn, user: user} do
      conn = conn |> log_in_user(user) |> delete(~p"/users/log-out")
      assert redirected_to(conn) == ~p"/"
      refute get_session(conn, :user_token)
      assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "已退出登录。"
    end

    test "succeeds even if the user is not logged in", %{conn: conn} do
      conn = delete(conn, ~p"/users/log-out")
      assert redirected_to(conn) == ~p"/"
      refute get_session(conn, :user_token)
      assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "已退出登录。"
    end
  end
end
