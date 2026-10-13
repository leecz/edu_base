defmodule EduBaseWeb.PoetryLive.Index do
  use EduBaseWeb, :live_view

  alias EduBase.Poetry

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    query = params |> Map.get("q", "") |> String.trim()
    scope = if Map.get(params, "scope") == "author", do: :author, else: :all

    results = if query == "", do: nil, else: Poetry.search(query, scope)
    total = if query == "", do: 0, else: Poetry.count(query, scope)

    {:noreply,
     socket
     |> assign(:page_title, "诗词")
     |> assign(:query, query)
     |> assign(:scope, scope)
     |> assign(:search_form, to_form(%{"q" => query}))
     |> assign(:results, results)
     |> assign(:total, total)
     |> assign(:selected_poem, nil)
     |> assign(:show_pinyin, false)}
  end

  @impl true
  def handle_event("search", %{"q" => query} = params, socket) do
    scope = if Map.get(params, "scope") == "author", do: "author", else: "all"
    {:noreply, push_patch(socket, to: ~p"/poetry?#{%{q: query, scope: scope}}")}
  end

  def handle_event("load_more", _params, socket) do
    %{query: query, scope: scope, results: results} = socket.assigns
    more = Poetry.search(query, scope, offset: length(results))
    {:noreply, assign(socket, :results, results ++ more)}
  end

  def handle_event("show_poem", %{"id" => id}, socket) do
    selected = Enum.find(socket.assigns.results || [], &(to_string(&1.id) == id))
    {:noreply, assign(socket, :selected_poem, selected)}
  end

  def handle_event("toggle_pinyin", _params, socket) do
    {:noreply, assign(socket, :show_pinyin, not socket.assigns.show_pinyin)}
  end

  def handle_event("close_poem", _params, socket) do
    {:noreply, assign(socket, :selected_poem, nil)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto max-w-3xl transition-[max-width] lg:max-w-7xl">
        <.header>
          诗词
          <:subtitle>搜索历代诗词（标题 / 作者 / 诗句）</:subtitle>
        </.header>

        <.form for={@search_form} id="poetry-search-form" phx-submit="search" class="mt-6">
          <div class="flex gap-2">
            <input
              type="search"
              name="q"
              value={@query}
              placeholder={
                if(@scope == :author,
                  do: "输入作者名，如「李白」「苏轼」…",
                  else: "输入诗题、作者或诗句，如「静夜思」「李白」「明月」…"
                )
              }
              autocomplete="off"
              spellcheck="false"
              phx-mounted={JS.focus()}
              class="input input-bordered input-lg w-full"
              id="poetry-search-input"
            />
            <.button
              class="btn btn-lg gap-2 rounded-lg border-0 bg-sky-600 px-6 text-white shadow-md shadow-sky-600/25 transition-all duration-200 hover:-translate-y-0.5 hover:bg-sky-500 hover:shadow-lg hover:shadow-sky-600/35 active:translate-y-0 active:bg-sky-700 active:shadow-md"
              phx-disable-with="搜索中…"
            >
              <.icon name="hero-magnifying-glass" class="w-5 h-5" /> 搜索
            </.button>
          </div>
          <div class="mt-3 flex items-center gap-5 px-1">
            <label class="flex cursor-pointer items-center gap-1.5 text-sm text-base-content/70">
              <input
                type="radio"
                name="scope"
                value="all"
                id="poetry-scope-all"
                checked={@scope == :all}
                class="radio radio-sm radio-primary"
              /> 全部
            </label>
            <label class="flex cursor-pointer items-center gap-1.5 text-sm text-base-content/70">
              <input
                type="radio"
                name="scope"
                value="author"
                id="poetry-scope-author"
                checked={@scope == :author}
                class="radio radio-sm radio-primary"
              /> 仅作者
            </label>
          </div>
        </.form>

        <%= cond do %>
          <% @results == nil -> %>
            <p class="mt-12 text-center text-base-content/50">
              例如：试试搜索「静夜思」、「李白」或「明月几时有」
            </p>
          <% @results == [] -> %>
            <p class="mt-12 text-center text-base-content/60" id="no-results">
              没有找到「{@query}」相关的诗词
            </p>
          <% true -> %>
            <div class={["mt-8 grid items-start gap-8", @selected_poem && "lg:grid-cols-2"]}>
              <ul id="poem-results" class="space-y-4 lg:col-start-1 lg:row-start-1">
                <li :for={poem <- @results}>
                  <button
                    type="button"
                    phx-click="show_poem"
                    phx-value-id={poem.id}
                    class={[
                      "w-full cursor-pointer rounded-xl border border-base-300 bg-base-100 p-5 text-left hover:border-primary/50 hover:shadow-sm transition-all",
                      @selected_poem && @selected_poem.id == poem.id && "border-primary shadow-sm"
                    ]}
                  >
                    <div class="flex items-baseline gap-3 flex-wrap">
                      <h2 class="text-lg font-semibold font-serif">{poem.title}</h2>
                      <span :if={poem.author} class="text-sm text-base-content/60">
                        {poem.author}
                      </span>
                      <span class="badge badge-sm badge-outline">{poem.collection}</span>
                    </div>
                    <p
                      :for={line <- poem.content |> String.split("\n", trim: true) |> Enum.take(2)}
                      class="mt-1.5 leading-relaxed text-base-content/80 font-serif"
                    >
                      {line}
                    </p>
                  </button>
                </li>
              </ul>

              <div class="flex w-full items-center justify-between gap-2 pt-2 lg:col-start-1 lg:row-start-2">
                <div>
                  <button
                    :if={length(@results) < @total}
                    type="button"
                    id="load-more"
                    phx-click="load_more"
                    phx-disable-with="加载中…"
                    class="btn btn-outline btn-sm"
                  >
                    加载更多
                  </button>
                </div>
                <p class="text-sm text-base-content/50">
                  已显示 {length(@results)} / {@total} 条
                </p>
              </div>

              <.poem_detail :if={@selected_poem} poem={@selected_poem} show_pinyin={@show_pinyin} />
            </div>
        <% end %>
      </div>
    </Layouts.app>
    """
  end

  attr :poem, :any, required: true
  attr :show_pinyin, :boolean, default: false

  # 详情面板：移动端跟在结果列表下方，桌面端固定为右侧栏
  defp poem_detail(assigns) do
    ~H"""
    <div
      id={"poem-detail-#{@poem.id}"}
      tabindex="-1"
      phx-mounted={JS.focus()}
      class="scroll-mt-24 rounded-2xl border border-primary/30 bg-base-100 p-6 shadow-sm outline-none lg:sticky lg:top-24 lg:col-start-2 lg:row-start-1 lg:max-h-[calc(100vh-8rem)] lg:overflow-y-auto"
    >
      <div class="flex items-baseline gap-3 flex-wrap">
        <h2 class="text-2xl font-semibold font-serif">{@poem.title}</h2>
        <span :if={@poem.author} class="text-base-content/60">{@poem.author}</span>
        <span class="badge badge-outline">{@poem.collection}</span>
        <div class="ml-auto flex items-center gap-1">
          <button
            :if={@poem.pinyin}
            type="button"
            id="toggle-pinyin"
            phx-click="toggle_pinyin"
            class="btn btn-sm btn-ghost text-base-content/60"
          >
            {if(@show_pinyin, do: "隐藏拼音", else: "显示拼音")}
          </button>
          <button
            type="button"
            id="close-poem-detail"
            phx-click="close_poem"
            aria-label="关闭详情"
            class="btn btn-sm btn-ghost btn-circle text-base-content/60"
          >
            <.icon name="hero-x-mark" class="w-5 h-5" />
          </button>
        </div>
      </div>

      <div class="mt-4">
        <%= if @show_pinyin and @poem.pinyin do %>
          <p
            :for={line <- Poetry.aligned_lines(@poem.content, @poem.pinyin)}
            class="mt-1.5 text-lg leading-loose font-serif"
          >
            <ruby :for={{char, pinyin} <- line} class="mx-0.5">
              {char}
              <rt :if={pinyin} class="text-xs font-sans text-base-content/60">{pinyin}</rt>
            </ruby>
          </p>
        <% else %>
          <p
            :for={line <- String.split(@poem.content, "\n", trim: true)}
            class="mt-1.5 text-lg leading-relaxed font-serif"
          >
            {line}
          </p>
        <% end %>
      </div>

      <.poem_section title="译文" text={@poem.translation} />
      <.poem_section title="注释" text={@poem.notes} />
      <.poem_section title="赏析" text={@poem.appreciation} />
    </div>
    """
  end

  attr :title, :string, required: true
  attr :text, :string, default: nil

  defp poem_section(assigns) do
    ~H"""
    <section :if={@text} class="mt-5">
      <h3 class="text-sm font-semibold text-base-content/50 uppercase tracking-wide">{@title}</h3>
      <p class="mt-2 text-sm leading-relaxed text-base-content/75 whitespace-pre-line">{@text}</p>
    </section>
    """
  end
end
