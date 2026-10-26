defmodule EduBaseWeb.MathLive.Learn do
  @moduledoc """
  技巧讲解页：名师口诀、解题步骤、动图演示（原项目 SVG 动画模块）、典型例题。
  登录用户未解锁时重定向回学习路径；匿名用户（体验模式）全部可看。
  """
  use EduBaseWeb, :live_view

  alias EduBase.Math

  @impl true
  def mount(%{"code" => code}, _session, socket) do
    user = socket.assigns.current_scope && socket.assigns.current_scope.user

    try do
      technique = Math.get_technique_by_code!(code)
      %{stages: stages} = Math.path(user)

      entry =
        stages
        |> Enum.flat_map(& &1.grades)
        |> Enum.flat_map(& &1.entries)
        |> Enum.find(&(&1.technique.code == code))

      if entry.status == :locked do
        {:ok,
         socket
         |> put_flash(:error, "先掌握「#{entry.prereq_name}」才能解锁本技巧")
         |> push_navigate(to: ~p"/math")}
      else
        {:ok,
         socket
         |> assign(:page_title, "#{technique.name} · 数学")
         |> assign(:technique, technique)
         |> assign(:entry, entry)}
      end
    rescue
      Ecto.NoResultsError ->
        {:ok,
         socket
         |> put_flash(:error, "技巧不存在")
         |> push_navigate(to: ~p"/math")}
    end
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
        {@technique.name}
        <:subtitle>
          <span class="badge badge-ghost badge-sm">{@technique.stage}</span>
          <span class="badge badge-ghost badge-sm">{@technique.grade}</span>
          <span :if={@entry.status == :mastered} class="badge badge-success badge-sm">已掌握</span>
          <span class="ml-1 text-base-content/60">{@technique.summary}</span>
        </:subtitle>
      </.header>

      <section class="math-kou mt-6" id="kou-card">
        <span class="kou-label">名师口诀：</span>{@technique.kou}
      </section>

      <section class="mq-card mt-5" id="steps-card">
        <h2 class="font-bold text-[#1f2937]">解题步骤</h2>
        <ol class="math-steps">
          <li :for={step <- @technique.steps}>{raw(step)}</li>
        </ol>
      </section>

      <section :if={@technique.anim} class="mq-card mt-5" id="anim-card">
        <h2 class="font-bold text-[#1f2937]">动图演示</h2>
        <div
          id="math-anim"
          phx-hook=".MathAnim"
          phx-update="ignore"
          data-anim={@technique.anim}
          class="math-anim-wrap mt-3"
        >
        </div>
        <script :type={Phoenix.LiveView.ColocatedHook} name=".MathAnim">
          export default {
            mounted() {
              const name = this.el.dataset.anim;
              if (name && window.Anim && window.Anim[name]) window.Anim[name](this.el);
            }
          }
        </script>
      </section>

      <section class="mq-card mt-5" id="examples-card">
        <h2 class="font-bold text-[#1f2937]">
          典型例题
          <span class="ml-2 text-[13px] font-normal text-[#9ca3af]">
            先读题想一想，再点开解析对照
          </span>
        </h2>

        <div :if={@technique.questions == []} class="mt-4 text-sm text-[#9ca3af]">
          本技巧的题目全部随机生成，去练习页体验。
        </div>

        <div class="mt-4 flex flex-col gap-4">
          <div
            :for={{q, index} <- Enum.with_index(@technique.questions, 1)}
            class="rounded-xl border border-[#e5e7eb] p-4"
            id={"example-#{index}"}
          >
            <div class="flex items-start gap-2">
              <span class="math-ex-no">例{index}</span>
              <p class="font-semibold leading-relaxed text-[#1f2937]">{raw(q["q"])}</p>
            </div>
            <div class="mt-2.5 flex flex-wrap gap-2 pl-9">
              <span
                :for={{opt, oi} <- Enum.with_index(q["opts"] || [])}
                class={["math-ex-opt", oi == q["ans"] && "correct"]}
              >
                {if oi == q["ans"], do: "✓ "}{opt}
              </span>
            </div>
            <details class="math-ex-why mt-3 border-t border-dashed border-[#e5e7eb] pt-2 pl-9">
              <summary>看解析</summary>
              <div class="math-ex-exp">
                <p>{raw(q["explain"] || "")}</p>
                <p :if={q["point"] && q["point"] != ""} class="mt-2" style="color: var(--math-warn)">
                  🎯 要点：{q["point"]}
                </p>
              </div>
            </details>
          </div>
        </div>
      </section>

      <div class="mt-8 flex flex-wrap gap-3" id="learn-actions">
        <.button navigate={~p"/math/#{@technique.code}/practice"} variant="primary">
          开始练习{if @technique.has_qgen, do: "（每轮 8 题·随机）", else: "（#{length(@technique.questions)} 题）"}
        </.button>
        <.button
          :if={@entry.status != :mastered}
          navigate={~p"/math/#{@technique.code}/practice?#{%{mode: "gate"}}"}
          variant="outline"
          status="primary"
        >
          通关测试
        </.button>
        <span
          :if={@entry.status == :mastered}
          class="pointer-events-none inline-flex h-8 shrink-0 select-none items-center justify-center gap-1.5 rounded-sm border border-success/60 bg-transparent px-4 text-sm text-success"
        >
          已掌握 ✓
        </span>
      </div>
    </Layouts.app>
    """
  end
end
