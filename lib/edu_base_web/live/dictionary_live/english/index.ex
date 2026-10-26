defmodule EduBaseWeb.DictionaryLive.English.Index do
  use EduBaseWeb, :live_view

  import EduBaseWeb.DictionaryLive.English.EntryComponents

  alias EduBase.Cognitive
  alias EduBase.Dictionary.English

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    query = params |> Map.get("q", "") |> String.trim()

    results = if query == "", do: English.random_page(), else: English.search(query)

    {:noreply,
     socket
     |> assign(:page_title, "英文词典")
     |> assign(:query, query)
     |> assign(:search_form, to_form(%{"q" => query}))
     |> assign(:results, results)
     |> assign(:entry, nil)
     |> assign(:entry_learned, nil)}
  end

  @impl true
  def handle_event("search", %{"q" => query}, socket) do
    {:noreply, push_patch(socket, to: ~p"/dictionary/en?#{%{q: query}}")}
  end

  def handle_event("show_entry", %{"word" => word}, socket) do
    entry = English.lookup_word(word)

    {:noreply,
     socket
     |> assign(:entry, entry)
     |> assign(:entry_learned, learned?(socket, "english_word", word))}
  end

  def handle_event("close_entry", _params, socket) do
    {:noreply, assign(socket, :entry, nil)}
  end

  def handle_event("toggle_learn", %{"type" => type, "ref_key" => ref_key}, socket) do
    with %EduBase.Accounts.User{} = user <- current_user(socket),
         entry when not is_nil(entry) <- socket.assigns.entry do
      payload = %{
        "word" => entry.word,
        "phonetic" => entry.phonetic,
        "translation" => entry.translation
      }

      {:ok, action} = Cognitive.toggle_item(user, type, ref_key, payload)

      {:noreply,
       socket
       |> assign(:entry_learned, action == :added)
       |> put_flash(:info, if(action == :added, do: "已加入学习", else: "已移出学习"))}
    else
      _ -> {:noreply, socket}
    end
  end

  defp learned?(socket, type, ref_key) do
    case current_user(socket) do
      nil -> nil
      user -> Cognitive.learning?(user, type, ref_key)
    end
  end

  defp current_user(socket), do: socket.assigns.current_scope && socket.assigns.current_scope.user

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full">
        <.header>
          英文词典
          <:subtitle>查英文单词（大小写不敏感），也支持中文释义搜索</:subtitle>
        </.header>

        <.form for={@search_form} id="en-search-form" phx-submit="search" class="mt-6">
          <div class="group flex items-center gap-3 rounded-full border border-base-300 bg-base-100 py-2 pl-5 pr-2 shadow-sm transition-all duration-200 hover:border-base-content/25 hover:shadow-md focus-within:border-primary/60 focus-within:shadow-lg focus-within:shadow-primary/10 focus-within:ring-4 focus-within:ring-primary/10">
            <.icon
              name="hero-magnifying-glass"
              class="size-5 shrink-0 text-base-content/40 transition-colors duration-200 group-focus-within:text-primary"
            />
            <input
              type="search"
              name="q"
              value={@query}
              placeholder="输入英文单词或中文释义，如 apple、苹果…"
              autocomplete="off"
              spellcheck="false"
              autocapitalize="off"
              phx-mounted={JS.focus()}
              class="w-full min-w-0 bg-transparent text-lg outline-none placeholder:text-base-content/40"
              id="en-search-input"
            />
            <button
              class="inline-flex h-10 cursor-pointer items-center justify-center rounded-full bg-sky-600 px-6 text-sm text-white shadow-sm shadow-sky-600/25 transition-colors duration-200 hover:bg-sky-500 active:bg-sky-700"
              phx-disable-with="查询中…"
            >
              查词
            </button>
          </div>
        </.form>

        <%= cond do %>
          <% @query == "" and @results == [] -> %>
            <p class="mt-12 text-center text-base-content/50">
              例如：试试搜索「apple」、「perceive」，或中文「苹果」
            </p>
          <% @results == [] -> %>
            <p class="mt-12 text-center text-base-content/60" id="en-no-results">
              没有找到「{@query}」相关的单词
            </p>
          <% true -> %>
            <div class={["mt-8 grid items-start gap-5", @entry && "lg:grid-cols-2"]}>
              <ul id="en-results" class="space-y-3 lg:col-start-1 lg:row-start-1">
                <li
                  :for={word <- @results}
                  class={[
                    "flex items-stretch rounded-xl border border-base-300 bg-base-100 hover:border-primary/50 hover:shadow-sm transition-all",
                    @entry && @entry.id == word.id && "border-primary shadow-sm"
                  ]}
                >
                  <button
                    type="button"
                    phx-click="show_entry"
                    phx-value-word={word.word}
                    class="min-w-0 flex-1 cursor-pointer px-5 py-4 text-left"
                  >
                    <div class="flex items-baseline gap-2 flex-wrap">
                      <span class="text-lg font-semibold">{word.word}</span>
                      <span :if={word.phonetic} class="text-sm text-base-content/50">
                        /{word.phonetic}/
                      </span>
                    </div>
                    <p :if={word.translation} class="mt-1 text-sm text-base-content/70 line-clamp-1">
                      {word.translation |> String.split("\n") |> hd()}
                    </p>
                  </button>
                  <.button
                    type="button"
                    id={"speak-en-list-#{word.id}"}
                    phx-hook="Speak"
                    data-text={word.word}
                    data-lang="en-US"
                    data-voice="youdao"
                    aria-label={"朗读 #{word.word}"}
                    variant="text"
                    circle
                    class="shrink-0 self-center mr-2 text-base-content/40 hover:text-primary"
                  >
                    <.icon name="hero-speaker-wave" class="size-5" />
                  </.button>
                </li>
              </ul>

              <.english_detail :if={@entry} word={@entry} learned={@entry_learned} />
            </div>
        <% end %>
      </div>
    </Layouts.app>
    """
  end
end
