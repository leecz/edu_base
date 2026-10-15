defmodule EduBaseWeb.StudyLive.Sessions do
  use EduBaseWeb, :live_view

  alias EduBase.Study

  defp mode_label(mode),
    do: Map.get(%{"dictation" => "默写", "review" => "复习", "new_learning" => "新学"}, mode, mode)

  defp status_label(status),
    do: Map.get(%{"active" => "进行中", "completed" => "已完成", "abandoned" => "已放弃"}, status, status)

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def handle_params(_params, _uri, socket) do
    user = socket.assigns.current_scope.user

    {:noreply,
     socket
     |> assign(:page_title, "学习记录")
     |> assign(:sessions, Study.list_sessions(user))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full max-w-3xl">
        <.header>
          学习记录
          <:subtitle>每次默写 / 复习的成绩流水</:subtitle>
        </.header>

        <p :if={@sessions == []} class="mt-12 text-center text-base-content/50">
          还没有学习记录，去课文页开始一次默写练习吧
        </p>

        <ul id="session-list" class="mt-6 space-y-3">
          <li :for={%{session: session} = row <- @sessions}>
            <.link
              navigate={~p"/study/sessions/#{session.id}"}
              id={"session-#{session.id}"}
              class="flex flex-wrap items-center gap-3 rounded-2xl border border-base-300 bg-base-100 px-5 py-4 shadow-sm transition-all hover:border-primary/50 hover:shadow-md"
            >
              <span class="badge badge-outline">{mode_label(session.mode)}</span>
              <span class="text-sm text-base-content/60">
                {Calendar.strftime(session.inserted_at, "%Y-%m-%d %H:%M")}
              </span>
              <span class={[
                "text-xs",
                if(session.status == "completed", do: "text-success", else: "text-base-content/40")
              ]}>
                {status_label(session.status)}
              </span>
              <span class="ml-auto text-sm font-medium">
                答对 {row.correct}/{row.attempts}
              </span>
              <span :if={row.avg_rating} class="text-sm text-base-content/50">
                平均评级 {Float.round(row.avg_rating, 1)}
              </span>
            </.link>
          </li>
        </ul>
      </div>
    </Layouts.app>
    """
  end
end
