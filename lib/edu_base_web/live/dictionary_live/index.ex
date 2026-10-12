defmodule EduBaseWeb.DictionaryLive.Index do
  use EduBaseWeb, :live_view

  import EduBaseWeb.DictionaryLive.Chinese.EntryComponents

  alias EduBase.Dictionary.Chinese
  alias EduBase.Dictionary.Chinese.Word

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    dict = Map.get(params, "dict", "zh")
    query = params |> Map.get("q", "") |> String.trim()

    {results, suggestions} =
      if dict == "zh" and query != "" do
        results = Chinese.search(query)

        suggestions =
          if results.characters == [] and results.words == [] do
            Chinese.suggest(query)
          else
            []
          end

        {results, suggestions}
      else
        {nil, []}
      end

    {:noreply,
     socket
     |> assign(:page_title, "词典")
     |> assign(:dict, dict)
     |> assign(:query, query)
     |> assign(:search_form, to_form(%{"q" => query}))
     |> assign(:results, results)
     |> assign(:suggestions, suggestions)
     |> assign(:entry, nil)
     |> assign(:selected_query, nil)
     |> assign(:entry_characters, [])}
  end

  @impl true
  def handle_event("search", %{"dict" => dict, "q" => query}, socket) do
    {:noreply, push_patch(socket, to: ~p"/dictionary?#{%{dict: dict, q: query}}")}
  end

  def handle_event("show_entry", %{"query" => query}, socket) do
    {:noreply, assign_entry(socket, query)}
  end

  defp assign_entry(socket, query) do
    if String.length(query) == 1 do
      case Chinese.lookup_character(query) do
        nil ->
          assign(socket, entry: nil, selected_query: nil)

        char ->
          socket
          |> assign(:entry, {:character, char})
          |> assign(:selected_query, char.char)
      end
    else
      case Chinese.lookup_word(query) do
        nil ->
          assign(socket, entry: nil, selected_query: nil)

        word ->
          socket
          |> assign(:entry, {:word, word})
          |> assign(:selected_query, word.word)
          |> assign(:entry_characters, Chinese.word_characters(word))
      end
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class={[
        "mx-auto transition-[max-width]",
        if(@entry, do: "max-w-2xl lg:max-w-6xl", else: "max-w-2xl")
      ]}>
        <.header>
          词典
          <:subtitle>查汉字、词语、成语，也支持拼音（可不标声调）</:subtitle>
        </.header>

        <div class="mt-6 flex gap-2" role="tablist" id="dict-tabs">
          <.link
            patch={~p"/dictionary?#{%{dict: "zh", q: @query}}"}
            role="tab"
            aria-selected={@dict == "zh"}
            class={[
              "rounded-full px-5 py-2 text-sm font-medium transition-colors",
              if(@dict == "zh",
                do: "bg-primary text-primary-content",
                else: "bg-base-200 text-base-content/70 hover:bg-base-300"
              )
            ]}
          >
            中文
          </.link>
          <.link
            patch={~p"/dictionary?#{%{dict: "en"}}"}
            role="tab"
            aria-selected={@dict == "en"}
            class={[
              "rounded-full px-5 py-2 text-sm font-medium transition-colors",
              if(@dict == "en",
                do: "bg-primary text-primary-content",
                else: "bg-base-200 text-base-content/70 hover:bg-base-300"
              )
            ]}
          >
            英文
          </.link>
        </div>

        <%= if @dict == "zh" do %>
          <.form for={@search_form} id="dict-search-form" phx-submit="search" class="mt-6">
            <input type="hidden" name="dict" value="zh" />
            <div class="flex gap-2">
              <input
                type="search"
                name="q"
                value={@query}
                placeholder="输入汉字、词语、成语或拼音…"
                autocomplete="off"
                spellcheck="false"
                phx-mounted={JS.focus()}
                class="input input-bordered input-lg w-full"
                id="dict-search-input"
              />
              <.button variant="primary" class="btn-lg">查词</.button>
            </div>
          </.form>

          <%= cond do %>
            <% @results == nil -> %>
              <p class="mt-12 text-center text-base-content/50">
                例如：试试搜索「永」、「学习」或拼音「yong」
              </p>
            <% @results.characters == [] and @results.words == [] -> %>
              <div class="mt-12 text-center" id="no-results">
                <p class="text-base-content/60">没有找到「{@query}」相关的词条</p>
                <div :if={@suggestions != []} class="mt-4">
                  <p class="text-sm text-base-content/50">你是不是想查：</p>
                  <div class="mt-2 flex flex-wrap justify-center gap-2">
                    <.link
                      :for={word <- @suggestions}
                      patch={~p"/dictionary?#{%{dict: "zh", q: word}}"}
                      class="rounded-full bg-base-200 px-4 py-1.5 text-sm hover:bg-base-300 transition-colors"
                    >
                      {word}
                    </.link>
                  </div>
                </div>
              </div>
            <% true -> %>
              <% char_entry? = match?({:character, _}, @entry) %>
              <div class={["mt-8 grid items-start gap-8", @entry && "lg:grid-cols-2"]}>
                <div
                  :if={@results.characters != []}
                  id="char-results"
                  class="lg:col-start-1 lg:row-start-1"
                >
                  <h2 class="text-sm font-semibold text-base-content/50 uppercase tracking-wide">
                    汉字
                  </h2>
                  <div class="mt-3 grid grid-cols-3 gap-3">
                    <button
                      :for={char <- @results.characters}
                      type="button"
                      phx-click="show_entry"
                      phx-value-query={char.char}
                      class={[
                        "cursor-pointer rounded-xl border border-base-300 bg-base-100 p-4 text-center hover:border-primary hover:shadow-sm transition-all",
                        @selected_query == char.char && "border-primary shadow-sm"
                      ]}
                    >
                      <%= if path = Chinese.stroke_data_path(char.char) do %>
                        <div
                          id={"stroke-tile-#{char.char}"}
                          phx-hook=".StrokeLoop"
                          phx-update="ignore"
                          data-url={path}
                          class="mx-auto h-12 w-12"
                        >
                          <%!-- 笔顺加载失败时保留字形兜底 --%>
                          <div class="flex h-full items-center justify-center text-3xl font-serif">
                            {char.char}
                          </div>
                        </div>
                      <% else %>
                        <div class="flex h-12 items-center justify-center text-3xl font-serif">
                          {char.char}
                        </div>
                      <% end %>
                      <div class="mt-1 text-sm text-base-content/60">{char.pinyin}</div>
                    </button>
                  </div>
                </div>

                <script :type={Phoenix.LiveView.ColocatedHook} name=".StrokeLoop">
                  export default {
                    mounted() { this.load() },
                    destroyed() { clearTimeout(this._timer) },
                    async load() {
                      try {
                        const res = await fetch(this.el.dataset.url)
                        if (!res.ok) return
                        const data = await res.json()
                        this.build(data)
                        this.loop()
                      } catch (e) { /* 静默降级：笔顺加载失败时字卡仅显示拼音 */ }
                    },
                    build(data) {
                      const strokes = data.strokes || []
                      const medians = data.medians || []
                      const ns = "http://www.w3.org/2000/svg"

                      const svg = document.createElementNS(ns, "svg")
                      svg.setAttribute("viewBox", "0 0 1024 1024")
                      svg.classList.add("h-full", "w-full")

                      const group = document.createElementNS(ns, "g")
                      group.setAttribute("transform", "scale(1, -1) translate(0, -900)")
                      svg.appendChild(group)

                      strokes.forEach((d) => {
                        const ghost = document.createElementNS(ns, "path")
                        ghost.setAttribute("d", d)
                        ghost.setAttribute("fill", "currentColor")
                        ghost.setAttribute("opacity", "0.12")
                        group.appendChild(ghost)
                      })

                      this.solids = strokes.map((d) => {
                        const solid = document.createElementNS(ns, "path")
                        solid.setAttribute("d", d)
                        solid.setAttribute("fill", "currentColor")
                        solid.setAttribute("opacity", "0")
                        group.appendChild(solid)
                        return solid
                      })

                      this.pens = medians.map((points) => {
                        const d = "M " + points.map(([x, y]) => `${x} ${y}`).join(" L ")
                        const pen = document.createElementNS(ns, "path")
                        pen.setAttribute("d", d)
                        pen.setAttribute("fill", "none")
                        pen.setAttribute("stroke", "#e11d48")
                        pen.setAttribute("stroke-width", "90")
                        pen.setAttribute("stroke-linecap", "round")
                        pen.setAttribute("opacity", "0")
                        group.appendChild(pen)
                        return pen
                      })

                      this.el.replaceChildren(svg)
                    },
                    async loop() {
                      this.solids.forEach((s) => s.setAttribute("opacity", "0"))
                      for (let i = 0; i < this.pens.length; i++) { await this.draw(i) }
                      this._timer = setTimeout(() => this.loop(), 1000)
                    },
                    draw(i) {
                      return new Promise((resolve) => {
                        const pen = this.pens[i]
                        const len = pen.getTotalLength()
                        pen.style.strokeDasharray = `${len}px`
                        pen.style.strokeDashoffset = `${len}px`
                        pen.setAttribute("opacity", "0.35")
                        const duration = Math.min(600, Math.max(150, len * 0.6))
                        const anim = pen.animate(
                          [{ strokeDashoffset: `${len}px` }, { strokeDashoffset: "0px" }],
                          { duration, easing: "ease-in-out", fill: "forwards" }
                        )
                        anim.onfinish = () => {
                          pen.setAttribute("opacity", "0")
                          this.solids[i] && this.solids[i].setAttribute("opacity", "1")
                          resolve()
                        }
                      })
                    }
                  }
                </script>

                <.entry_detail_panel
                  :if={char_entry? and @results.characters != []}
                  entry={@entry}
                  selected_query={@selected_query}
                  entry_characters={@entry_characters}
                />

                <div :if={@results.words != []} id="word-results" class="lg:col-start-1">
                  <h2 class="text-sm font-semibold text-base-content/50 uppercase tracking-wide">
                    词语 · 成语
                  </h2>
                  <ul class="mt-3 divide-y divide-base-300 rounded-xl border border-base-300 bg-base-100">
                    <li :for={word <- @results.words}>
                      <button
                        type="button"
                        phx-click="show_entry"
                        phx-value-query={word.word}
                        class={[
                          "flex w-full cursor-pointer items-baseline gap-3 px-4 py-3 text-left hover:bg-base-200/50 transition-colors",
                          @selected_query == word.word && "bg-base-200/60"
                        ]}
                      >
                        <span class="text-lg font-medium shrink-0">{word.word}</span>
                        <span class="text-sm text-base-content/60 shrink-0">{word.pinyin}</span>
                        <span :if={Word.idiom?(word)} class="badge badge-sm badge-outline shrink-0">
                          成语
                        </span>
                        <span class="truncate text-sm text-base-content/70">{word.definition}</span>
                      </button>
                    </li>
                  </ul>
                </div>

                <.entry_detail_panel
                  :if={@entry && not (char_entry? and @results.characters != [])}
                  entry={@entry}
                  selected_query={@selected_query}
                  entry_characters={@entry_characters}
                />
              </div>
          <% end %>
        <% else %>
          <div class="mt-12 text-center text-base-content/50" id="en-placeholder">
            英文词典即将上线，敬请期待
          </div>
        <% end %>
      </div>
    </Layouts.app>
    """
  end

  attr :entry, :any, required: true
  attr :selected_query, :string, required: true
  attr :entry_characters, :list, default: []

  # 详情面板：移动端紧跟被点击的结果区块，桌面端固定为右侧栏
  defp entry_detail_panel(assigns) do
    ~H"""
    <div
      id={"entry-detail-#{@selected_query}"}
      tabindex="-1"
      phx-mounted={JS.focus()}
      class="scroll-mt-24 rounded-2xl border border-primary/30 bg-base-100 p-6 shadow-sm outline-none lg:sticky lg:top-24 lg:col-start-2 lg:row-start-1 lg:row-span-2 lg:max-h-[calc(100vh-8rem)] lg:overflow-y-auto"
    >
      <%= case @entry do %>
        <% {:character, char} -> %>
          <.character_detail char={char} />
        <% {:word, word} -> %>
          <.word_detail word={word} characters={@entry_characters} />
      <% end %>
    </div>
    """
  end
end
