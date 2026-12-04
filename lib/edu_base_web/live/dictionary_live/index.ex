defmodule EduBaseWeb.DictionaryLive.Index do
  use EduBaseWeb, :live_view

  import EduBaseWeb.DictionaryLive.Chinese.EntryComponents

  alias EduBase.Cognitive
  alias EduBase.Dictionary.Chinese
  alias EduBase.Dictionary.Chinese.Word

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    query = params |> Map.get("q", "") |> String.trim()

    {results, suggestions} =
      if query == "" do
        {Chinese.random_entries(), []}
      else
        results = Chinese.search(query)

        suggestions =
          if results.characters == [] and results.words == [] do
            Chinese.suggest(query)
          else
            []
          end

        {results, suggestions}
      end

    {:noreply,
     socket
     |> assign(:page_title, "中文词典")
     |> assign(:query, query)
     |> assign(:search_form, to_form(%{"q" => query}))
     |> assign(:results, results)
     |> assign(:suggestions, suggestions)
     |> assign(:entry, nil)
     |> assign(:entry_learned, nil)
     |> assign(:selected_query, nil)
     |> assign(:entry_characters, [])}
  end

  @impl true
  def handle_event("search", %{"q" => query}, socket) do
    {:noreply, push_patch(socket, to: ~p"/dictionary/cn?#{%{q: query}}")}
  end

  def handle_event("show_entry", %{"query" => query}, socket) do
    {:noreply, assign_entry(socket, query)}
  end

  def handle_event("toggle_learn", %{"type" => type, "ref_key" => ref_key}, socket) do
    with %EduBase.Accounts.User{} = user <- current_user(socket),
         payload when not is_nil(payload) <- learn_payload(socket.assigns.entry) do
      {:ok, action} = Cognitive.toggle_item(user, type, ref_key, payload)

      {:noreply,
       socket
       |> assign(:entry_learned, action == :added)
       |> put_flash(:info, if(action == :added, do: "已加入学习", else: "已移出学习"))}
    else
      _ -> {:noreply, socket}
    end
  end

  # 词条摘要（复习卡片背面用），jsonb 统一字符串键
  defp learn_payload({:character, char}),
    do: %{"char" => char.char, "pinyin" => char.pinyin, "definition" => char.definition}

  defp learn_payload({:word, word}),
    do: %{"word" => word.word, "pinyin" => word.pinyin, "definition" => word.definition}

  defp learn_payload(_), do: nil

  defp learned?(socket, type, ref_key) do
    case current_user(socket) do
      nil -> nil
      user -> Cognitive.learning?(user, type, ref_key)
    end
  end

  defp current_user(socket), do: socket.assigns.current_scope && socket.assigns.current_scope.user

  defp assign_entry(socket, query) do
    if String.length(query) == 1 do
      case Chinese.lookup_character(query) do
        nil ->
          assign(socket, entry: nil, selected_query: nil)

        char ->
          socket
          |> assign(:entry, {:character, char})
          |> assign(:entry_learned, learned?(socket, "chinese_char", char.char))
          |> assign(:selected_query, char.char)
      end
    else
      case Chinese.lookup_word(query) do
        nil ->
          assign(socket, entry: nil, selected_query: nil)

        word ->
          socket
          |> assign(:entry, {:word, word})
          |> assign(:entry_learned, learned?(socket, "chinese_word", word.word))
          |> assign(:selected_query, word.word)
          |> assign(:entry_characters, Chinese.word_characters(word))
      end
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full max-w-4xl">
        <.header>
          中文词典
          <:subtitle>查汉字、词语、成语，也支持拼音（可不标声调）</:subtitle>
        </.header>

        <.form for={@search_form} id="dict-search-form" phx-submit="search" class="mt-6">
          <div class="group flex items-center gap-3 rounded-full border border-base-300 bg-base-100 py-2 pl-5 pr-2 shadow-sm transition-all duration-200 hover:border-base-content/25 hover:shadow-md focus-within:border-primary/60 focus-within:shadow-lg focus-within:shadow-primary/10 focus-within:ring-4 focus-within:ring-primary/10">
            <.icon
              name="hero-magnifying-glass"
              class="size-5 shrink-0 text-base-content/40 transition-colors duration-200 group-focus-within:text-primary"
            />
            <input
              type="search"
              name="q"
              value={@query}
              placeholder="输入汉字、词语、成语或拼音…"
              autocomplete="off"
              spellcheck="false"
              phx-mounted={JS.focus()}
              class="w-full min-w-0 bg-transparent text-lg outline-none placeholder:text-base-content/40"
              id="dict-search-input"
            />
            <.button
              type="submit"
              variant="primary"
              size="md"
              class="shrink-0 rounded-full whitespace-nowrap"
              phx-disable-with="查询中…"
            >
              查词
            </.button>
          </div>
        </.form>

        <%= cond do %>
          <% @query == "" and @results.characters == [] and @results.words == [] -> %>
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
                    patch={~p"/dictionary/cn?#{%{q: word}}"}
                    class="rounded-full bg-base-200 px-4 py-1.5 text-sm hover:bg-base-300 transition-colors"
                  >
                    {word}
                  </.link>
                </div>
              </div>
            </div>
          <% true -> %>
            <% char_entry? = match?({:character, _}, @entry) %>
            <div class={[
              "mt-8 grid grid-cols-[minmax(0,1fr)] items-start gap-5",
              @entry && "lg:grid-cols-[minmax(0,1fr)_minmax(0,1fr)]"
            ]}>
              <div
                :if={@results.characters != []}
                id="char-results"
                class="lg:col-start-1 lg:row-start-1"
              >
                <h2 class="text-sm font-semibold text-base-content/50 uppercase tracking-wide">
                  汉字
                </h2>
                <div class="mt-3 flex flex-wrap gap-3">
                  <button
                    :for={char <- @results.characters}
                    type="button"
                    phx-click="show_entry"
                    phx-value-query={char.char}
                    class={[
                      "w-[5.5rem] cursor-pointer rounded-xl border border-base-300 bg-base-100 p-4 text-center hover:border-primary hover:shadow-sm transition-all",
                      @selected_query == char.char && "border-primary shadow-sm"
                    ]}
                  >
                    <div class="flex h-12 items-center justify-center text-3xl font-serif">
                      {char.char}
                    </div>
                    <div class="mt-1 text-sm text-base-content/60">{char.pinyin}</div>
                  </button>
                </div>
              </div>

              <.entry_detail_panel
                :if={char_entry? and @results.characters != []}
                entry={@entry}
                selected_query={@selected_query}
                entry_characters={@entry_characters}
                learned={@entry_learned}
              />

              <div :if={@results.words != []} id="word-results" class="lg:col-start-1">
                <h2 class="text-sm font-semibold text-base-content/50 uppercase tracking-wide">
                  词语 · 成语
                </h2>
                <ul class="mt-3 divide-y divide-base-300 rounded-xl border border-base-300 bg-base-100">
                  <li :for={word <- @results.words} class="flex items-center">
                    <button
                      type="button"
                      phx-click="show_entry"
                      phx-value-query={word.word}
                      class={[
                        "flex min-w-0 flex-1 cursor-pointer items-baseline gap-3 px-4 py-3 text-left hover:bg-base-200/50 transition-colors",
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
                    <.button
                      type="button"
                      id={"speak-zh-#{word.id}"}
                      phx-hook="Speak"
                      data-text={word.word}
                      data-lang="zh-CN"
                      aria-label={"朗读「#{word.word}」"}
                      variant="text"
                      size="sm"
                      circle
                      class="mx-2 shrink-0 text-base-content/40 hover:text-primary"
                    >
                      <.icon name="hero-speaker-wave" class="size-4" />
                    </.button>
                  </li>
                </ul>
              </div>

              <.entry_detail_panel
                :if={@entry && not (char_entry? and @results.characters != [])}
                entry={@entry}
                selected_query={@selected_query}
                entry_characters={@entry_characters}
                learned={@entry_learned}
              />
            </div>
        <% end %>
      </div>
    </Layouts.app>
    """
  end

  attr :entry, :any, required: true
  attr :selected_query, :string, required: true
  attr :entry_characters, :list, default: []
  attr :learned, :any, default: nil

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
          <.character_detail char={char} learned={@learned} />
        <% {:word, word} -> %>
          <.word_detail word={word} characters={@entry_characters} learned={@learned} />
      <% end %>
    </div>
    """
  end
end
