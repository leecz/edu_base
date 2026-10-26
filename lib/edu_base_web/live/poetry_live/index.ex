defmodule EduBaseWeb.PoetryLive.Index do
  use EduBaseWeb, :live_view

  alias EduBase.Cognitive
  alias EduBase.Poetry

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    query = params |> Map.get("q", "") |> String.trim()
    scope = if Map.get(params, "scope") == "author", do: :author, else: :all

    {results, total} =
      if query == "" do
        random = Poetry.random_page()
        {random, length(random)}
      else
        {Poetry.search(query, scope), Poetry.count(query, scope)}
      end

    {:noreply,
     socket
     |> assign(:page_title, "诗词")
     |> assign(:query, query)
     |> assign(:scope, scope)
     |> assign(:search_form, to_form(%{"q" => query}))
     |> assign(:results, results)
     |> assign(:total, total)
     |> assign(:selected_poem, nil)
     |> assign(:poem_learned, nil)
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

    learned =
      case {current_user(socket), selected} do
        {nil, _} -> nil
        {_, nil} -> nil
        {user, poem} -> Cognitive.learning?(user, "poem", poem.digest)
      end

    {:noreply,
     socket
     |> assign(:selected_poem, selected)
     |> assign(:poem_learned, learned)}
  end

  def handle_event("toggle_pinyin", _params, socket) do
    {:noreply, assign(socket, :show_pinyin, not socket.assigns.show_pinyin)}
  end

  def handle_event("close_poem", _params, socket) do
    {:noreply, assign(socket, :selected_poem, nil)}
  end

  def handle_event("toggle_learn", %{"type" => type, "ref_key" => ref_key}, socket) do
    with %EduBase.Accounts.User{} = user <- current_user(socket),
         %{} = poem <- socket.assigns.selected_poem do
      payload = %{
        "title" => poem.title,
        "author" => poem.author,
        "collection" => poem.collection,
        "content" => poem.content
      }

      {:ok, action} = Cognitive.toggle_item(user, type, ref_key, payload)

      {:noreply,
       socket
       |> assign(:poem_learned, action == :added)
       |> put_flash(:info, if(action == :added, do: "已加入学习", else: "已移出学习"))}
    else
      _ -> {:noreply, socket}
    end
  end

  defp current_user(socket), do: socket.assigns.current_scope && socket.assigns.current_scope.user

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full">
        <.header>
          诗词
          <:subtitle>搜索历代诗词（标题 / 作者 / 诗句）</:subtitle>
        </.header>

        <div
          id="poetry-search-bar"
          class="sticky top-16 z-30 mt-6 border-b border-base-300 bg-base-200/95 py-3 backdrop-blur"
        >
          <.form for={@search_form} id="poetry-search-form" phx-submit="search">
            <div class="group flex items-center gap-3 rounded-full border border-base-300 bg-base-100 py-2 pl-5 pr-2 shadow-sm transition-all duration-200 hover:border-base-content/25 hover:shadow-md focus-within:border-primary/60 focus-within:shadow-lg focus-within:shadow-primary/10 focus-within:ring-4 focus-within:ring-primary/10">
              <.icon
                name="hero-magnifying-glass"
                class="size-5 shrink-0 text-base-content/40 transition-colors duration-200 group-focus-within:text-primary"
              />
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
                class="w-full min-w-0 bg-transparent text-lg outline-none placeholder:text-base-content/40"
                id="poetry-search-input"
              />
              <button
                phx-disable-with="搜索中…"
                class="inline-flex h-10 cursor-pointer items-center justify-center rounded-full bg-sky-600 px-6 text-sm text-white shadow-sm shadow-sky-600/25 transition-colors duration-200 hover:bg-sky-500 active:bg-sky-700"
              >
                搜索
              </button>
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
        </div>

        <%= cond do %>
          <% @query == "" and @results == [] -> %>
            <p class="mt-12 text-center text-base-content/50">
              例如：试试搜索「静夜思」、「李白」或「明月几时有」
            </p>
          <% @results == [] -> %>
            <p class="mt-12 text-center text-base-content/60" id="no-results">
              没有找到「{@query}」相关的诗词
            </p>
          <% true -> %>
            <div class={["mt-8 grid items-start gap-5", @selected_poem && "lg:grid-cols-2"]}>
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
                    <h2 class="text-lg font-semibold font-serif">{poem.title}</h2>
                    <p class="mt-1 text-sm text-base-content/60">
                      <span :if={poem.author}>{poem.author} · </span>{poem.collection}
                    </p>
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
                  <.button
                    :if={length(@results) < @total}
                    type="button"
                    id="load-more"
                    phx-click="load_more"
                    phx-disable-with="加载中…"
                    variant="outline"
                    size="sm"
                  >
                    加载更多
                  </.button>
                </div>
                <p class="text-sm text-base-content/50">
                  已显示 {length(@results)} / {@total} 条
                </p>
              </div>

              <div
                :if={@selected_poem}
                id="poem-detail-backdrop"
                phx-click="close_poem"
                aria-hidden="true"
                class="fixed inset-0 z-40 bg-black/30 backdrop-blur-[2px] lg:hidden"
              />
              <.poem_detail
                :if={@selected_poem}
                poem={@selected_poem}
                show_pinyin={@show_pinyin}
                learned={@poem_learned}
              />
            </div>
        <% end %>

        <.button
          type="button"
          id="back-to-top"
          phx-hook=".BackToTop"
          aria-label="返回顶部"
          variant="primary"
          circle
          class="fixed right-6 bottom-6 z-40 shadow-lg opacity-0 pointer-events-none transition-opacity duration-200"
        >
          <.icon name="hero-arrow-up" class="w-5 h-5" />
        </.button>
        <script :type={Phoenix.LiveView.ColocatedHook} name=".BackToTop">
          export default {
            mounted() {
              let ticking = false
              this.onScroll = () => {
                if (ticking) return
                ticking = true
                requestAnimationFrame(() => {
                  const show = window.scrollY > 400
                  this.el.classList.toggle("opacity-0", !show)
                  this.el.classList.toggle("pointer-events-none", !show)
                  ticking = false
                })
              }
              this.onClick = () => window.scrollTo({ top: 0, behavior: "smooth" })
              window.addEventListener("scroll", this.onScroll, { passive: true })
              this.el.addEventListener("click", this.onClick)
              this.onScroll()
            },
            destroyed() {
              window.removeEventListener("scroll", this.onScroll)
              this.el.removeEventListener("click", this.onClick)
            }
          }
        </script>
      </div>
    </Layouts.app>
    """
  end

  attr :poem, :any, required: true
  attr :show_pinyin, :boolean, default: false
  attr :learned, :any, default: nil

  # 详情面板：窄屏为底部滑上弹窗，桌面端固定为右侧栏
  defp poem_detail(assigns) do
    ~H"""
    <div
      id={"poem-detail-#{@poem.id}"}
      tabindex="-1"
      phx-mounted={JS.focus()}
      class={[
        "border-primary/30 bg-base-100 p-6 outline-none",
        "max-lg:fixed max-lg:inset-x-0 max-lg:bottom-0 max-lg:z-50 max-lg:max-h-[85vh] max-lg:overflow-y-auto",
        "max-lg:rounded-t-2xl max-lg:border-t max-lg:shadow-2xl max-lg:animate-slide-up",
        "lg:scroll-mt-48 lg:rounded-2xl lg:border lg:shadow-sm",
        "lg:sticky lg:top-48 lg:col-start-2 lg:row-start-1 lg:max-h-[calc(100vh-13rem)] lg:overflow-y-auto"
      ]}
    >
      <div class="flex items-start gap-3">
        <div>
          <h2 class="text-2xl font-semibold font-serif">{@poem.title}</h2>
          <p class="mt-1 text-sm text-base-content/60">
            <span :if={@poem.author}>{@poem.author} · </span>{@poem.collection}
          </p>
        </div>
        <div class="ml-auto flex shrink-0 items-center gap-1">
          <.learn_button type="poem" ref_key={@poem.digest} learned={@learned} />
          <.button
            :if={@poem.pinyin}
            type="button"
            id="toggle-pinyin"
            phx-click="toggle_pinyin"
            variant="text"
            size="sm"
            class="text-base-content/60"
          >
            {if(@show_pinyin, do: "隐藏拼音", else: "显示拼音")}
          </.button>
          <.button
            type="button"
            id="close-poem-detail"
            phx-click="close_poem"
            aria-label="关闭详情"
            variant="text"
            size="sm"
            circle
            class="text-base-content/60"
          >
            <.icon name="hero-x-mark" class="w-5 h-5" />
          </.button>
        </div>
      </div>

      <div class="mt-4">
        <%= if @show_pinyin and @poem.pinyin do %>
          <p
            :for={line <- Poetry.aligned_lines(@poem.content, @poem.pinyin)}
            class="mt-1.5 text-lg md:text-xl leading-loose font-serif"
          >
            <ruby :for={{char, pinyin} <- line} class="mx-0.5">
              {char}
              <rt :if={pinyin} class="text-xs font-sans text-base-content/60">{pinyin}</rt>
            </ruby>
          </p>
        <% else %>
          <p
            :for={line <- String.split(@poem.content, "\n", trim: true)}
            class="mt-1.5 text-lg md:text-xl leading-loose font-serif"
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
    <section
      :if={@text}
      class="mt-5 rounded-r-xl border-l-[3px] border-primary/60 bg-base-200 p-4"
    >
      <h3 class="text-sm font-semibold text-base-content/50 tracking-wide">{@title}</h3>
      <p class="mt-2 max-w-[38rem] text-sm md:text-base leading-[1.75] text-pretty text-base-content/75 whitespace-pre-line">
        {@text}
      </p>
    </section>
    """
  end
end
