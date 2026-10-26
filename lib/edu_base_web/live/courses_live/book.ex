defmodule EduBaseWeb.CoursesLive.Book do
  use EduBaseWeb, :live_view

  import EduBaseWeb.CoursesLive.Components

  alias EduBase.Cognitive
  alias EduBase.Courses
  alias EduBase.Courses.Lesson

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, :sidebar_open, true)}
  end

  @impl true
  def handle_params(%{"book_id" => book_id} = params, _uri, socket) do
    book = Courses.get_book!(book_id)
    lessons = Courses.list_lessons(book.id)

    case {params["id"], lessons} do
      # 进入课程直接打开第一篇课文（不改 URL，刷新/后退行为一致）
      {nil, [first | _]} ->
        socket
        |> assign(:book, book)
        |> assign(:lessons, lessons)
        |> assign_lesson(Courses.get_lesson!(first.id))

      {nil, []} ->
        {:noreply,
         socket
         |> assign(:page_title, book.title)
         |> assign(:book, book)
         |> assign(:lessons, [])
         |> assign(:lesson, nil)}

      {id, _} ->
        socket
        |> assign(:book, book)
        |> assign(:lessons, lessons)
        |> assign_lesson(Courses.get_lesson!(id))
    end
  end

  defp assign_lesson(socket, lesson) do
    {number, title} = Lesson.number_and_title(lesson)

    {:noreply,
     socket
     |> assign(:page_title, "#{lesson.title} · #{socket.assigns.book.title}")
     |> assign(:lesson, lesson)
     |> assign(:lesson_number, number)
     |> assign(:lesson_title, title)
     |> assign(:lesson_learned, lesson_learned?(socket, lesson))
     |> assign(:last_result, last_result(socket, lesson))}
  end

  # 登录用户是否已把本课加入学习
  defp lesson_learned?(socket, lesson) do
    case socket.assigns.current_scope && socket.assigns.current_scope.user do
      nil -> nil
      user -> Cognitive.learning?(user, "nce_lesson", to_string(lesson.id))
    end
  end

  # 登录用户最近一次的默写成绩（用于课文页徽章）
  defp last_result(socket, lesson) do
    case socket.assigns.current_scope && socket.assigns.current_scope.user do
      nil ->
        nil

      user ->
        with %EduBase.Learning.Item{} = item <-
               EduBase.Study.get_item("nce_lesson", to_string(lesson.id)),
             %EduBase.Study.Session{} = session <-
               EduBase.Study.latest_session_for_item(user, item) do
          %{session: session, stats: EduBase.Study.session_stats(session.id)}
        else
          _ -> nil
        end
    end
  end

  @impl true
  def handle_event("toggle_sidebar", _params, socket) do
    {:noreply, assign(socket, :sidebar_open, not socket.assigns.sidebar_open)}
  end

  def handle_event("toggle_learn", %{"type" => type, "ref_key" => ref_key}, socket) do
    with %EduBase.Accounts.User{} = user <-
           socket.assigns.current_scope && socket.assigns.current_scope.user,
         %EduBase.Courses.Lesson{} = lesson <- socket.assigns.lesson do
      payload = %{
        "title" => lesson.title,
        "book" => socket.assigns.book.title,
        "book_id" => socket.assigns.book.id
      }

      {:ok, action} = Cognitive.toggle_item(user, type, ref_key, payload)

      {:noreply,
       socket
       |> assign(:lesson_learned, action == :added)
       |> put_flash(:info, if(action == :added, do: "已加入学习", else: "已移出学习"))}
    else
      _ -> {:noreply, socket}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full">
        <div class="flex flex-wrap items-center gap-3">
          <.button
            type="button"
            id="sidebar-toggle"
            phx-click="toggle_sidebar"
            variant="outline"
            size="sm"
          >
            <.icon name="hero-bars-3" class="size-4" /> 章节列表
          </.button>
          <.link
            navigate={~p"/courses"}
            class="inline-flex items-center gap-1 text-sm text-base-content/60 transition-colors hover:text-primary"
          >
            <.icon name="hero-arrow-left" class="size-4" /> 全部课程
          </.link>
          <span class={["text-sm font-semibold", accent(@book.key).text]}>{@book.title}</span>
        </div>

        <div class={[
          "mt-5 grid items-start gap-6",
          @sidebar_open && "lg:grid-cols-[17rem_minmax(0,1fr)]"
        ]}>
          <aside
            :if={@sidebar_open}
            id="lesson-sidebar"
            class={[
              "max-lg:fixed max-lg:inset-0 max-lg:z-50 max-lg:overflow-y-auto max-lg:bg-base-100/95 max-lg:p-4 max-lg:backdrop-blur",
              "lg:sticky lg:top-20 lg:max-h-[calc(100vh-6rem)] lg:overflow-y-auto lg:rounded-2xl lg:border lg:border-base-300 lg:bg-base-100 lg:p-2.5"
            ]}
          >
            <div class="mb-3 flex items-center justify-between lg:hidden">
              <span class="font-semibold">{@book.title}</span>
              <.button
                type="button"
                id="sidebar-close"
                phx-click="toggle_sidebar"
                aria-label="收起章节列表"
                variant="text"
                size="sm"
                circle
              >
                <.icon name="hero-x-mark" class="size-5" />
              </.button>
            </div>
            <ol id="lesson-list" class="space-y-1">
              <li :for={lesson <- @lessons}>
                <% {number, title} = Lesson.number_and_title(lesson) %>
                <.link
                  patch={~p"/courses/#{@book.id}/lessons/#{lesson.id}"}
                  id={"lesson-#{lesson.id}"}
                  class={[
                    "flex items-center gap-3 rounded-xl px-3 py-2.5 text-sm transition-colors",
                    if(@lesson && @lesson.id == lesson.id,
                      do: "#{accent(@book.key).soft} font-semibold",
                      else: "hover:bg-base-200/60"
                    )
                  ]}
                >
                  <span class={[
                    "w-10 shrink-0 text-center font-mono text-xs font-bold",
                    accent(@book.key).text
                  ]}>
                    {number || lesson.position}
                  </span>
                  <span class="min-w-0 flex-1 truncate font-medium">{title}</span>
                  <span class="shrink-0 text-xs text-base-content/40">
                    {lesson.sentence_count} 句
                  </span>
                </.link>
              </li>
            </ol>
          </aside>

          <section :if={@lesson} class="min-w-0">
            <div class="flex items-center gap-4">
              <span
                :if={@lesson_number}
                class={[
                  "flex h-12 shrink-0 items-center justify-center rounded-2xl px-3 font-mono text-lg font-bold text-white shadow-md",
                  accent(@book.key).badge
                ]}
              >
                {@lesson_number}
              </span>
              <div class="min-w-0">
                <h1 class="truncate text-2xl font-bold">{@lesson_title}</h1>
                <p class="mt-0.5 text-sm text-base-content/55">
                  {@book.subtitle} · {length(@lesson.sentences)} 句
                </p>
              </div>
              <.button
                :if={@last_result}
                navigate={~p"/study/sessions/#{@last_result.session.id}"}
                id="last-result"
                variant="text"
                size="sm"
                class="shrink-0 text-base-content/60"
              >
                上次默写：对 {@last_result.stats.correct}/{@last_result.stats.attempts}
              </.button>
              <div class="ml-auto flex shrink-0 items-center gap-2">
                <.learn_button
                  type="nce_lesson"
                  ref_key={to_string(@lesson.id)}
                  learned={@lesson_learned}
                />
                <.button
                  navigate={~p"/courses/#{@book.id}/lessons/#{@lesson.id}/dictation"}
                  id="dictation-link"
                  variant="primary"
                  size="sm"
                >
                  <.icon name="hero-pencil-square" class="size-4" /> 默写练习
                </.button>
              </div>
            </div>

            <.sentence_player
              id={@lesson.id}
              sentences={@lesson.sentences}
              audio_url={@lesson.audio_url}
              show_translation
            >
              <ol id="sentence-list" class="mt-5 space-y-1.5">
                <li
                  :for={{sentence, index} <- Enum.with_index(@lesson.sentences)}
                  data-idx={index}
                  class="flex cursor-pointer items-start gap-3.5 rounded-2xl px-4 py-3 transition-colors duration-200 hover:bg-base-200/60"
                >
                  <span class="sentence-no mt-1 flex size-7 shrink-0 items-center justify-center rounded-full bg-base-200 text-xs font-semibold tabular-nums text-base-content/50 transition-colors duration-200">
                    {index + 1}
                  </span>
                  <div class="min-w-0">
                    <p class="text-lg leading-relaxed">{sentence["english"]}</p>
                    <p
                      :if={sentence["chinese"] != ""}
                      class="cn-line mt-0.5 text-sm leading-relaxed text-base-content/55"
                    >
                      {sentence["chinese"]}
                    </p>
                  </div>
                </li>
              </ol>
            </.sentence_player>
          </section>

          <section :if={@lesson == nil} class="min-w-0">
            <p class="mt-12 text-center text-base-content/50">
              本册还没有课文，请先运行 <code class="font-mono">mix edu_base.import nce</code>
            </p>
          </section>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
