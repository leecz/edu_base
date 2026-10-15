defmodule EduBaseWeb.StudyLive.Session do
  use EduBaseWeb, :live_view

  alias EduBase.Study

  defp rating_label(rating),
    do: Map.get(%{1 => "遗忘", 2 => "困难", 3 => "良好", 4 => "轻松"}, rating, "—")

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def handle_params(%{"id" => id}, _uri, socket) do
    user = socket.assigns.current_scope.user
    session = Study.get_session!(user, id)

    {:noreply,
     socket
     |> assign(:page_title, "成绩详情")
     |> assign(:session, session)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full max-w-3xl">
        <.link
          navigate={~p"/study/sessions"}
          class="inline-flex items-center gap-1 text-sm text-base-content/60 transition-colors hover:text-primary"
        >
          <.icon name="hero-arrow-left" class="size-4" /> 学习记录
        </.link>

        <div class="mt-3">
          <.header>
            成绩详情
            <:subtitle>
              {Calendar.strftime(@session.inserted_at, "%Y-%m-%d %H:%M")} · 共 {length(
                @session.attempts
              )} 句
            </:subtitle>
          </.header>
        </div>

        <ol id="attempt-list" class="mt-6 space-y-3">
          <li
            :for={attempt <- @session.attempts}
            id={"attempt-#{attempt.id}"}
            class="rounded-2xl border border-base-300 bg-base-100 p-4"
          >
            <div class="flex items-center gap-2">
              <span class={[
                "badge badge-sm",
                if(attempt.is_correct, do: "badge-success", else: "badge-error")
              ]}>
                {if(attempt.is_correct, do: "正确", else: "有误")}
              </span>
              <span class="badge badge-sm badge-outline">
                {rating_label(attempt.rating)}
              </span>
              <span :if={attempt.hint_invocations > 0} class="badge badge-sm badge-warning">
                用了提示
              </span>
              <span
                :if={attempt.duration_ms}
                class="ml-auto text-xs tabular-nums text-base-content/45"
              >
                {Float.round(attempt.duration_ms / 1000, 1)} 秒
              </span>
            </div>
            <p class="mt-2 font-medium">{attempt.evaluation_detail["english"]}</p>
            <p class="mt-1 text-sm text-base-content/60">
              作答：<span class="font-mono">{attempt.user_input}</span>
            </p>
          </li>
        </ol>
      </div>
    </Layouts.app>
    """
  end
end
