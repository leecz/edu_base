defmodule EduBaseWeb.UserLive.Login do
  use EduBaseWeb, :live_view

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto max-w-sm space-y-4">
        <div class="text-center">
          <.header>
            <p>登录</p>
            <:subtitle>
              <%= if @current_scope do %>
                为继续操作，请重新输入密码验证身份。
              <% else %>
                请输入用户名和密码登录。没有账号？请联系管理员创建。
              <% end %>
            </:subtitle>
          </.header>
        </div>

        <.form
          for={@form}
          id="login_form_password"
          action={~p"/users/log-in"}
          phx-submit="submit_password"
          phx-trigger-action={@trigger_submit}
        >
          <.input
            readonly={!!@current_scope}
            field={@form[:username]}
            type="text"
            label="用户名"
            autocomplete="username"
            spellcheck="false"
            required
            phx-mounted={JS.focus()}
          />
          <.input
            field={@form[:password]}
            type="password"
            label="密码"
            autocomplete="current-password"
            spellcheck="false"
            required
          />
          <.button class="w-full mt-2" variant="primary" name={@form[:remember_me].name} value="true">
            登录并保持登录状态 <span aria-hidden="true">→</span>
          </.button>
          <.button class="w-full mt-2">
            仅本次登录
          </.button>
        </.form>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    username =
      Phoenix.Flash.get(socket.assigns.flash, :username) ||
        get_in(socket.assigns, [:current_scope, Access.key(:user), Access.key(:username)])

    form = to_form(%{"username" => username}, as: "user")

    {:ok, assign(socket, form: form, trigger_submit: false)}
  end

  @impl true
  def handle_event("submit_password", _params, socket) do
    {:noreply, assign(socket, :trigger_submit, true)}
  end
end
