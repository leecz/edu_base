defmodule EduBaseWeb.Admin.UserLive.Index do
  use EduBaseWeb, :live_view

  alias EduBase.Accounts
  alias EduBase.Accounts.User

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.header>
        账号管理
        <:subtitle>创建孩子账号、停用/启用账号、重置密码</:subtitle>
      </.header>

      <div :if={@revealed_password} class="mt-6 rounded-lg border border-success bg-success/10 p-4">
        <p class="font-semibold">账号 {@revealed_password.username} 的登录密码（仅显示这一次，请立即转告并妥善保存）：</p>
        <p class="mt-2 font-mono text-lg select-all" id="revealed-password">
          {@revealed_password.password}
        </p>
        <.button class="mt-3" phx-click="dismiss_password">我已保存</.button>
      </div>

      <div class="mt-8">
        <h2 class="text-lg font-semibold">创建账号</h2>
        <.form
          for={@create_form}
          id="create-user-form"
          phx-change="validate_create"
          phx-submit="create_user"
          class="mt-4 grid gap-4 sm:grid-cols-2"
        >
          <.input field={@create_form[:username]} type="text" label="用户名" required />
          <.input field={@create_form[:display_name]} type="text" label="昵称（可选）" />
          <.input
            field={@create_form[:role]}
            type="select"
            label="角色"
            options={[{"孩子", "student"}, {"管理员", "admin"}]}
          />
          <div class="flex items-end">
            <.button variant="primary" phx-disable-with="创建中...">创建并生成密码</.button>
          </div>
        </.form>
      </div>

      <div class="mt-10">
        <h2 class="text-lg font-semibold">全部账号</h2>
        <div class="mt-4 overflow-x-auto">
          <table class="table w-full" id="users-table">
            <thead>
              <tr>
                <th>用户名</th>
                <th>昵称</th>
                <th>角色</th>
                <th>状态</th>
                <th>操作</th>
              </tr>
            </thead>
            <tbody>
              <tr :for={user <- @users} id={"user-#{user.id}"}>
                <td class="font-medium">{user.username}</td>
                <td>{user.display_name}</td>
                <td>{if User.admin?(user), do: "管理员", else: "孩子"}</td>
                <td>
                  <span class={[
                    "badge",
                    if(user.active, do: "badge-success", else: "badge-ghost")
                  ]}>
                    {if user.active, do: "正常", else: "已停用"}
                  </span>
                </td>
                <td class="space-x-2">
                  <.button
                    id={"reset-password-#{user.id}"}
                    phx-click="reset_password"
                    phx-value-id={user.id}
                    data-confirm={"确定要重置 #{user.username} 的密码吗？其所有登录状态将失效。"}
                  >
                    重置密码
                  </.button>
                  <.button
                    :if={user.id != @current_scope.user.id}
                    id={"toggle-active-#{user.id}"}
                    phx-click="toggle_active"
                    phx-value-id={user.id}
                    data-confirm={
                      if(user.active,
                        do: "确定要停用 #{user.username} 吗？其将立即无法登录。",
                        else: "确定要启用 #{user.username} 吗？"
                      )
                    }
                  >
                    {if user.active, do: "停用", else: "启用"}
                  </.button>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:users, Accounts.list_users())
     |> assign(:revealed_password, nil)
     |> assign(:create_form, create_form(%{}))}
  end

  @impl true
  def handle_event("validate_create", %{"user" => params}, socket) do
    {:noreply, assign(socket, :create_form, create_form(params))}
  end

  def handle_event("create_user", %{"user" => params}, socket) do
    password = Accounts.generate_password()

    case Accounts.create_user(Map.put(params, "password", password)) do
      {:ok, user} ->
        {:noreply,
         socket
         |> assign(:users, Accounts.list_users())
         |> assign(:revealed_password, %{username: user.username, password: password})
         |> assign(:create_form, create_form(%{}))
         |> put_flash(:info, "账号 #{user.username} 创建成功。")}

      {:error, changeset} ->
        {:noreply, assign(socket, :create_form, to_form(changeset, as: :user))}
    end
  end

  def handle_event("reset_password", %{"id" => id}, socket) do
    user = Accounts.get_user!(id)
    password = Accounts.generate_password()

    {:ok, {_user, expired_tokens}} =
      Accounts.update_user_password(user, %{"password" => password})

    EduBaseWeb.UserAuth.disconnect_sessions(expired_tokens)

    {:noreply,
     socket
     |> assign(:users, Accounts.list_users())
     |> assign(:revealed_password, %{username: user.username, password: password})
     |> put_flash(:info, "已重置 #{user.username} 的密码。")}
  end

  def handle_event("toggle_active", %{"id" => id}, socket) do
    user = Accounts.get_user!(id)

    socket =
      if user.id == socket.assigns.current_scope.user.id do
        put_flash(socket, :error, "不能停用当前登录的管理员账号。")
      else
        if user.active do
          {:ok, {user, tokens}} = Accounts.deactivate_user(user)
          EduBaseWeb.UserAuth.disconnect_sessions(tokens)

          socket
          |> put_flash(:info, "已停用 #{user.username}。")
          |> assign(:revealed_password, nil)
        else
          {:ok, user} = Accounts.activate_user(user)
          put_flash(socket, :info, "已启用 #{user.username}。")
        end
      end

    {:noreply, assign(socket, :users, Accounts.list_users())}
  end

  def handle_event("dismiss_password", _params, socket) do
    {:noreply, assign(socket, :revealed_password, nil)}
  end

  defp create_form(params) do
    Accounts.change_user(%User{}, params, validate_unique: false)
    |> Map.put(:action, :validate)
    |> to_form(as: :user)
  end
end
