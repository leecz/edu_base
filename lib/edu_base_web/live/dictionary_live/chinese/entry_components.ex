defmodule EduBaseWeb.DictionaryLive.Chinese.EntryComponents do
  @moduledoc """
  汉字与词语的详情展示组件，供搜索页（内联展示）与详情页共用。

  详情内的组字链接通过 `show_entry` 事件上抛，由所在 LiveView 决定
  是内联展开还是跳转页面。
  """
  use EduBaseWeb, :html

  alias EduBase.Dictionary.Chinese.Word

  attr :char, :any, required: true
  attr :learned, :any, default: nil

  def character_detail(assigns) do
    ~H"""
    <div class="flex flex-col gap-8 sm:flex-row" id="character-detail">
      <div class="shrink-0 text-center">
        <div class="text-8xl font-serif leading-none">{@char.char}</div>
        <div class="mt-3 text-xl text-base-content/70">{@char.pinyin}</div>
        <div class="mt-2 flex items-center justify-center gap-1">
          <button
            type="button"
            id={"speak-char-#{@char.char}"}
            phx-hook="Speak"
            data-text={@char.char}
            data-lang="zh-CN"
            aria-label={"朗读「#{@char.char}」"}
            class="btn btn-ghost btn-sm btn-circle text-base-content/50 hover:text-primary"
          >
            <.icon name="hero-speaker-wave" class="size-5" />
          </button>
          <.learn_button type="chinese_char" ref_key={@char.char} learned={@learned} />
        </div>
      </div>

      <div class="flex-1 space-y-6">
        <dl class="grid grid-cols-3 gap-3">
          <.info_item label="部首" value={@char.radical} />
          <.info_item label="笔画" value={@char.stroke_count && "#{@char.stroke_count} 画"} />
          <.info_item label="结构" value={@char.structure} />
        </dl>

        <section :if={@char.definition} id="character-definition">
          <h2 class="text-sm font-semibold text-base-content/50 uppercase tracking-wide">释义</h2>
          <p
            :for={line <- String.split(@char.definition, "\n", trim: true)}
            class="mt-2 leading-relaxed"
          >
            {line}
          </p>
        </section>
      </div>
    </div>
    """
  end

  attr :word, :any, required: true
  attr :characters, :list, default: []
  attr :learned, :any, default: nil

  def word_detail(assigns) do
    ~H"""
    <div id="word-detail">
      <div class="flex items-baseline gap-4 flex-wrap">
        <h1 class="text-5xl font-serif">
          <%= if @characters == [] do %>
            {@word.word}
          <% else %>
            <button
              :for={char <- @characters}
              type="button"
              phx-click="show_entry"
              phx-value-query={char.char}
              class="hover:text-primary transition-colors cursor-pointer"
              title={"查看「#{char.char}」详情"}
            >
              {char.char}
            </button>
          <% end %>
        </h1>
        <span :if={Word.idiom?(@word)} class="badge badge-outline">成语</span>
        <button
          type="button"
          id={"speak-word-#{@word.id}"}
          phx-hook="Speak"
          data-text={@word.word}
          data-lang="zh-CN"
          aria-label={"朗读「#{@word.word}」"}
          class="btn btn-ghost btn-sm btn-circle self-center text-base-content/50 hover:text-primary"
        >
          <.icon name="hero-speaker-wave" class="size-5" />
        </button>
        <.learn_button type="chinese_word" ref_key={@word.word} learned={@learned} />
      </div>
      <div :if={@word.pinyin} class="mt-2 text-xl text-base-content/70">{@word.pinyin}</div>

      <section :if={@word.definition} class="mt-8" id="word-definition">
        <h2 class="text-sm font-semibold text-base-content/50 uppercase tracking-wide">释义</h2>
        <p
          :for={line <- String.split(@word.definition, "\n", trim: true)}
          class="mt-2 leading-relaxed"
        >
          {line}
        </p>
      </section>

      <section :if={Word.examples(@word) != []} class="mt-8" id="word-examples">
        <h2 class="text-sm font-semibold text-base-content/50 uppercase tracking-wide">例句</h2>
        <ul class="mt-2 space-y-2">
          <li :for={example <- Word.examples(@word)} class="leading-relaxed">
            <span class="text-base-content/40 mr-1">·</span>{example}
          </li>
        </ul>
      </section>

      <section :if={@word.source} class="mt-8" id="word-source">
        <h2 class="text-sm font-semibold text-base-content/50 uppercase tracking-wide">出处</h2>
        <p class="mt-2 leading-relaxed">{@word.source}</p>
      </section>
    </div>
    """
  end

  attr :label, :string, required: true
  attr :value, :any, default: nil

  defp info_item(assigns) do
    ~H"""
    <div class="rounded-lg bg-base-200/60 px-4 py-3">
      <dt class="text-xs text-base-content/50">{@label}</dt>
      <dd class="mt-0.5 font-medium">{@value || "—"}</dd>
    </div>
    """
  end
end
