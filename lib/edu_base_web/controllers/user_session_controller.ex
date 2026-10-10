defmodule EduBaseWeb.UserSessionController do
  use EduBaseWeb, :controller

  alias EduBase.Accounts
  alias EduBaseWeb.UserAuth

  def create(conn, %{"user" => user_params}) do
    %{"username" => username, "password" => password} = user_params

    case Accounts.get_user_by_username_and_password(username, password) do
      %Accounts.User{active: true} = user ->
        conn
        |> put_flash(:info, "欢迎回来！")
        |> UserAuth.log_in_user(user, user_params)

      %Accounts.User{} ->
        conn
        |> put_flash(:error, "账号已被停用，请联系管理员。")
        |> redirect(to: ~p"/users/log-in")

      nil ->
        conn
        |> put_flash(:error, "用户名或密码错误。")
        |> put_flash(:username, String.slice(username, 0, 160))
        |> redirect(to: ~p"/users/log-in")
    end
  end

  def update_password(conn, %{"user" => user_params} = params) do
    user = conn.assigns.current_scope.user
    true = Accounts.sudo_mode?(user)
    {:ok, {_user, expired_tokens}} = Accounts.update_user_password(user, user_params)

    # disconnect all existing LiveViews with old sessions
    UserAuth.disconnect_sessions(expired_tokens)

    conn
    |> put_session(:user_return_to, ~p"/users/settings")
    |> put_flash(:info, "密码修改成功！")
    |> UserAuth.log_in_user(user, params["user"] || %{})
  end

  def delete(conn, _params) do
    conn
    |> put_flash(:info, "已退出登录。")
    |> UserAuth.log_out_user()
  end
end
