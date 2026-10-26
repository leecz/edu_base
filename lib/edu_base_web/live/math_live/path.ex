defmodule EduBaseWeb.MathLive.Path do
  @moduledoc """
  数学技巧学习路径：左侧「学段 → 年级」目录树（sticky，点击平滑滚动定位，滚动时高亮当前年级），
  右侧按学段/年级分组展示全部技巧卡片（视觉借鉴源项目：渐变学段横幅、序号圆点、年级竖条分隔）。
  低年级按顺序解锁（掌握前一技巧才能进入下一个），九年级起全部开放；
  匿名用户为体验模式，全部可进入但不记录掌握进度。
  """
  use EduBaseWeb, :live_view

  alias EduBase.Math

  @stage_desc %{
    "小学" => "算术与几何直觉，打好基础",
    "中学" => "代数与函数，训练抽象思维",
    "高中" => "综合分析，融会贯通"
  }

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope && socket.assigns.current_scope.user
    %{stages: stages, stats: stats} = Math.path(user)

    {:ok,
     socket
     |> assign(:page_title, "融会贯通 · 数学")
     |> assign(:stages, stages)
     |> assign(:stats, stats)
     |> assign(:anonymous?, is_nil(user))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="flex flex-wrap items-end justify-between gap-4">
        <.header>
          融会贯通 · 数学
          <:subtitle>
            小学到高中的核心解题技巧，名师口诀 + 解题步骤 + 分层题库，逐级通关
          </:subtitle>
        </.header>
        <div class="flex gap-6 text-center" id="math-stats">
          <div>
            <div class="text-2xl font-bold text-success">{@stats.mastered}</div>
            <div class="text-xs text-base-content/60">已掌握</div>
          </div>
          <div>
            <div class="text-2xl font-bold text-primary">{@stats.learning}</div>
            <div class="text-xs text-base-content/60">可学习</div>
          </div>
          <div>
            <div class="text-2xl font-bold text-base-content/40">{@stats.locked}</div>
            <div class="text-xs text-base-content/60">未解锁</div>
          </div>
        </div>
      </div>

      <div class="mt-4 flex gap-2">
        <.button navigate={~p"/math/review"} variant="text" size="sm" id="math-review-link">
          薄弱点复习
        </.button>
        <.button navigate={~p"/math/progress"} variant="text" size="sm" id="math-progress-link">
          学习进度
        </.button>
      </div>

      <p
        :if={@anonymous?}
        class="mt-4 rounded-xl bg-base-200/60 px-4 py-2 text-sm text-base-content/60"
      >
        体验模式：全部技巧已开放。登录后将按顺序解锁，并记录掌握进度。
      </p>

      <div :if={@stages == []} class="mt-16 text-center text-base-content/50">
        <p>技巧库还没有数据。</p>
        <p class="mt-2 text-sm">
          请先运行 <code class="rounded bg-base-200 px-1">mix edu_base.import math_techniques</code> 导入数据。
        </p>
      </div>

      <div :if={@stages != []} class="mt-8 gap-6 lg:grid lg:grid-cols-[218px_minmax(0,1fr)]">
        <%!-- 左侧目录树（桌面端 sticky） --%>
        <nav
          id="math-toc"
          phx-hook=".MathToc"
          class="math-toc-panel mb-8 lg:sticky lg:top-24 lg:mb-0 lg:max-h-[calc(100vh-7rem)] lg:self-start lg:overflow-y-auto"
        >
          <div class="flex items-center justify-between border-b border-[#e5e7eb] px-1 pt-0.5 pb-2">
            <span class="text-[13px] font-bold" style="color: var(--math-primary-d)">课程目录</span>
            <span class="text-[11px] text-[#9ca3af]">{@stats.total} 讲</span>
          </div>
          <div :for={stage <- @stages} class="math-toc-group mt-1">
            <div class="math-toc-stage">
              <.icon name="hero-chevron-down" class="toc-caret size-3 text-[#9ca3af]" />
              {stage.stage}
            </div>
            <div class="math-toc-grades">
              <a
                :for={grade <- stage.grades}
                href={"##{anchor(stage.stage, grade.grade)}"}
                data-target={anchor(stage.stage, grade.grade)}
                class="math-toc-grade"
              >
                <span>{grade.grade}</span>
                <span class="toc-cnt">{length(grade.entries)}</span>
              </a>
            </div>
          </div>
        </nav>
        <script :type={Phoenix.LiveView.ColocatedHook} name=".MathToc">
          export default {
            mounted() {
              this.links = Array.from(this.el.querySelectorAll("a[data-target]"));

              this.el.addEventListener("click", (e) => {
                const stageHead = e.target.closest(".math-toc-stage");
                if (stageHead) {
                  stageHead.closest(".math-toc-group").classList.toggle("collapsed");
                  return;
                }

                const a = e.target.closest("a[data-target]");
                if (!a) return;
                e.preventDefault();
                const target = document.getElementById(a.dataset.target);
                if (target) target.scrollIntoView({ behavior: "smooth", block: "start" });
                history.replaceState(null, "", "#" + a.dataset.target);
              });

              this.observer = new IntersectionObserver((entries) => {
                entries.forEach((en) => {
                  if (!en.isIntersecting) return;
                  this.links.forEach((l) =>
                    l.classList.toggle("active", l.dataset.target === en.target.id)
                  );
                });
              }, { rootMargin: "-15% 0px -75% 0px" });

              this.links.forEach((l) => {
                const t = document.getElementById(l.dataset.target);
                if (t) this.observer.observe(t);
              });
            },
            destroyed() {
              if (this.observer) this.observer.disconnect();
            }
          }
        </script>

        <%!-- 右侧全部章节 --%>
        <div class="min-w-0">
          <section :for={stage <- @stages} id={"stage-#{stage.stage}"} class="mb-10 last:mb-0">
            <div class="math-stage-banner">
              <span class="text-[17px] font-extrabold">{stage.stage}</span>
              <span class="stage-desc">{stage_desc(stage.stage)}</span>
            </div>

            <div
              :for={grade <- stage.grades}
              id={anchor(stage.stage, grade.grade)}
              class="mt-5 scroll-mt-24"
            >
              <h3 class="math-grade-sep">
                {grade.grade}
                <span class="grade-count">{length(grade.entries)} 个技巧</span>
              </h3>

              <div class="mt-3 grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
                <.technique_card
                  :for={{entry, index} <- Enum.with_index(grade.entries, 1)}
                  entry={entry}
                  index={index}
                />
              </div>
            </div>
          </section>
        </div>
      </div>
    </Layouts.app>
    """
  end

  defp anchor(stage, grade), do: "grade-#{stage}-#{grade}"

  defp stage_desc(stage), do: Map.get(@stage_desc, stage, "")

  attr :entry, :map, required: true
  attr :index, :integer, required: true

  defp technique_card(%{entry: %{status: :locked}} = assigns) do
    ~H"""
    <div
      id={"technique-#{@entry.technique.code}"}
      class="flex gap-3 rounded-xl border border-[#d1d5db] bg-[#f3f4f6] p-4"
    >
      <span class="math-step-num locked text-sm">{@index}</span>
      <div class="min-w-0 flex-1">
        <div class="flex items-center gap-2">
          <h4 class="truncate font-bold text-[#4b5563]">{@entry.technique.name}</h4>
          <.icon name="hero-lock-closed" class="size-4 shrink-0 text-[#6b7280]" />
        </div>
        <p class="mt-1 line-clamp-2 text-[13px] text-[#6b7280]">{@entry.technique.summary}</p>
        <p :if={@entry.prereq_name} class="mt-2 text-xs text-[#6b7280]">
          需先掌握：{@entry.prereq_name}
        </p>
      </div>
    </div>
    """
  end

  defp technique_card(assigns) do
    ~H"""
    <.link
      id={"technique-#{@entry.technique.code}"}
      navigate={~p"/math/#{@entry.technique.code}"}
      class={[
        "group flex gap-3 rounded-xl border bg-white p-4 transition-all hover:shadow-md",
        if(@entry.status == :mastered,
          do: "border-[#bfe6cc]",
          else: "border-[#e5e7eb] hover:border-[var(--math-primary)]"
        )
      ]}
    >
      <span class={["math-step-num text-sm", @entry.status == :mastered && "mastered"]}>
        <%= if @entry.status == :mastered do %>
          <.icon name="hero-check" class="size-4" />
        <% else %>
          {@index}
        <% end %>
      </span>
      <div class="min-w-0 flex-1">
        <div class="flex items-center gap-2">
          <h4 class="truncate font-bold text-[#1f2937] group-hover:text-[var(--math-primary)]">
            {@entry.technique.name}
          </h4>
        </div>
        <p class="mt-1 line-clamp-2 text-[13px] text-[#6b7280]">{@entry.technique.summary}</p>
        <div class="mt-2 flex items-center gap-1.5">
          <span :if={@entry.technique.has_qgen} class="mq-tag !ml-0">随机出题</span>
          <span :if={!@entry.technique.has_qgen} class="mq-tag !ml-0">
            {length(@entry.technique.questions)} 题
          </span>
          <span :if={@entry.technique.anim} class="mq-tag warn !ml-0">动画演示</span>
          <span :if={@entry.status == :mastered} class="mq-tag hard !ml-0">已掌握</span>
        </div>
      </div>
    </.link>
    """
  end
end
