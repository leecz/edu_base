defmodule EduBaseWeb.IeltsLive.Today do
  @moduledoc """
  雅思词汇今日页：今日计划（到期复习 + 新词 + 预估分钟）、
  统计（连续天数/已点亮/已掌握/正确率）、CEFR 进度、话题入口与学习设置。
  """
  use EduBaseWeb, :live_view

  alias EduBase.Ielts

  @daily_new_options [5, 10, 15, 20, 30]

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user
    settings = Ielts.get_settings(user)
    plan = Ielts.today_plan(user, settings)

    {:ok,
     socket
     |> assign(:page_title, "雅思词汇")
     |> assign(:settings, settings)
     |> assign(:settings_form, settings_form(settings))
     |> assign(:plan, plan)
     |> assign(:streak, Ielts.streak(user))
     |> assign(:lit_count, Ielts.lit_count(user))
     |> assign(:mastered_count, Ielts.mastered_count(user))
     |> assign(:accuracy, Ielts.overall_accuracy(user))
     |> assign(:activity, Ielts.daily_activity(user, 7))
     |> assign(:cefr_progress, Ielts.cefr_progress(user))
     |> assign(:topics, Ielts.topics())}
  end

  @impl true
  def handle_event("save_settings", %{"settings" => params}, socket) do
    user = socket.assigns.current_scope.user

    case Ielts.update_settings(user, %{
           daily_new: String.to_integer(params["daily_new"]),
           start_cefr: params["start_cefr"]
         }) do
      {:ok, settings} ->
        plan = Ielts.today_plan(user, settings)

        {:noreply,
         socket
         |> assign(:settings, settings)
         |> assign(:settings_form, settings_form(settings))
         |> assign(:plan, plan)
         |> put_flash(:info, "设置已保存")}

      {:error, _changeset} ->
        {:noreply, put_flash(socket, :error, "设置保存失败")}
    end
  end

  defp settings_form(settings) do
    to_form(
      %{"daily_new" => settings.daily_new, "start_cefr" => settings.start_cefr},
      as: :settings
    )
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full max-w-3xl">
        <.header>
          雅思词汇
          <:subtitle>一词一画 · 主动回忆 · 间隔复习</:subtitle>
          <:actions>
            <.button navigate={~p"/ielts/atlas"} id="atlas-link" variant="outline" size="sm">
              <.icon name="hero-squares-2x2" class="size-4" /> 图鉴
            </.button>
          </:actions>
        </.header>

        <section
          id="today-plan"
          class="mt-6 rounded-2xl border border-base-300 bg-base-100 p-6 shadow-sm"
        >
          <div class="flex flex-wrap items-end justify-between gap-4">
            <div>
              <h2 class="text-lg font-semibold">今天的旅程</h2>
              <p class="mt-2 text-sm text-base-content/70">
                复习 <span class="text-lg font-semibold text-primary">{length(@plan.due)}</span>
                个 · 新词 <span class="text-lg font-semibold text-primary">{length(@plan.fresh)}</span>
                个 · 约 <span class="text-lg font-semibold text-primary">{@plan.minutes}</span>
                分钟
              </p>
            </div>
            <%= if @plan.due == [] and @plan.fresh == [] do %>
              <.button navigate={~p"/ielts/atlas"} id="start-empty" variant="primary">
                去图鉴看看
              </.button>
            <% else %>
              <.button navigate={~p"/ielts/learn"} id="start-session" variant="primary">
                <.icon name="hero-play" class="size-4" /> 开始今天的旅程
              </.button>
            <% end %>
          </div>
        </section>

        <section
          id="stats"
          class="mt-6 grid grid-cols-2 overflow-hidden rounded-lg border border-base-300 bg-base-100 sm:grid-cols-4"
        >
          <div class="border-base-300 p-4">
            <p class="text-xs text-base-content/55">连续天数</p>
            <p class="kpi-value mt-1 text-2xl font-semibold">{@streak} 天</p>
          </div>
          <div class="border-l border-base-300 p-4">
            <p class="text-xs text-base-content/55">已点亮</p>
            <p class="kpi-value mt-1 text-2xl font-semibold">{@lit_count}</p>
          </div>
          <div class="border-l border-t border-base-300 p-4 sm:border-t-0">
            <p class="text-xs text-base-content/55">已掌握</p>
            <p class="kpi-value mt-1 text-2xl font-semibold">{@mastered_count}</p>
          </div>
          <div class="border-l border-t border-base-300 p-4 sm:border-t-0">
            <p class="text-xs text-base-content/55">首次正确率</p>
            <p class="kpi-value mt-1 text-2xl font-semibold">{@accuracy.accuracy}%</p>
          </div>
        </section>

        <section
          id="activity"
          class="mt-6 rounded-2xl border border-base-300 bg-base-100 p-6 shadow-sm"
        >
          <h2 class="text-sm font-medium text-base-content/60">近 7 天作答</h2>
          <div class="mt-4 flex h-24 items-end gap-2">
            <div
              :for={day <- @activity}
              class="flex flex-1 flex-col items-center justify-end gap-1"
            >
              <span class="text-xs text-base-content/50">{if day.count > 0, do: day.count}</span>
              <div
                class={[
                  "w-full rounded-t",
                  if(day.count > 0, do: "bg-primary/70", else: "bg-base-200")
                ]}
                style={"height: #{bar_height(day.count, @activity)}%"}
              >
              </div>
              <span class="text-xs text-base-content/45">{Calendar.strftime(day.date, "%m-%d")}</span>
            </div>
          </div>
        </section>

        <section
          id="cefr-progress"
          class="mt-6 rounded-2xl border border-base-300 bg-base-100 p-6 shadow-sm"
        >
          <h2 class="text-sm font-medium text-base-content/60">学习路线（CEFR）</h2>
          <div class="mt-4 space-y-3">
            <div :for={level <- Ielts.cefr_levels()} class="flex items-center gap-3">
              <span class="w-8 text-sm font-semibold">{level}</span>
              <div class="h-2 flex-1 overflow-hidden rounded-full bg-base-200">
                <div
                  class="h-full rounded-full bg-primary/70 transition-all"
                  style={"width: #{level_percent(@cefr_progress[level])}%"}
                >
                </div>
              </div>
              <span class="w-32 text-right text-xs text-base-content/50">
                已学 {@cefr_progress[level].lit} · 掌握 {@cefr_progress[level].mastered} / {@cefr_progress[
                  level
                ].total}
              </span>
            </div>
          </div>
        </section>

        <section
          id="topics"
          class="mt-6 rounded-2xl border border-base-300 bg-base-100 p-6 shadow-sm"
        >
          <h2 class="text-sm font-medium text-base-content/60">19 个雅思高频话题</h2>
          <div class="mt-4 flex flex-wrap gap-2">
            <.link
              :for={{key, label} <- @topics}
              navigate={~p"/ielts/atlas?#{%{topic: key}}"}
              class="rounded-full border border-base-300 px-3 py-1 text-sm text-base-content/75 transition-colors hover:border-primary hover:text-primary"
            >
              {label}
            </.link>
          </div>
        </section>

        <section
          id="settings"
          class="mt-6 rounded-2xl border border-base-300 bg-base-100 p-6 shadow-sm"
        >
          <h2 class="text-sm font-medium text-base-content/60">学习设置</h2>
          <.form
            for={@settings_form}
            id="ielts-settings-form"
            phx-change="save_settings"
            class="mt-4 flex flex-wrap items-center gap-6"
          >
            <.input
              field={@settings_form[:start_cefr]}
              type="select"
              label="起点"
              options={Ielts.cefr_levels()}
              class="select select-bordered select-sm"
            />
            <.input
              field={@settings_form[:daily_new]}
              type="select"
              label="每日新词"
              options={Enum.map(daily_new_options(), &{"#{&1} 个", &1})}
              class="select select-bordered select-sm"
            />
          </.form>
        </section>
      </div>
    </Layouts.app>
    """
  end

  defp daily_new_options, do: @daily_new_options

  defp bar_height(_count, []), do: 4

  defp bar_height(count, activity) do
    max_count = activity |> Enum.map(& &1.count) |> Enum.max(fn -> 0 end)
    if max_count > 0, do: max(4, round(count / max_count * 100)), else: 4
  end

  defp level_percent(%{total: 0}), do: 0
  defp level_percent(%{lit: lit, total: total}), do: round(lit / total * 100)
end
