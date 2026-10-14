defmodule EduBaseWeb.DictionaryLive.Chinese.Show do
  use EduBaseWeb, :live_view

  import EduBaseWeb.DictionaryLive.Chinese.EntryComponents

  alias EduBase.Dictionary.Chinese

  @impl true
  def handle_params(%{"query" => query}, _uri, socket) do
    socket = assign(socket, :query, query)

    {:noreply,
     if String.length(query) == 1 do
       assign_character(socket, query)
     else
       assign_word(socket, query)
     end}
  end

  @impl true
  def handle_event("show_entry", %{"query" => query}, socket) do
    {:noreply, push_navigate(socket, to: ~p"/dictionary/zh/#{query}")}
  end

  defp assign_character(socket, query) do
    case Chinese.lookup_character(query) do
      nil ->
        socket
        |> assign(:page_title, "#{query} - 未找到")
        |> assign(:entry, nil)
        |> assign(:suggestions, Chinese.suggest(query))

      char ->
        socket
        |> assign(:page_title, char.char)
        |> assign(:entry, {:character, char})
        |> assign(:suggestions, [])
    end
  end

  defp assign_word(socket, query) do
    case Chinese.lookup_word(query) do
      nil ->
        socket
        |> assign(:page_title, "#{query} - 未找到")
        |> assign(:entry, nil)
        |> assign(:suggestions, Chinese.suggest(query))

      word ->
        socket
        |> assign(:page_title, word.word)
        |> assign(:entry, {:word, word})
        |> assign(:characters, Chinese.word_characters(word))
        |> assign(:suggestions, [])
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto max-w-2xl">
        <div class="mb-6">
          <.link navigate={~p"/dictionary/cn"} class="text-sm text-base-content/60 hover:text-primary">
            ← 返回搜索
          </.link>
        </div>

        <%= case @entry do %>
          <% {:character, char} -> %>
            <.character_detail char={char} />
          <% {:word, word} -> %>
            <.word_detail word={word} characters={@characters} />
          <% nil -> %>
            <div class="mt-12 text-center" id="entry-not-found">
              <p class="text-base-content/60">没有找到「{@query}」的词条</p>
              <div :if={@suggestions != []} class="mt-4">
                <p class="text-sm text-base-content/50">你是不是想查：</p>
                <div class="mt-2 flex flex-wrap justify-center gap-2">
                  <.link
                    :for={word <- @suggestions}
                    navigate={~p"/dictionary/zh/#{word}"}
                    class="rounded-full bg-base-200 px-4 py-1.5 text-sm hover:bg-base-300 transition-colors"
                  >
                    {word}
                  </.link>
                </div>
              </div>
            </div>
        <% end %>
      </div>
    </Layouts.app>
    """
  end
end
