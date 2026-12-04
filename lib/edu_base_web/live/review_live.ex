defmodule EduBaseWeb.ReviewLive do
  @moduledoc """
  今日复习页：展示到期的学习项，翻面自评（遗忘/困难/良好/轻松），
  按 SM-2 调度推进下次复习时间。课文项不打分，跳转默写练习。
  """
  use EduBaseWeb, :live_view

  import EduBaseWeb.LearningItems

  alias EduBase.Cognitive

  @ratings [
    {1, "遗忘", "danger"},
    {2, "困难", "warning"},
    {3, "良好", "primary"},
    {4, "轻松", "success"}
  ]

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user
    queue = Cognitive.due_items(user)

    {:ok,
     socket
     |> assign(:page_title, "今日复习")
     |> assign(:queue, queue)
     |> assign(:total, length(queue))
     |> assign(:reviewed, 0)
     |> assign(:flipped, false)}
  end

  @impl true
  def handle_event("flip", _params, socket) do
    {:noreply, assign(socket, :flipped, true)}
  end

  def handle_event("rate", %{"rating" => rating}, socket) do
    [%{memory: memory} | rest] = socket.assigns.queue
    {:ok, _memory, gaps} = Cognitive.record_review(memory, String.to_integer(rating))

    socket =
      socket
      |> assign(:queue, rest)
      |> assign(:reviewed, socket.assigns.reviewed + 1)
      |> assign(:flipped, false)

    # 断层救砖：先修卡片插入队列最前，并提示原因
    case gaps do
      [] ->
        {:noreply, socket}

      gaps ->
        existing_ids = MapSet.new(Enum.map(rest, & &1.item.id))

        new_cards =
          gaps
          |> Enum.flat_map(& &1.cards)
          |> Enum.reject(&MapSet.member?(existing_ids, &1.item.id))

        names = Enum.map_join(gaps, "、", & &1.node.name)

        {:noreply,
         socket
         |> assign(:queue, new_cards ++ rest)
         |> put_flash(:info, "检测到先修知识薄弱：#{names}，已插入巩固卡片")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full max-w-2xl">
        <.header>
          今日复习
          <:subtitle>
            共 {@total} 项到期 <span :if={@reviewed > 0}> · 已复习 {@reviewed} 项</span>
          </:subtitle>
          <:actions>
            <.button navigate={~p"/learning"} id="all-items-link" variant="outline" size="sm">
              <.icon name="hero-bookmark" class="size-4" /> 全部学习项
            </.button>
          </:actions>
        </.header>

        <%= case @queue do %>
          <% [] -> %>
            <div class="mt-16 text-center" id="review-empty">
              <.icon name="hero-check-circle" class="mx-auto size-14 text-success" />
              <p class="mt-4 text-lg font-medium">
                {if(@total > 0, do: "今天的复习全部完成！", else: "暂无到期的复习项")}
              </p>
              <p class="mt-2 text-sm text-base-content/60">
                在词典、诗词或课文页点击「加入学习」，内容会进入复习队列
              </p>
            </div>
          <% [%{item: item, memory: memory} = current | _] -> %>
            <div
              id={"review-card-#{item.id}"}
              class="mt-8 rounded-2xl border border-base-300 bg-base-100 p-8 shadow-sm"
            >
              <div class="flex items-center gap-2">
                <span class={["badge badge-sm", type_badge_class(item.type)]}>
                  {type_label(item.type)}
                </span>
                <span :if={Map.get(current, :gap)} class="badge badge-sm badge-warning">
                  先修巩固
                </span>
                <span class="ml-auto text-xs text-base-content/50">
                  {due_label(memory.next_review_at)}
                </span>
              </div>

              <div class="mt-8 min-h-32 text-center">
                <.card_front :if={not @flipped} item={item} />
                <.card_back :if={@flipped} item={item} />
              </div>

              <%= if item.type == "nce_lesson" do %>
                <div class="mt-8 text-center">
                  <.button
                    :if={item.content_payload["book_id"]}
                    navigate={
                      ~p"/courses/#{item.content_payload["book_id"]}/lessons/#{item.ref_key}/dictation"
                    }
                    id="go-dictation"
                    variant="primary"
                  >
                    <.icon name="hero-pencil-square" class="size-4" /> 去默写
                  </.button>
                  <p class="mt-3 text-xs text-base-content/50">
                    完成默写后会自动按成绩更新复习计划
                  </p>
                </div>
              <% else %>
                <div :if={not @flipped} class="mt-8 text-center">
                  <.button type="button" id="flip-card" phx-click="flip" variant="primary">
                    显示答案
                  </.button>
                </div>
                <div :if={@flipped} class="mt-8">
                  <p class="text-center text-xs text-base-content/50">这次回想得怎么样？</p>
                  <div class="mt-3 grid grid-cols-4 gap-2">
                    <.button
                      :for={{rating, label, status} <- ratings()}
                      type="button"
                      id={"rate-#{rating}"}
                      phx-click="rate"
                      phx-value-rating={rating}
                      size="sm"
                      variant="primary"
                      status={status}
                    >
                      {label}
                    </.button>
                  </div>
                </div>
              <% end %>
            </div>

            <p class="mt-4 text-center text-sm text-base-content/50">
              队列还剩 {length(@queue)} 项
            </p>
        <% end %>
      </div>
    </Layouts.app>
    """
  end

  defp ratings, do: @ratings

  ## 卡片正面（问题）

  attr :item, :any, required: true

  defp card_front(%{item: %{type: "english_word", content_payload: p}} = assigns) do
    assigns = assign(assigns, :p, p)

    ~H"""
    <p class="text-4xl font-semibold">{@p["word"]}</p>
    <p :if={@p["phonetic"]} class="mt-2 text-base-content/60">/{@p["phonetic"]}/</p>
    <p class="mt-6 text-sm text-base-content/45">回想这个单词的中文释义</p>
    """
  end

  defp card_front(%{item: %{type: "ielts_word", content_payload: p}} = assigns) do
    assigns = assign(assigns, :p, p)

    ~H"""
    <p class="text-4xl font-semibold">{@p["word"]}</p>
    <p :if={@p["uk"]} class="mt-2 text-base-content/60">{@p["uk"]}</p>
    <p :if={@p["cefr"]} class="mt-2 text-xs text-base-content/45">
      {@p["cefr"]} · {EduBase.Ielts.topic_label(@p["topic"])}
    </p>
    <p class="mt-6 text-sm text-base-content/45">回想这个雅思词的中文释义</p>
    """
  end

  defp card_front(%{item: %{type: "custom_card", content_payload: p}} = assigns) do
    assigns = assign(assigns, :p, p)

    ~H"""
    <p :if={@p["deck"]} class="mb-4 text-xs text-base-content/45">{@p["deck"]}</p>
    <p class="text-2xl font-semibold leading-relaxed whitespace-pre-line">{@p["front"]}</p>
    <p class="mt-6 text-sm text-base-content/45">回想答案，然后显示答案自评</p>
    """
  end

  defp card_front(%{item: %{type: "chinese_char", content_payload: p}} = assigns) do
    assigns = assign(assigns, :p, p)

    ~H"""
    <p class="font-serif text-7xl leading-none">{@p["char"]}</p>
    <p class="mt-6 text-sm text-base-content/45">回想这个字的读音与释义</p>
    """
  end

  defp card_front(%{item: %{type: "chinese_word", content_payload: p}} = assigns) do
    assigns = assign(assigns, :p, p)

    ~H"""
    <p class="font-serif text-5xl">{@p["word"]}</p>
    <p class="mt-6 text-sm text-base-content/45">回想这个词的读音与释义</p>
    """
  end

  defp card_front(%{item: %{type: "poem", content_payload: p}} = assigns) do
    assigns = assign(assigns, :p, p)

    ~H"""
    <p class="font-serif text-3xl">{@p["title"]}</p>
    <p class="mt-2 text-sm text-base-content/60">
      <span :if={@p["author"]}>{@p["author"]} · </span>{@p["collection"]}
    </p>
    <p class="mt-6 text-sm text-base-content/45">回想这首诗的内容</p>
    """
  end

  defp card_front(%{item: %{type: "nce_lesson", content_payload: p}} = assigns) do
    assigns = assign(assigns, :p, p)

    ~H"""
    <p class="text-2xl font-semibold">{@p["title"]}</p>
    <p class="mt-2 text-sm text-base-content/60">{@p["book"]}</p>
    <p class="mt-6 text-sm text-base-content/45">该做一次默写练习了</p>
    """
  end

  defp card_front(%{item: %{type: "englishpod_episode", content_payload: p}} = assigns) do
    assigns = assign(assigns, :p, p)

    ~H"""
    <p class="text-2xl font-semibold">{@p["title"]}</p>
    <p class="mt-2 text-sm text-base-content/60">{@p["book"]}</p>
    <p class="mt-6 text-sm text-base-content/45">回想这一期的核心表达与词汇</p>
    """
  end

  defp card_front(%{item: %{type: "article", content_payload: p}} = assigns) do
    assigns = assign(assigns, :p, p)

    ~H"""
    <p class="text-2xl font-semibold">{@p["title"]}</p>
    <p class="mt-2 text-sm text-base-content/60">{article_subject_label(@p["subject"])}</p>
    <p class="mt-6 text-sm text-base-content/45">回想这篇文章的内容要点</p>
    """
  end

  defp card_front(assigns) do
    ~H"""
    <p class="text-2xl">{@item.ref_key}</p>
    """
  end

  ## 卡片背面（答案）

  attr :item, :any, required: true

  defp card_back(%{item: %{type: "english_word", content_payload: p}} = assigns) do
    assigns = assign(assigns, :p, p)

    ~H"""
    <p class="text-2xl font-semibold">{@p["word"]}</p>
    <p
      :if={@p["translation"]}
      class="mx-auto mt-4 max-h-64 max-w-md overflow-y-auto text-left text-sm leading-relaxed whitespace-pre-line text-base-content/80"
    >
      {@p["translation"]}
    </p>
    """
  end

  defp card_back(%{item: %{type: "ielts_word", content_payload: p} = item} = assigns) do
    assigns = assigns |> assign(:p, p) |> assign(:item, item)

    ~H"""
    <p class="text-2xl font-semibold">
      {@p["word"]} <span :if={@p["uk"]} class="text-base text-base-content/60">{@p["uk"]}</span>
    </p>
    <p :if={@p["pos"] || @p["zh"]} class="mt-4 text-base text-base-content/85">
      <span :if={@p["pos"]} class="text-base-content/60">{@p["pos"]} </span>{@p["zh"]}
    </p>
    <.link
      navigate={~p"/ielts/word/#{@item.ref_key}"}
      class="link link-primary mt-4 inline-block text-sm"
    >
      打开词卡复习 →
    </.link>
    """
  end

  defp card_back(%{item: %{type: "custom_card", content_payload: p} = item} = assigns) do
    assigns = assigns |> assign(:p, p) |> assign(:item, item)

    ~H"""
    <p class="text-xl font-semibold leading-relaxed whitespace-pre-line">{@p["back"]}</p>
    <p
      :if={@p["note"] && @p["note"] != ""}
      class="mx-auto mt-4 max-h-64 max-w-md overflow-y-auto text-left text-sm leading-relaxed whitespace-pre-line text-base-content/70"
    >
      {@p["note"]}
    </p>
    <.link
      :if={@p["deck_id"]}
      navigate={~p"/decks/#{@p["deck_id"]}"}
      class="link link-primary mt-4 inline-block text-sm"
    >
      打开学习集「{@p["deck"]}」 →
    </.link>
    """
  end

  defp card_back(%{item: %{type: "chinese_char", content_payload: p}} = assigns) do
    assigns = assign(assigns, :p, p)

    ~H"""
    <p class="font-serif text-5xl">
      {@p["char"]} <span class="text-xl text-base-content/60">{@p["pinyin"]}</span>
    </p>
    <p
      :if={@p["definition"]}
      class="mx-auto mt-4 max-h-64 max-w-md overflow-y-auto text-left text-sm leading-relaxed whitespace-pre-line text-base-content/80"
    >
      {@p["definition"]}
    </p>
    """
  end

  defp card_back(%{item: %{type: "chinese_word", content_payload: p}} = assigns) do
    assigns = assign(assigns, :p, p)

    ~H"""
    <p class="font-serif text-4xl">
      {@p["word"]} <span class="text-lg text-base-content/60">{@p["pinyin"]}</span>
    </p>
    <p
      :if={@p["definition"]}
      class="mx-auto mt-4 max-h-64 max-w-md overflow-y-auto text-left text-sm leading-relaxed whitespace-pre-line text-base-content/80"
    >
      {@p["definition"]}
    </p>
    """
  end

  defp card_back(%{item: %{type: "poem", content_payload: p}} = assigns) do
    assigns = assign(assigns, :p, p)

    ~H"""
    <p class="font-serif text-2xl">{@p["title"]}</p>
    <p
      :if={@p["content"]}
      class="mx-auto mt-4 max-h-72 overflow-y-auto font-serif text-lg leading-loose whitespace-pre-line text-base-content/85"
    >
      {@p["content"]}
    </p>
    """
  end

  defp card_back(%{item: %{type: "englishpod_episode", content_payload: p} = item} = assigns) do
    assigns = assigns |> assign(:p, p) |> assign(:item, item)

    ~H"""
    <p class="text-2xl font-semibold">{@p["title"]}</p>
    <p class="mt-2 text-sm text-base-content/60">{@p["book"]}</p>
    <.link
      navigate={~p"/englishpod/episodes/#{@item.ref_key}"}
      class="link link-primary mt-4 inline-block text-sm"
    >
      打开这一期复习 →
    </.link>
    """
  end

  defp card_back(%{item: %{type: "article", content_payload: p} = item} = assigns) do
    assigns = assigns |> assign(:p, p) |> assign(:item, item)

    ~H"""
    <p class="text-2xl font-semibold">{@p["title"]}</p>
    <p
      :if={@p["summary"]}
      class="mx-auto mt-4 max-h-64 max-w-md overflow-y-auto text-left text-sm leading-relaxed whitespace-pre-line text-base-content/80"
    >
      {@p["summary"]}
    </p>
    <.link
      navigate={~p"/articles/#{@item.ref_key}"}
      class="link link-primary mt-4 inline-block text-sm"
    >
      打开这篇文章复习 →
    </.link>
    """
  end

  defp card_back(assigns) do
    ~H"""
    <p class="text-base-content/60">{@item.ref_key}</p>
    """
  end

  defp article_subject_label("english"), do: "英语"
  defp article_subject_label("chinese"), do: "语文"
  defp article_subject_label("math"), do: "数学"
  defp article_subject_label(_), do: nil
end
