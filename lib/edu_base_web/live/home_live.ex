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
            选择一个工具开始学习（无需登录；登录后可加入学习与复习）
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
          title="新概念英语"
          description="全四册课文朗读、单句点读、中英对照"
          href={~p"/courses"}
        />
        <.tool_card
          icon="hero-microphone"
          title="EnglishPod 365"
          description="365 期情景英语播客 · 字幕点读 · 核心词汇"
          href={~p"/englishpod"}
        />
        <.tool_card
          icon="hero-megaphone"
          title="自然拼读"
          description="48 音素 · 拼读规则 · 句子跟读 · 闪卡记忆"
          href={~p"/phonics"}
          navigate={false}
        />
        <.tool_card
          icon="hero-calculator"
          title="融会贯通 · 数学"
          description="小初高核心解题技巧：口诀、步骤、分层题库逐级通关"
          href={~p"/math"}
        />
        <.tool_card
          icon="hero-document-text"
          title="文章阅读"
          description="分学科阅读材料 · 支持加入学习与默写练习"
          href={~p"/articles"}
        />
        <%= if @current_scope && @current_scope.user do %>
          <.tool_card
            icon="hero-arrow-path"
            title="今日复习"
            description={if(@due_count > 0, do: "#{@due_count} 项待复习，趁热打铁", else: "暂无到期项，去词典或课文页加入学习")}
            href={~p"/review"}
          />
          <.tool_card
            icon="hero-bookmark"
            title="我的学习"
            description="集中管理已加入学习的字词、诗词与课文"
            href={~p"/learning"}
          />
          <.tool_card
            icon="hero-squares-2x2"
            title="学习仪表盘"
            description="知识点掌握度画像：掌握 / 学习中 / 薄弱 / 未学"
            href={~p"/dashboard"}
          />
        <% else %>
          <.tool_card
            icon="hero-arrow-path"
            title="今日复习"
            description="登录后把字词、诗词、课文加入学习，按遗忘曲线复习"
            href={~p"/users/log-in"}
          />
        <% end %>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    due_count =
      case socket.assigns.current_scope && socket.assigns.current_scope.user do
        nil -> 0
        user -> EduBase.Cognitive.due_count(user)
      end

    {:ok, assign(socket, :due_count, due_count)}
  end

  attr :icon, :string, required: true
  attr :title, :string, required: true
  attr :description, :string, required: true
  attr :href, :string, default: nil
  attr :navigate, :boolean, default: true

  defp tool_card(assigns) do
    ~H"""
    <%= cond do %>
      <% @href && @navigate -> %>
        <.link
          navigate={@href}
          class="block rounded-2xl border border-base-300 bg-base-100 p-6 text-center shadow-sm hover:border-primary hover:shadow-md transition-all"
        >
          <.tool_card_body icon={@icon} title={@title} description={@description} ready={true} />
        </.link>
      <% @href -> %>
        <a
          href={@href}
          class="block rounded-2xl border border-base-300 bg-base-100 p-6 text-center shadow-sm hover:border-primary hover:shadow-md transition-all"
        >
          <.tool_card_body icon={@icon} title={@title} description={@description} ready={true} />
        </a>
      <% true -> %>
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
