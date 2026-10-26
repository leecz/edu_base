defmodule EduBaseWeb.DashboardLive do
  @moduledoc """
  学习仪表盘：知识点掌握度四态热力列表（掌握 / 学习中 / 薄弱 / 未学）。

  掌握度实时计算（含 R(t) 记忆衰减），长期不复习的节点会自然掉色。
  """
  use EduBaseWeb, :live_view

  alias EduBase.Knowledge

  # Tailwind 只扫描源码中完整出现的类名，这里必须返回完整 class 而不是拼接
  @state_meta %{
    "mastered" => {"掌握", "badge-success", "bg-success", "text-success"},
    "learning" => {"学习中", "badge-info", "bg-info", "text-info"},
    "struggling" => {"薄弱", "badge-error", "bg-error", "text-error"},
    "unlearned" => {"未学", "badge-ghost", "bg-base-content/30", "text-base-content/50"}
  }

  @subject_labels %{
    "english" => "英语 · 新概念语法",
    "chinese" => "语文 · 诗词意象"
  }

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user
    masteries = Knowledge.node_masteries(user)

    groups =
      masteries
      |> Enum.group_by(fn %{node: node} -> node.subject end)
      |> Enum.sort_by(fn {subject, _} -> subject end)

    stats = %{
      mastered: Enum.count(masteries, &(&1.state == "mastered")),
      learning: Enum.count(masteries, &(&1.state == "learning")),
      struggling: Enum.count(masteries, &(&1.state == "struggling")),
      unlearned: Enum.count(masteries, &(&1.state == "unlearned"))
    }

    {:ok,
     socket
     |> assign(:page_title, "学习仪表盘")
     |> assign(:groups, groups)
     |> assign(:gaps, Knowledge.identified_gaps(user))
     |> assign(:stats, stats)}
  end

  defp state_meta(state), do: Map.fetch!(@state_meta, state)

  defp subject_label(subject), do: Map.get(@subject_labels, subject, subject)

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full">
        <.header>
          学习仪表盘
          <:subtitle>知识点掌握度画像（长期不复习会自然衰减）</:subtitle>
        </.header>

        <div
          :if={@gaps != []}
          id="gap-alerts"
          class="mt-6 rounded-xl border border-warning/50 bg-warning/10 p-4"
        >
          <h2 class="flex items-center gap-2 text-sm font-semibold text-warning">
            <.icon name="hero-exclamation-triangle" class="size-4" /> 断层预警
          </h2>
          <p class="mt-1 text-xs text-base-content/60">
            以下先修知识点掌握度不足，可能是当前学习卡点的根因，对应巩固卡片已排入今日复习
          </p>
          <ul class="mt-3 space-y-2">
            <li
              :for={%{node: node, score: score} <- @gaps}
              id={"gap-#{node.id}"}
              class="flex items-center gap-3 text-sm"
            >
              <span class="font-medium">{node.name}</span>
              <span class="text-xs text-base-content/55">掌握度 {round(score)}</span>
              <.button
                navigate={~p"/review"}
                variant="primary"
                status="warning"
                size="xs"
                class="ml-auto"
              >
                去复习
              </.button>
            </li>
          </ul>
        </div>

        <div class="mt-6 grid grid-cols-2 gap-3 sm:grid-cols-4" id="mastery-stats">
          <.stat_card state="mastered" count={@stats.mastered} />
          <.stat_card state="learning" count={@stats.learning} />
          <.stat_card state="struggling" count={@stats.struggling} />
          <.stat_card state="unlearned" count={@stats.unlearned} />
        </div>

        <section :for={{subject, rows} <- @groups} class="mt-10">
          <h2 class="text-sm font-semibold text-base-content/50 uppercase tracking-wide">
            {subject_label(subject)}
          </h2>

          <div class="mt-4 grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
            <div
              :for={%{node: node} = m <- rows}
              id={"node-#{node.id}"}
              class="rounded-xl border border-base-300 bg-base-100 p-5 transition-all hover:shadow-sm"
            >
              <div class="flex items-start gap-2">
                <h3 class="min-w-0 font-semibold">{node.name}</h3>
                <% {label, badge, _bar, _text} = state_meta(m.state) %>
                <span class={["badge badge-sm ml-auto shrink-0", badge]}>{label}</span>
              </div>
              <p :if={node.summary} class="mt-1.5 line-clamp-2 text-xs text-base-content/55">
                {node.summary}
              </p>

              <div class="mt-4 flex items-center gap-2">
                <div
                  class="h-1.5 flex-1 overflow-hidden rounded-full bg-base-200"
                  role="progressbar"
                  aria-valuenow={round(m.score)}
                  aria-valuemax="100"
                >
                  <% {_label, _badge, bar, _text} = state_meta(m.state) %>
                  <div
                    class={["h-full rounded-full transition-all", bar]}
                    style={"width: #{round(m.score)}%"}
                  />
                </div>
                <span class="text-xs font-medium tabular-nums text-base-content/60">
                  {round(m.score)}
                </span>
              </div>

              <p class="mt-2 text-xs text-base-content/45">
                作答 {m.total_attempts} 次
                <span :if={m.total_attempts > 0}> · 答对 {m.success_attempts} 次</span>
                <span :if={m.total_attempts > 0}> · 置信度 {round(m.confidence * 100)}%</span>
              </p>
            </div>
          </div>
        </section>

        <div :if={@groups == []} class="mt-16 text-center" id="dashboard-empty">
          <.icon name="hero-squares-2x2" class="mx-auto size-14 text-base-content/30" />
          <p class="mt-4 text-lg font-medium">还没有知识点数据</p>
          <p class="mt-2 text-sm text-base-content/60">
            请先运行 <code class="font-mono">mix edu_base.knowledge.seed</code> 播种知识图谱
          </p>
        </div>
      </div>
    </Layouts.app>
    """
  end

  attr :state, :string, required: true
  attr :count, :integer, required: true

  defp stat_card(assigns) do
    ~H"""
    <div class="rounded-xl border border-base-300 bg-base-100 p-4 text-center">
      <% {label, _badge, _bar, text} = state_meta(@state) %>
      <div class={["text-2xl font-bold tabular-nums", text]}>{@count}</div>
      <div class="mt-1 text-xs text-base-content/55">{label}</div>
    </div>
    """
  end
end
