defmodule EduBaseWeb.HomeLive do
  use EduBaseWeb, :live_view

  alias EduBase.Accounts.User

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="text-center">
        <.header>
          <%= if @current_scope && @current_scope.user do %>
            你好，{User.name(@current_scope.user)}！
          <% else %>
            你好！
          <% end %>
          <:subtitle>
            选择一个工具开始学习（无需登录；登录后可记录查词历史）
          </:subtitle>
        </.header>
      </div>

      <div class="mt-10 grid gap-6 sm:grid-cols-3">
        <.tool_card
          icon="hero-language"
          title="中文词典"
          description="查字、查词，观看笔顺动画"
          href={~p"/dictionary/cn"}
        />
        <.tool_card
          icon="hero-book-open"
          title="诗词"
          description="搜索历代诗词、名句"
          href={~p"/poetry"}
        />
        <.tool_card
          icon="hero-book-open"
          title="英文词典"
          description="查单词、词形变化、词频与考试标签"
          href={~p"/dictionary/en"}
        />
        <.tool_card
          icon="hero-speaker-wave"
          title="英语课程"
          description="新概念英语课文朗读、单句点读、中英对照"
          href={~p"/courses"}
        />
        <.tool_card
          icon="hero-clock"
          title="查词历史"
          description="回看你查过的字和单词"
        />
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  attr :icon, :string, required: true
  attr :title, :string, required: true
  attr :description, :string, required: true
  attr :href, :string, default: nil

  defp tool_card(assigns) do
    ~H"""
    <%= if @href do %>
      <.link
        navigate={@href}
        class="block rounded-2xl border border-base-300 bg-base-100 p-6 text-center shadow-sm hover:border-primary hover:shadow-md transition-all"
      >
        <.tool_card_body icon={@icon} title={@title} description={@description} ready={true} />
      </.link>
    <% else %>
      <div class="rounded-2xl border border-base-300 bg-base-100 p-6 text-center shadow-sm">
        <.tool_card_body icon={@icon} title={@title} description={@description} ready={false} />
      </div>
    <% end %>
    """
  end

  attr :icon, :string, required: true
  attr :title, :string, required: true
  attr :description, :string, required: true
  attr :ready, :boolean, required: true

  defp tool_card_body(assigns) do
    ~H"""
    <.icon name={@icon} class="mx-auto size-10 text-primary" />
    <h2 class="mt-4 text-xl font-semibold">{@title}</h2>
    <p class="mt-2 text-sm text-base-content/70">{@description}</p>
    <p :if={!@ready} class="mt-4 text-xs text-base-content/50">即将上线，敬请期待</p>
    """
  end
end
