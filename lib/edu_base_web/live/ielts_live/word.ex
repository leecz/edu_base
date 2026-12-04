defmodule EduBaseWeb.IeltsLive.Word do
  @moduledoc """
  雅思词卡详情：插画、英美发音、中英释义、双例句、搭配、词族、
  近反义、提示；支持加入/移出学习与沿学习路径前后翻页。
  """
  use EduBaseWeb, :live_view

  import EduBaseWeb.IeltsLive.Components

  alias EduBase.{Cognitive, Ielts}
  alias EduBase.Ielts.{Session, Word}

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def handle_params(%{"id" => slug}, _uri, socket) do
    case Ielts.get_word(slug) do
      nil ->
        {:noreply,
         socket
         |> put_flash(:error, "词条不存在")
         |> push_navigate(to: ~p"/ielts/atlas")}

      %Word{} = word ->
        user = socket.assigns.current_scope.user
        memory = Ielts.memory_for(user, slug)

        {:noreply,
         socket
         |> assign(:page_title, word.word)
         |> assign(:word, word)
         |> assign(:memory, memory)
         |> assign(:prev_word, Ielts.neighbor_word(word, :prev))
         |> assign(:next_word, Ielts.neighbor_word(word, :next))}
    end
  end

  @impl true
  def handle_event("toggle_learn", _params, socket) do
    user = socket.assigns.current_scope.user
    word = socket.assigns.word
    payload = Ielts.payload(word)

    {:ok, action} = Cognitive.toggle_item(user, Ielts.type_ref(), word.slug, payload)

    {:noreply,
     socket
     |> assign(:memory, Ielts.memory_for(user, word.slug))
     |> put_flash(:info, if(action == :added, do: "已点亮这个词", else: "已移出学习"))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full max-w-2xl">
        <div class="flex items-center justify-between text-sm">
          <.link navigate={~p"/ielts/atlas"} class="link link-hover text-base-content/60">
            ← 图鉴
          </.link>
          <span class="text-base-content/40">№ {@word.path_order + 1}</span>
        </div>

        <div
          :if={Word.has_media?(@word, :img)}
          class="mt-4 overflow-hidden rounded-2xl border border-base-300 shadow-sm"
        >
          <img src={img_url(@word)} alt={@word.word} class="w-full" loading="lazy" />
        </div>

        <div class="mt-4 flex flex-wrap items-center gap-2">
          <span class="badge badge-sm badge-primary badge-outline">{@word.cefr}</span>
          <span class="badge badge-sm badge-ghost">{Ielts.topic_label(@word.topic)}</span>
          <.state_badge memory={@memory} />
          <div class="ml-auto">
            <.button
              type="button"
              id="toggle-learn"
              phx-click="toggle_learn"
              size="sm"
              variant={if(@memory, do: "outline", else: "primary")}
            >
              <.icon
                name={if(@memory, do: "hero-bookmark-solid", else: "hero-bookmark")}
                class="size-4"
              />
              {if(@memory, do: "移出学习", else: "点亮这个词")}
            </.button>
          </div>
        </div>

        <h1 class="mt-4 text-4xl font-bold tracking-tight">{@word.word}</h1>

        <div class="mt-3 flex flex-wrap items-center gap-x-6 gap-y-2 text-base-content/70">
          <span :if={@word.uk} class="flex items-center gap-2">
            <span class="text-xs text-base-content/45">英</span> {@word.uk}
            <.audio_button
              :if={Word.has_media?(@word, :uk)}
              id="audio-uk"
              src={audio_url(@word, "uk")}
              word={@word.word}
              lang="en-GB"
            />
          </span>
          <span :if={@word.us} class="flex items-center gap-2">
            <span class="text-xs text-base-content/45">美</span> {@word.us}
            <.audio_button
              :if={Word.has_media?(@word, :us)}
              id="audio-us"
              src={audio_url(@word, "us")}
              word={@word.word}
              lang="en-US"
            />
          </span>
        </div>

        <section class="mt-8">
          <h2 class="text-sm font-medium text-base-content/45">释义</h2>
          <div class="mt-3">
            <.sense_list word={@word} />
          </div>
        </section>

        <section :if={@word.examples != []} class="mt-8">
          <h2 class="text-sm font-medium text-base-content/45">例句</h2>
          <div class="mt-3">
            <.example_list word={@word} id_prefix="word" />
          </div>
        </section>

        <section :if={@word.collocations != []} class="mt-8">
          <h2 class="text-sm font-medium text-base-content/45">常用搭配</h2>
          <ul class="mt-3 space-y-2">
            <li :for={col <- @word.collocations} class="flex items-baseline gap-3 text-sm">
              <span class="font-medium">{Session.split_pair(col).en}</span>
              <span class="text-base-content/60">{Session.split_pair(col).zh}</span>
            </li>
          </ul>
        </section>

        <section class="mt-8 space-y-3">
          <.word_row label="词族" items={@word.family} />
          <.word_row label="近义" items={@word.synonyms} />
          <.word_row label="反义" items={@word.antonyms} />
        </section>

        <div
          :if={@word.tip && @word.tip != ""}
          class="mt-8 flex gap-3 rounded-2xl border border-warning/30 bg-warning/10 p-4"
        >
          <.icon name="hero-light-bulb" class="size-5 shrink-0 text-warning" />
          <p class="text-sm leading-relaxed">{@word.tip}</p>
        </div>

        <div
          :if={@word.note && @word.note != ""}
          class="mt-4 flex gap-3 rounded-2xl border border-base-300 bg-base-200/50 p-4"
        >
          <.icon name="hero-information-circle" class="size-5 shrink-0 text-base-content/50" />
          <p class="text-sm leading-relaxed text-base-content/75">{@word.note}</p>
        </div>

        <div
          :if={@memory}
          class="mt-8 rounded-2xl border border-base-300 bg-base-100 p-4 text-sm text-base-content/70"
        >
          <p>
            下次复习 <span class="font-medium">{due_label(@memory.next_review_at)}</span>
            · 间隔 {@memory.interval_days} 天 · 已复习 {@memory.reps} 次
          </p>
        </div>

        <div class="mt-8 flex items-center justify-between">
          <.link
            :if={@prev_word}
            navigate={~p"/ielts/word/#{@prev_word.slug}"}
            id="prev-word"
            class="link link-hover text-sm text-base-content/60"
          >
            ← {@prev_word.word}
          </.link>
          <span :if={!@prev_word}></span>
          <.link
            :if={@next_word}
            navigate={~p"/ielts/word/#{@next_word.slug}"}
            id="next-word"
            class="link link-hover text-sm text-base-content/60"
          >
            {@next_word.word} →
          </.link>
        </div>
      </div>
    </Layouts.app>
    """
  end

  defp due_label(next_review_at) do
    EduBaseWeb.LearningItems.due_label(next_review_at)
  end
end
