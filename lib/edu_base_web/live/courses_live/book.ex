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
          <button
            type="button"
            id="sidebar-toggle"
            phx-click="toggle_sidebar"
            class="btn btn-outline btn-sm"
          >
            <.icon name="hero-bars-3" class="size-4" /> 章节列表
          </button>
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
              <button
                type="button"
                id="sidebar-close"
                phx-click="toggle_sidebar"
                aria-label="收起章节列表"
                class="btn btn-ghost btn-sm btn-circle"
              >
                <.icon name="hero-x-mark" class="size-5" />
              </button>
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
              <.link
                :if={@last_result}
                navigate={~p"/study/sessions/#{@last_result.session.id}"}
                id="last-result"
                class="btn btn-ghost btn-sm shrink-0 text-base-content/60"
              >
                上次默写：对 {@last_result.stats.correct}/{@last_result.stats.attempts}
              </.link>
              <div class="ml-auto flex shrink-0 items-center gap-2">
                <.learn_button
                  type="nce_lesson"
                  ref_key={to_string(@lesson.id)}
                  learned={@lesson_learned}
                />
                <.link
                  navigate={~p"/courses/#{@book.id}/lessons/#{@lesson.id}/dictation"}
                  id="dictation-link"
                  class="btn btn-primary btn-sm"
                >
                  <.icon name="hero-pencil-square" class="size-4" /> 默写练习
                </.link>
              </div>
            </div>

            <div
              id={"lesson-player-#{@lesson.id}"}
              phx-hook=".LessonPlayer"
              phx-update="ignore"
              data-sentences={Jason.encode!(@lesson.sentences)}
              class="mt-6"
            >
              <div class="sticky top-16 z-30 rounded-2xl border border-base-300 bg-base-100/95 p-4 shadow-md backdrop-blur">
                <audio
                  id="lesson-audio"
                  controls
                  preload="none"
                  src={@lesson.audio_url}
                  class="w-full"
                ></audio>
                <div class="mt-3 flex flex-wrap items-center gap-2">
                  <button
                    type="button"
                    id="toggle-translation"
                    data-toggle-cn
                    class="btn btn-outline btn-sm"
                  >
                    隐藏译文
                  </button>
                  <button
                    type="button"
                    id="toggle-loop"
                    data-toggle-loop
                    class="btn btn-outline btn-sm"
                  >
                    单句循环
                  </button>
                  <button
                    type="button"
                    id="toggle-speed"
                    data-speed
                    class="btn btn-outline btn-sm w-16"
                  >
                    1x
                  </button>
                  <p class="ml-auto hidden text-xs text-base-content/45 sm:block">
                    点击任意句子单句点读
                  </p>
                </div>
              </div>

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
            </div>

            <script :type={Phoenix.LiveView.ColocatedHook} name=".LessonPlayer">
              export default {
                mounted() {
                  this.audio = this.el.querySelector("audio")
                  this.sentences = JSON.parse(this.el.dataset.sentences || "[]")
                  this.items = [...this.el.querySelectorAll("[data-idx]")]
                  this.stopAt = null
                  this.segment = null
                  this.current = -1
                  this.seeking = false
                  this.loop = false
                  this.speeds = [1, 0.75, 0.5, 1.25]
                  this.speedIndex = 0

                  this.items.forEach((item) => {
                    item.addEventListener("click", () => this.playSegment(Number(item.dataset.idx)))
                  })

                  this.audio.addEventListener("timeupdate", () => this.onTimeUpdate())
                  this.audio.addEventListener("seeked", () => { this.seeking = false })

                  const cnToggle = this.el.querySelector("[data-toggle-cn]")
                  cnToggle.addEventListener("click", () => {
                    const hidden = this.el.classList.toggle("hide-cn")
                    cnToggle.textContent = hidden ? "显示译文" : "隐藏译文"
                    this.el.querySelectorAll(".cn-line").forEach((el) => el.classList.toggle("hidden", hidden))
                  })

                  const loopBtn = this.el.querySelector("[data-toggle-loop]")
                  loopBtn.addEventListener("click", () => {
                    this.loop = !this.loop
                    loopBtn.classList.toggle("btn-primary", this.loop)
                    loopBtn.classList.toggle("btn-outline", !this.loop)
                  })

                  const speedBtn = this.el.querySelector("[data-speed]")
                  speedBtn.addEventListener("click", () => {
                    this.speedIndex = (this.speedIndex + 1) % this.speeds.length
                    const rate = this.speeds[this.speedIndex]
                    this.audio.playbackRate = rate
                    speedBtn.textContent = `${rate}x`
                  })
                },
                playSegment(index) {
                  const sentence = this.sentences[index]
                  if (!sentence) return
                  const next = this.sentences[index + 1]
                  this.segment = index
                  this.stopAt = next ? next.time : null
                  // seek 期间的 timeupdate 仍按旧时间计算，先锁定高亮到目标句
                  this.seeking = true
                  this.audio.currentTime = sentence.time
                  this.setActive(index)
                  this.audio.play()
                },
                onTimeUpdate() {
                  const t = this.audio.currentTime
                  if (this.stopAt !== null && t >= this.stopAt - 0.05) {
                    if (this.loop && this.segment !== null) {
                      this.seeking = true
                      this.audio.currentTime = this.sentences[this.segment].time
                    } else {
                      this.audio.pause()
                      this.stopAt = null
                      this.segment = null
                    }
                  }
                  if (this.seeking) return
                  let index = -1
                  for (let i = this.sentences.length - 1; i >= 0; i--) {
                    if (t >= this.sentences[i].time) { index = i; break }
                  }
                  this.setActive(index)
                },
                setActive(index) {
                  if (index === this.current) return
                  this.current = index
                  this.items.forEach((item, i) => {
                    const active = i === index
                    item.classList.toggle("bg-primary/10", active)
                    const chip = item.querySelector(".sentence-no")
                    chip.classList.toggle("bg-primary", active)
                    chip.classList.toggle("text-white", active)
                    chip.classList.toggle("bg-base-200", !active)
                    chip.classList.toggle("text-base-content/50", !active)
                  })
                  const item = this.items[index]
                  if (item) item.scrollIntoView({ block: "nearest", behavior: "smooth" })
                }
              }
            </script>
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
