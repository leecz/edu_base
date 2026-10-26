defmodule EduBaseWeb.MathLive.Review do
  @moduledoc """
  数学薄弱点复习：列出答错未清零的技巧，进入对应练习页连对 2 轮即消除。
  仅登录用户有薄弱点记录；匿名用户提示登录。
  """
  use EduBaseWeb, :live_view

  alias EduBase.Math

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, :page_title, "薄弱点复习 · 数学")}
  end

  @impl true
  def handle_params(_params, _uri, socket) do
    user = socket.assigns.current_scope && socket.assigns.current_scope.user

    weak = if user, do: Math.list_weak_points(user), else: []

    {:noreply,
     socket
     |> assign(:anonymous?, is_nil(user))
     |> assign(:weak, weak)}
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
        薄弱点复习
        <:subtitle>
          答错的技巧会记录在这里；进入练习连对 2 轮（或通关测试答对一次）即可消除
        </:subtitle>
      </.header>

      <div
        :if={@anonymous?}
        class="mt-8 rounded-2xl border border-base-300 bg-base-100 p-8 text-center"
      >
        <p class="text-base-content/60">登录后，做错的题目会自动记入薄弱点，方便集中攻克。</p>
        <.button navigate={~p"/users/log-in"} variant="primary" size="sm" class="mt-4">去登录</.button>
      </div>

      <div
        :if={!@anonymous? && @weak == []}
        class="mt-8 rounded-2xl border border-base-300 bg-base-100 p-8 text-center"
        id="weak-empty"
      >
        <p class="text-lg">🎉 暂时没有薄弱点，继续保持！</p>
        <.button navigate={~p"/math"} variant="primary" size="sm" class="mt-4">回学习路径</.button>
      </div>

      <div class="mt-6 grid gap-4 sm:grid-cols-2" id="weak-list">
        <div
          :for={%{weak_point: w, technique: t} <- @weak}
          id={"weak-#{t.code}"}
          class="mq-card border-[#ffd79a] bg-[#fffaf0]"
        >
          <div class="flex items-start justify-between gap-2">
            <h3 class="font-bold text-[#1f2937]">{t.name}</h3>
            <span class="mq-tag warn shrink-0">错过 {w.fails} 次</span>
          </div>
          <p class="mt-1 text-[13px] text-[#6b7280]">{t.stage} · {t.grade}</p>
          <p class="mt-2 line-clamp-2 text-sm text-[#6b7280]">{t.summary}</p>
          <div class="mt-4 flex gap-2">
            <.button navigate={~p"/math/#{t.code}/practice"} variant="primary" size="sm">
              去练习
            </.button>
            <.button navigate={~p"/math/#{t.code}"} variant="text" size="sm">看讲解</.button>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
