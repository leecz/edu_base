defmodule EduBaseWeb.EnglishpodLive.Show do
  @moduledoc """
  EnglishPod 365：左侧节目列表（默认按顺序平铺，可手动切换为按分类分组，支持搜索），
  右侧当前节目。播放器复用 `sentence_player` 组件：有音频走时间轴同步高亮，
  无音频回退浏览器语音合成。
  """
  use EduBaseWeb, :live_view

  import EduBaseWeb.CoursesLive.Components

  alias EduBase.Cognitive
  alias EduBase.Courses

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:sidebar_open, true)
     |> assign(:filter, "")
     |> assign(:group_mode, "order")}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    case Courses.get_book_by_key(Courses.englishpod_key()) do
      nil ->
        {:noreply,
         socket
         |> assign(:page_title, "EnglishPod 365")
         |> assign(:book, nil)
         |> assign_episodes([])
         |> assign(:episode, nil)}

      book ->
        episodes = Courses.list_lessons(book.id)
        episode = current_episode(params["id"], episodes)

        {:noreply,
         socket
         |> assign(:book, book)
         |> assign_episodes(episodes)
         |> assign_episode(episode)}
    end
  end

  # 不带 id 进入时直接打开第一期（不改 URL，与新概念一致）
  defp current_episode(nil, [first | _]), do: Courses.get_lesson!(first.id)
  defp current_episode(nil, []), do: nil
  defp current_episode(id, _episodes), do: Courses.get_lesson!(id)

  # 按当前搜索词过滤，并同时算出分类分组（保持分类出场顺序）
  defp assign_episodes(socket, episodes) do
    filtered = filter_episodes(episodes, socket.assigns.filter)

    socket
    |> assign(:episodes, filtered)
    |> assign(:groups, group_episodes(filtered))
  end

  defp assign_episode(socket, nil) do
    socket
    |> assign(:episode, nil)
    |> assign(:episode_learned, nil)
  end

  defp assign_episode(socket, episode) do
    socket
    |> assign(:page_title, "#{episode.title} · EnglishPod 365")
    |> assign(:episode, episode)
    |> assign(:episode_learned, episode_learned?(socket, episode))
  end

  defp episode_learned?(socket, episode) do
    case socket.assigns.current_scope && socket.assigns.current_scope.user do
      nil -> nil
      user -> Cognitive.learning?(user, "englishpod_episode", to_string(episode.id))
    end
  end

  defp group_episodes(episodes) do
    episodes
    |> Enum.map(&category_of/1)
    |> Enum.uniq()
    |> Enum.map(fn category ->
      {category, Enum.filter(episodes, &(category_of(&1) == category))}
    end)
  end

  defp category_of(episode), do: episode.category || "其他"

  defp filter_episodes(episodes, filter) do
    case String.trim(filter) |> String.downcase() do
      "" ->
        episodes

      term ->
        Enum.filter(episodes, fn episode ->
          String.contains?(String.downcase(episode.title || ""), term) or
            String.contains?(String.downcase(category_of(episode)), term) or
            String.contains?(to_string(episode.position), term)
        end)
    end
  end

  @impl true
  def handle_event("toggle_sidebar", _params, socket) do
    {:noreply, assign(socket, :sidebar_open, not socket.assigns.sidebar_open)}
  end

  def handle_event("filter", %{"filter" => %{"query" => query}}, socket) do
    episodes =
      case socket.assigns.book do
        nil -> []
        book -> Courses.list_lessons(book.id)
      end

    {:noreply,
     socket
     |> assign(:filter, query)
     |> assign_episodes(episodes)}
  end

  def handle_event("set_group_mode", %{"mode" => mode}, socket)
      when mode in ["order", "category"] do
    {:noreply, assign(socket, :group_mode, mode)}
  end

  def handle_event("toggle_learn", _params, socket) do
    with %EduBase.Accounts.User{} = user <-
           socket.assigns.current_scope && socket.assigns.current_scope.user,
         %EduBase.Courses.Lesson{} = episode <- socket.assigns.episode do
      payload = %{"title" => episode.title, "book" => socket.assigns.book.title}

      {:ok, action} =
        Cognitive.toggle_item(user, "englishpod_episode", to_string(episode.id), payload)

      {:noreply,
       socket
       |> assign(:episode_learned, action == :added)
       |> put_flash(:info, if(action == :added, do: "已加入学习", else: "已移出学习"))}
    else
      _ -> {:noreply, socket}
    end
  end

  attr :episode, :map, required: true
  attr :current, :any, required: true
  attr :accent, :map, required: true

  defp episode_item(assigns) do
    ~H"""
    <.link
      patch={~p"/englishpod/episodes/#{@episode.id}"}
      id={"episode-#{@episode.id}"}
      class={[
        "flex items-center gap-2.5 rounded-xl px-3 py-2 text-sm transition-colors",
        if(@current && @current.id == @episode.id,
          do: "#{@accent.soft} font-semibold",
          else: "hover:bg-base-200/60"
        )
      ]}
    >
      <span class={[
        "w-8 shrink-0 text-center font-mono text-xs font-bold tabular-nums",
        @accent.text
      ]}>
        {@episode.position}
      </span>
      <span class="min-w-0 flex-1 truncate font-medium">{@episode.title}</span>
      <span :if={@episode.category} class="shrink-0 text-xs text-base-content/40">
        {@episode.category}
      </span>
    </.link>
    """
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div :if={@book == nil} class="mt-16 text-center text-base-content/50">
        节目数据尚未导入，请先运行 <code class="font-mono">mix edu_base.import englishpod</code>
      </div>

      <div :if={@book} class="mx-auto w-full">
        <div class="flex flex-wrap items-center gap-3">
          <.button
            type="button"
            id="sidebar-toggle"
            phx-click="toggle_sidebar"
            variant="outline"
            size="sm"
          >
            <.icon name="hero-bars-3" class="size-4" /> 节目列表
          </.button>
          <span class={["text-sm font-semibold", accent(@book.key).text]}>
            <.icon name="hero-microphone" class="size-4 align-[-2px]" /> EnglishPod 365
          </span>
        </div>

        <div class={[
          "mt-5 grid items-start gap-6",
          @sidebar_open && "lg:grid-cols-[17rem_minmax(0,1fr)]"
        ]}>
          <aside
            :if={@sidebar_open}
            id="episode-sidebar"
            class={[
              "max-lg:fixed max-lg:inset-0 max-lg:z-50 max-lg:overflow-y-auto max-lg:bg-base-100/95 max-lg:p-4 max-lg:backdrop-blur",
              "lg:sticky lg:top-20 lg:max-h-[calc(100vh-6rem)] lg:overflow-y-auto lg:rounded-2xl lg:border lg:border-base-300 lg:bg-base-100 lg:p-2.5"
            ]}
          >
            <div class="mb-3 flex items-center justify-between lg:hidden">
              <span class="font-semibold">EnglishPod 365</span>
              <.button
                type="button"
                id="sidebar-close"
                phx-click="toggle_sidebar"
                aria-label="收起节目列表"
                variant="text"
                size="sm"
                circle
              >
                <.icon name="hero-x-mark" class="size-5" />
              </.button>
            </div>

            <div class="mb-2 flex gap-1 px-1" id="group-mode-switch">
              <.button
                type="button"
                phx-click="set_group_mode"
                phx-value-mode="order"
                size="xs"
                class="flex-1"
                variant={if(@group_mode == "order", do: "primary", else: "text")}
              >
                按顺序
              </.button>
              <.button
                type="button"
                phx-click="set_group_mode"
                phx-value-mode="category"
                size="xs"
                class="flex-1"
                variant={if(@group_mode == "category", do: "primary", else: "text")}
              >
                按分类
              </.button>
            </div>

            <.form
              for={to_form(%{"query" => @filter}, as: :filter)}
              id="episode-filter"
              phx-change="filter"
              class="mb-2 px-1"
            >
              <input
                type="search"
                name="filter[query]"
                value={@filter}
                placeholder="搜索编号 / 标题 / 分类…"
                phx-debounce="200"
                class="input input-sm w-full"
              />
            </.form>

            <%!-- 搜索中或「按顺序」模式：平铺列表；「按分类」模式：分组折叠 --%>
            <ol :if={@group_mode == "order" or @filter != ""} id="episode-list" class="space-y-0.5">
              <li :for={episode <- @episodes}>
                <.episode_item episode={episode} current={@episode} accent={accent(@book.key)} />
              </li>
            </ol>

            <div :if={@group_mode == "category" and @filter == ""}>
              <div :for={{category, episodes} <- @groups} class="mb-1">
                <details open={@episode != nil and Enum.any?(episodes, &(&1.id == @episode.id))}>
                  <summary class="cursor-pointer rounded-lg px-3 py-1.5 text-xs font-semibold text-base-content/55 transition-colors hover:bg-base-200/60">
                    {category}
                    <span class="ml-1 font-normal text-base-content/40">{length(episodes)}</span>
                  </summary>
                  <ol id={"episode-group-#{category}"} class="mt-0.5 space-y-0.5">
                    <li :for={episode <- episodes}>
                      <.episode_item episode={episode} current={@episode} accent={accent(@book.key)} />
                    </li>
                  </ol>
                </details>
              </div>
            </div>

            <p :if={@episodes == []} class="px-3 py-6 text-center text-sm text-base-content/45">
              没有匹配的节目
            </p>
          </aside>

          <section :if={@episode} class="min-w-0">
            <div class="flex flex-wrap items-center gap-4">
              <span class={[
                "flex h-12 shrink-0 items-center justify-center rounded-2xl px-3 font-mono text-lg font-bold text-white shadow-md",
                accent(@book.key).badge
              ]}>
                {String.pad_leading(to_string(@episode.position), 4, "0")}
              </span>
              <div class="min-w-0">
                <h1 class="truncate text-2xl font-bold">{@episode.title}</h1>
                <p class="mt-0.5 flex items-center gap-2 text-sm text-base-content/55">
                  <span :if={@episode.category} class={["font-medium", accent(@book.key).text]}>
                    {@episode.category}
                  </span>
                  <span>{length(@episode.sentences)} 句</span>
                  <span :if={@episode.vocab != []}>· {length(@episode.vocab)} 个词汇</span>
                </p>
              </div>
              <div class="ml-auto flex shrink-0 items-center gap-2">
                <.learn_button
                  type="englishpod_episode"
                  ref_key={to_string(@episode.id)}
                  learned={@episode_learned}
                />
              </div>
            </div>

            <.sentence_player
              id={@episode.id}
              sentences={@episode.sentences}
              audio_url={@episode.audio_url}
            >
              <:controls>
                <div class="ml-auto flex items-center gap-1" role="tablist">
                  <.button type="button" data-tab="transcript" variant="primary" size="xs">全文</.button>
                  <.button
                    :if={@episode.dialogue != []}
                    type="button"
                    data-tab="dialogue"
                    variant="text"
                    size="xs"
                  >对话</.button>
                  <.button
                    :if={@episode.vocab != []}
                    type="button"
                    data-tab="vocab"
                    variant="text"
                    size="xs"
                  >词汇</.button>
                </div>
              </:controls>

              <ol data-panel="transcript" id="sentence-list" class="mt-5 space-y-1.5">
                <li
                  :for={{sentence, index} <- Enum.with_index(@episode.sentences)}
                  data-idx={index}
                  class="flex cursor-pointer items-start gap-3.5 rounded-2xl px-4 py-3 transition-colors duration-200 hover:bg-base-200/60"
                >
                  <span class="sentence-no mt-1 flex size-7 shrink-0 items-center justify-center rounded-full bg-base-200 text-xs font-semibold tabular-nums text-base-content/50 transition-colors duration-200">
                    {index + 1}
                  </span>
                  <p class="min-w-0 text-lg leading-relaxed">{sentence["english"]}</p>
                </li>
              </ol>

              <div data-panel="dialogue" id="dialogue-panel" class="mt-5 hidden space-y-3">
                <div
                  :for={line <- @episode.dialogue}
                  data-speak={line["line"]}
                  class="flex cursor-pointer items-start gap-3 rounded-2xl border border-base-300 bg-base-100 px-4 py-3 transition-colors hover:border-rose-300 hover:bg-rose-50/50"
                >
                  <span class={[
                    "flex size-8 shrink-0 items-center justify-center rounded-full text-xs font-bold text-white",
                    if(line["speaker"] == "A", do: "bg-rose-500", else: "bg-sky-600")
                  ]}>
                    {line["speaker"]}
                  </span>
                  <p class="min-w-0 pt-1 leading-relaxed">{line["line"]}</p>
                </div>
              </div>

              <div data-panel="vocab" id="vocab-panel" class="mt-5 hidden space-y-6">
                <div :for={{label, level} <- [{"核心词汇", "key"}, {"补充词汇", "supplementary"}]}>
                  <% items = Enum.filter(@episode.vocab, &(&1["level"] == level)) %>
                  <div :if={items != []}>
                    <h2 class="mb-2 text-sm font-semibold text-base-content/60">{label}</h2>
                    <div class="overflow-hidden rounded-2xl border border-base-300">
                      <div
                        :for={item <- items}
                        class="flex items-baseline gap-3 border-b border-base-200 px-4 py-3 last:border-b-0"
                      >
                        <.button
                          type="button"
                          data-speak={item["term"]}
                          aria-label="朗读该词汇"
                          variant="text"
                          size="xs"
                          circle
                          class="self-center"
                        >
                          <.icon name="hero-speaker-wave" class="size-4" />
                        </.button>
                        <span class="shrink-0 font-semibold">{item["term"]}</span>
                        <span :if={item["pos"]} class="shrink-0 text-xs italic text-base-content/45">
                          {item["pos"]}
                        </span>
                        <span class="min-w-0 text-sm text-base-content/70">{item["definition"]}</span>
                      </div>
                    </div>
                  </div>
                </div>
              </div>
            </.sentence_player>
          </section>

          <section :if={@episode == nil} class="min-w-0">
            <p class="mt-12 text-center text-base-content/50">还没有节目数据</p>
          </section>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
