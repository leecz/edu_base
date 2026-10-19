defmodule EduBaseWeb.CoursesLive.Index do
  use EduBaseWeb, :live_view

  import EduBaseWeb.CoursesLive.Components

  alias EduBase.Courses

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def handle_params(_params, _uri, socket) do
    {:noreply,
     socket
     |> assign(:page_title, "新概念英语")
     |> assign(:books, Courses.list_books(except_key: Courses.englishpod_key()))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full max-w-4xl">
        <.header>
          新概念英语
          <:subtitle>全四册课文朗读 · 单句点读 · 中英对照</:subtitle>
        </.header>

        <div :if={@books == []} class="mt-12 text-center text-base-content/50">
          课程数据尚未导入，请先运行 <code class="font-mono">mix edu_base.import nce</code>
        </div>

        <div id="book-list" class="mt-10 grid gap-6 sm:grid-cols-2">
          <.link
            :for={book <- @books}
            navigate={~p"/courses/#{book.id}"}
            id={"book-#{book.id}"}
            class={[
              "group relative overflow-hidden rounded-3xl border border-base-300 bg-base-100 p-7 shadow-sm",
              "transition-all duration-300 hover:-translate-y-1 hover:shadow-xl",
              accent(book.key).hover_border
            ]}
          >
            <div class={[
              "absolute -right-12 -top-12 size-44 rounded-full opacity-10 transition-transform duration-500 group-hover:scale-125",
              accent(book.key).badge
            ]} />
            <div class="relative flex items-center justify-between">
              <span class={[
                "flex size-14 items-center justify-center rounded-2xl text-2xl font-bold text-white shadow-lg",
                accent(book.key).badge
              ]}>
                {book_number(book.key)}
              </span>
              <span
                :if={book.level}
                class="rounded-full bg-base-200 px-3 py-1 text-xs text-base-content/60"
              >
                {book.level}
              </span>
            </div>
            <h2 class="relative mt-5 text-xl font-bold">{book.title}</h2>
            <p :if={book.subtitle} class="relative mt-1 text-sm italic text-base-content/55">
              {book.subtitle}
            </p>
            <div class="relative mt-7 flex items-center justify-between">
              <span class="text-sm text-base-content/50">{book.lesson_count} 篇课文</span>
              <span class={[
                "inline-flex items-center gap-1 text-sm font-semibold",
                accent(book.key).text
              ]}>
                开始学习
                <.icon
                  name="hero-arrow-right"
                  class="size-4 transition-transform duration-300 group-hover:translate-x-1"
                />
              </span>
            </div>
          </.link>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
