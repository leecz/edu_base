defmodule EduBaseWeb.DictionaryLive.Chinese.Show do
  use EduBaseWeb, :live_view

  import EduBaseWeb.DictionaryLive.Chinese.EntryComponents

  alias EduBase.Cognitive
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

  defp assign_character(socket, query) do
    case Chinese.lookup_character(query) do
      nil ->
        socket
        |> assign(:page_title, "#{query} - 未找到")
        |> assign(:entry, nil)
        |> assign(:entry_learned, nil)
        |> assign(:suggestions, Chinese.suggest(query))

      char ->
        socket
        |> assign(:page_title, char.char)
        |> assign(:entry, {:character, char})
        |> assign(:entry_learned, learned?(socket, "chinese_char", char.char))
        |> assign(:suggestions, [])
    end
  end

  defp assign_word(socket, query) do
    case Chinese.lookup_word(query) do
      nil ->
        socket
        |> assign(:page_title, "#{query} - 未找到")
        |> assign(:entry, nil)
        |> assign(:entry_learned, nil)
        |> assign(:suggestions, Chinese.suggest(query))

      word ->
        socket
        |> assign(:page_title, word.word)
        |> assign(:entry, {:word, word})
        |> assign(:entry_learned, learned?(socket, "chinese_word", word.word))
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
            <.character_detail char={char} learned={@entry_learned} />
          <% {:word, word} -> %>
            <.word_detail word={word} characters={@characters} learned={@entry_learned} />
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
