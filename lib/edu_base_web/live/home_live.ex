defmodule EduBaseWeb.HomeLive do
  use EduBaseWeb, :live_view

  alias EduBase.{Accounts.User, Cognitive}

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope && socket.assigns.current_scope.user
    stats = if user, do: Cognitive.stats(user), else: nil

    {:ok, assign(socket, :stats, stats)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="space-y-8">
        <div>
          <h1 class="text-2xl font-bold">
            <%= if @current_scope && @current_scope.user do %>
              你好，{User.name(@current_scope.user)}！
            <% else %>
              你好！
            <% end %>
          </h1>
          <p class="mt-1 text-sm text-base-content/65">今天想学什么？</p>
        </div>

        <div
          :if={@stats}
          id="home-stats"
          class="grid grid-cols-2 overflow-hidden rounded-lg border border-base-300 bg-base-100 sm:grid-cols-4"
        >
          <.kpi_cell label="今日到期" value={"#{@stats.due} 项"} />
          <.kpi_cell label="连续学习" value={"#{@stats.streak} 天"} bordered />
          <.kpi_cell label="已点亮" value={@stats.lit} bordered mobile_top />
          <.kpi_cell label="已掌握" value={@stats.mastered} bordered mobile_top />
        </div>

        <section id="tools">
          <h2 class="mb-3 text-base font-semibold">学习工具</h2>
          <div class="overflow-hidden rounded-lg border border-base-300 bg-base-100">
            <div class="grid sm:grid-cols-2">
              <.tool_row
                :for={{icon, title, description, href} <- tools()}
                icon={icon}
                title={title}
                description={description}
                href={href}
              />
            </div>
          </div>
        </section>

        <section :if={@stats} id="learning-links">
          <h2 class="mb-3 text-base font-semibold">我的学习</h2>
          <div class="overflow-hidden rounded-lg border border-base-300 bg-base-100">
            <.tool_row
              icon="hero-arrow-path"
              title="今日复习"
              description={
                if(@stats.due > 0, do: "#{@stats.due} 项待复习，趁热打铁", else: "暂无到期项，去词典或课文页加入学习")
              }
              href={~p"/review"}
              badge={@stats.due}
            />
            <.tool_row
              icon="hero-bookmark"
              title="我的学习"
              description="集中管理已加入学习的字词、诗词与课文"
              href={~p"/learning"}
            />
            <.tool_row
              icon="hero-squares-2x2"
              title="学习仪表盘"
              description="知识点掌握度画像：掌握 / 学习中 / 薄弱 / 未学"
              href={~p"/dashboard"}
            />
            <.tool_row
              icon="hero-rectangle-stack"
              title="我的学习集"
              description="自定义问答卡片，整集加入复习"
              href={~p"/decks"}
            />
          </div>
        </section>
      </div>
    </Layouts.app>
    """
  end

  defp tools do
    [
      {"hero-language", "中文词典", "查字、查词，观看笔顺动画", "/dictionary/cn"},
      {"hero-book-open", "英文词典", "查单词、词形变化、词频与考试标签", "/dictionary/en"},
      {"hero-book-open", "诗词", "搜索历代诗词、名句", "/poetry"},
      {"hero-speaker-wave", "新概念英语", "全四册课文朗读、单句点读、中英对照", "/courses"},
      {"hero-microphone", "EnglishPod 365", "365 期情景英语播客 · 字幕点读 · 核心词汇", "/englishpod"},
      {"hero-megaphone", "自然拼读", "48 音素 · 拼读规则 · 句子跟读 · 闪卡记忆", "/phonics"},
      {"hero-calculator", "融会贯通 · 数学", "小初高核心解题技巧：口诀、步骤、分层题库逐级通关", "/math"},
      {"hero-share", "高等数学", "302 篇大学数学条目 · 4,099 条概念关联 · 交互式探索与原文阅读", "/advanced-math"},
      {"hero-document-text", "文章阅读", "分学科阅读材料 · 支持加入学习与默写练习", "/articles"},
      {"hero-academic-cap", "雅思词汇", "7,298 雅思核心词 · 一词一画 · 四题型主动回忆", "/ielts"}
    ]
  end

  attr :label, :string, required: true
  attr :value, :any, required: true
  attr :bordered, :boolean, default: false
  attr :mobile_top, :boolean, default: false

  defp kpi_cell(assigns) do
    ~H"""
    <div class={[
      "border-base-300 p-4",
      @bordered && "border-l",
      @mobile_top && "border-t sm:border-t-0"
    ]}>
      <p class="text-xs text-base-content/55">{@label}</p>
      <p class="kpi-value mt-1 text-2xl font-semibold">{@value}</p>
    </div>
    """
  end

  attr :icon, :string, required: true
  attr :title, :string, required: true
  attr :description, :string, required: true
  attr :href, :string, required: true
  attr :badge, :integer, default: 0

  defp tool_row(assigns) do
    ~H"""
    <a
      href={@href}
      class="group flex items-center gap-3 border-t border-base-300 p-4 transition-colors first:border-t-0 hover:bg-base-200/60 sm:[&:nth-child(2)]:border-t-0"
    >
      <.icon
        name={@icon}
        class="size-5 shrink-0 text-base-content/45 transition-colors group-hover:text-primary"
      />
      <span class="min-w-0 flex-1">
        <span class="block font-medium">{@title}</span>
        <span class="mt-0.5 block text-sm text-base-content/60">{@description}</span>
      </span>
      <span :if={@badge > 0} class="rounded-full bg-primary/10 px-2 py-0.5 text-xs text-primary">
        {@badge}
      </span>
      <.icon
        name="hero-chevron-right"
        class="size-4 shrink-0 text-base-content/30 transition-all group-hover:translate-x-0.5 group-hover:text-primary"
      />
    </a>
    """
  end
end
