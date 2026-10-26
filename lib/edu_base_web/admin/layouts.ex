defmodule EduBaseWeb.Admin.Layouts do
  @moduledoc """
  管理端布局：左侧固定菜单，右侧内容区。

  通过 live_session 的 `layout: {EduBaseWeb.Admin.Layouts, :app}` 挂载，
  管理页模板不再自行包 `<Layouts.app>`。flash 在此手动渲染
  （`<.flash_group>` 仅限 `EduBaseWeb.Layouts` 使用）。
  """
  use EduBaseWeb, :html

  alias EduBaseWeb.Admin

  @menu [
    {"知识点图谱", "/admin/knowledge", "hero-squares-2x2",
     [Admin.KnowledgeLive.Index, Admin.KnowledgeLive.Show]},
    {"文章管理", "/admin/articles", "hero-document-text", [Admin.ArticleLive.Index]},
    {"数学章节", "/admin/math", "hero-academic-cap", [Admin.MathLive.Index]},
    {"账号管理", "/admin/users", "hero-users", [Admin.UserLive.Index]},
    {"数据导入", "/admin/imports", "hero-arrow-down-tray", [Admin.ImportLive.Index]}
  ]

  def app(assigns) do
    assigns = assign(assigns, :menu, @menu)

    ~H"""
    <div class="min-h-screen bg-base-200 lg:flex">
      <aside class="lg:sticky lg:top-0 lg:flex lg:h-screen lg:w-60 lg:shrink-0 lg:flex-col lg:border-r lg:border-base-300 lg:bg-base-100">
        <div class="flex items-center justify-between px-5 py-4 lg:block">
          <.link navigate={~p"/admin/knowledge"} class="text-lg font-bold">管理后台</.link>
          <.link
            navigate={~p"/"}
            class="text-xs text-base-content/55 transition-colors hover:text-primary lg:mt-1 lg:block"
          >
            ← 返回站点
          </.link>
        </div>

        <nav class="flex gap-1 overflow-x-auto px-3 pb-3 lg:mt-4 lg:flex-col lg:overflow-visible lg:px-3 lg:pb-0">
          <.link
            :for={{label, path, icon, views} <- @menu}
            navigate={path}
            class={[
              "flex shrink-0 items-center gap-2.5 rounded-xl px-3 py-2.5 text-sm transition-colors",
              if(@socket.view in views,
                do: "bg-primary/10 font-semibold text-primary",
                else: "text-base-content/70 hover:bg-base-200/70"
              )
            ]}
          >
            <.icon name={icon} class="size-4" />
            {label}
          </.link>
        </nav>

        <div class="mt-auto hidden border-t border-base-300 px-5 py-4 text-xs text-base-content/50 lg:block">
          <%= if @current_scope && @current_scope.user do %>
            当前管理员：{@current_scope.user.username}
          <% end %>
        </div>
      </aside>

      <main class="min-w-0 flex-1 px-4 py-8 sm:px-6 lg:px-10">
        <div :for={{kind, msg} <- @flash} class={"alert mb-4 #{flash_class(kind)}"} role="alert">
          {msg}
        </div>
        {@inner_content}
      </main>
    </div>
    """
  end

  defp flash_class(:info), do: "alert-info"
  defp flash_class(:error), do: "alert-error"
  defp flash_class(_), do: "alert-info"
end
