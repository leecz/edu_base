defmodule EduBaseWeb.Admin.UserLive.IndexTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.AccountsFixtures

  alias EduBase.Accounts

  describe "access control" do
    test "redirects anonymous users to login", %{conn: conn} do
      assert {:error, {:redirect, %{to: to}}} = live(conn, ~p"/admin/users")
      assert to == ~p"/users/log-in"
    end

    test "redirects students away from the admin area", %{conn: conn} do
      conn = log_in_user(conn, user_fixture())

      assert {:error, {:redirect, %{to: to, flash: flash}}} = live(conn, ~p"/admin/users")
      assert to == ~p"/"
      assert %{"error" => "只有管理员可以访问该页面。"} = flash
    end

    test "renders for admins", %{conn: conn} do
      {:ok, lv, _html} =
        conn
        |> log_in_user(admin_fixture())
        |> live(~p"/admin/users")

      assert has_element?(lv, "#create-user-form")
      assert has_element?(lv, "#users-table")
    end
  end

  describe "account management" do
    setup %{conn: conn} do
      admin = admin_fixture()
      %{conn: log_in_user(conn, admin), admin: admin}
    end

    test "create form lives in a drawer that opens and closes", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admin/users")

      # 默认关闭：面板移出屏幕右侧
      assert has_element?(lv, "#create-drawer-panel.translate-x-full")

      lv |> element("#open-create-drawer") |> render_click()
      assert has_element?(lv, "#create-drawer-panel.translate-x-0")
      assert has_element?(lv, "#create-user-form")

      lv |> element("#close-create-drawer") |> render_click()
      assert has_element?(lv, "#create-drawer-panel.translate-x-full")

      lv |> element("#open-create-drawer") |> render_click()
      lv |> element("#create-drawer-overlay") |> render_click()
      assert has_element?(lv, "#create-drawer-panel.translate-x-full")
    end

    test "creates a student account and reveals the generated password", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admin/users")

      lv |> element("#open-create-drawer") |> render_click()

      lv
      |> form("#create-user-form",
        user: %{username: "xiaoming", display_name: "小明", role: "student"}
      )
      |> render_submit()

      assert has_element?(lv, "#revealed-password")
      # 创建成功后 drawer 自动关闭
      assert has_element?(lv, "#create-drawer-panel.translate-x-full")

      user = Accounts.get_user_by_username("xiaoming")
      assert user.role == "student"
      assert user.display_name == "小明"
      assert user.active
      assert Accounts.get_user_by_username_and_password("xiaoming", revealed_password(lv))
    end

    test "shows validation errors for a duplicate username", %{conn: conn} do
      user_fixture(%{username: "taken"})
      {:ok, lv, _html} = live(conn, ~p"/admin/users")

      lv |> element("#open-create-drawer") |> render_click()

      result =
        lv
        |> form("#create-user-form", user: %{username: "taken", role: "student"})
        |> render_submit()

      assert result =~ "has already been taken"
      # 校验失败时 drawer 保持打开，便于修正
      assert has_element?(lv, "#create-drawer-panel.translate-x-0")
    end

    test "deactivates and reactivates a user", %{conn: conn} do
      user = user_fixture(%{username: "xiaohong"})
      token = Accounts.generate_user_session_token(user)
      {:ok, lv, _html} = live(conn, ~p"/admin/users")

      lv |> element("#toggle-active-#{user.id}") |> render_click()

      refute Accounts.get_user!(user.id).active
      refute Accounts.get_user_by_session_token(token)

      lv |> element("#toggle-active-#{user.id}") |> render_click()

      assert Accounts.get_user!(user.id).active
    end

    test "does not allow deactivating the current admin", %{conn: conn, admin: admin} do
      {:ok, lv, _html} = live(conn, ~p"/admin/users")

      refute has_element?(lv, "#toggle-active-#{admin.id}")
      assert Accounts.get_user!(admin.id).active
    end

    test "resets a user's password and invalidates sessions", %{conn: conn} do
      user = user_fixture(%{username: "xiaolan"})
      token = Accounts.generate_user_session_token(user)
      {:ok, lv, _html} = live(conn, ~p"/admin/users")

      lv |> element("#reset-password-#{user.id}") |> render_click()

      assert has_element?(lv, "#revealed-password")
      refute Accounts.get_user_by_session_token(token)
      refute Accounts.get_user_by_username_and_password("xiaolan", valid_user_password())
      assert Accounts.get_user_by_username_and_password("xiaolan", revealed_password(lv))
    end
  end

  defp revealed_password(lv) do
    html = render(lv)

    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.query_by_id("revealed-password")
    |> LazyHTML.text()
    |> String.trim()
  end
end
