defmodule EduBaseWeb.MathLive.Progress do
  @moduledoc """
  数学学习进度：总览 + 分学段的掌握/学习中/未解锁统计。
  """
  use EduBaseWeb, :live_view

  alias EduBase.Math

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, :page_title, "学习进度 · 数学")}
  end

  @impl true
  def handle_params(_params, _uri, socket) do
    user = socket.assigns.current_scope && socket.assigns.current_scope.user
    %{stages: stages, stats: stats} = Math.path(user)

    stage_stats =
      Enum.map(stages, fn %{stage: stage, grades: grades} ->
        entries = Enum.flat_map(grades, & &1.entries)

        %{
          stage: stage,
          total: length(entries),
          mastered: Enum.count(entries, &(&1.status == :mastered)),
          learning: Enum.count(entries, &(&1.status == :learning)),
          locked: Enum.count(entries, &(&1.status == :locked))
        }
      end)

    weak_count = if user, do: length(Math.list_weak_points(user)), else: 0

    {:noreply,
     socket
     |> assign(:anonymous?, is_nil(user))
     |> assign(:stats, stats)
     |> assign(:stage_stats, stage_stats)
     |> assign(:weak_count, weak_count)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mb-6">
        <.link navigate={~p"/math"} class="text-sm text-base-content/60 hover:text-primary">
          ← 学习路径
        </.link>
      </div>

      <.header>
        学习进度
        <:subtitle>
          <%= if @anonymous? do %>
            体验模式不记录进度，<.link navigate={~p"/users/log-in"} class="link link-primary">登录</.link>后可追踪掌握情况
          <% else %>
            掌握度会随复习间隔自然衰减，记得常回来看看
          <% end %>
        </:subtitle>
      </.header>

      <div class="mt-6 grid gap-4 sm:grid-cols-4" id="progress-overview">
        <.stat_card label="已掌握" value={@stats.mastered} class="text-success" />
        <.stat_card label="可学习" value={@stats.learning} class="text-primary" />
        <.stat_card label="未解锁" value={@stats.locked} class="text-base-content/40" />
        <.stat_card label="薄弱点" value={@weak_count} class="text-warning" />
      </div>

      <div class="mq-card mt-6">
        <div class="flex items-center justify-between text-sm text-[#6b7280]">
          <span>总进度</span>
          <span>{round(@stats.mastered / max(@stats.total, 1) * 100)}%</span>
        </div>
        <progress
          class="progress progress-success mt-2 w-full"
          value={@stats.mastered}
          max={@stats.total}
        ></progress>
      </div>

      <section class="mt-6 space-y-4" id="stage-progress">
        <div
          :for={s <- @stage_stats}
          class="mq-card"
          id={"progress-#{s.stage}"}
        >
          <div class="flex items-center justify-between">
            <h3 class="font-bold text-[#1f2937]">{s.stage}</h3>
            <span class="text-sm text-[#6b7280]">
              已掌握 {s.mastered}/{s.total}
            </span>
          </div>
          <progress
            class="progress progress-primary mt-3 w-full"
            value={s.mastered}
            max={s.total}
          ></progress>
          <div class="mt-2 flex gap-4 text-xs text-[#9ca3af]">
            <span>可学习 {s.learning}</span>
            <span>未解锁 {s.locked}</span>
          </div>
        </div>
      </section>

      <div :if={@weak_count > 0} class="mt-8">
        <.button navigate={~p"/math/review"} variant="outline" status="warning" size="sm">
          去复习 {@weak_count} 个薄弱点 →
        </.button>
      </div>
    </Layouts.app>
    """
  end

  attr :label, :string, required: true
  attr :value, :integer, required: true
  attr :class, :string, required: true

  defp stat_card(assigns) do
    ~H"""
    <div class="mq-card text-center">
      <div class={"text-3xl font-extrabold #{@class}"}>{@value}</div>
      <div class="mt-1 text-xs text-[#6b7280]">{@label}</div>
    </div>
    """
  end
end
