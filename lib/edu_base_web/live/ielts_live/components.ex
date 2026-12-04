defmodule EduBaseWeb.IeltsLive.Components do
  @moduledoc """
  雅思词汇共享组件：媒体 URL、音频播放按钮（IeltsAudio hook）、
  例句 headword 高亮、词条区块。
  """

  use EduBaseWeb, :html

  alias EduBase.Ielts
  alias EduBase.Ielts.{Session, Word}

  ## 媒体 URL

  def img_url(%Word{slug: slug}), do: "/ielts-media/img/#{slug}.webp"
  def thumb_url(%Word{slug: slug}), do: "/ielts-media/thumb/#{slug}.webp"
  def audio_url(%Word{slug: slug}, kind), do: "/ielts-media/audio/#{kind}/#{slug}.mp3"

  ## 音频播放按钮

  @doc """
  音频播放按钮（IeltsAudio hook 管理）。播放失败自动降级为
  Web Speech Synthesis 朗读 `word`。`slow` 提供 0.7x 慢放。
  """
  attr :id, :string, required: true
  attr :src, :string, required: true
  attr :word, :string, required: true, doc: "语音合成降级用的朗读文本"
  attr :lang, :string, default: "en-GB"
  attr :label, :string, default: nil, doc: "按钮旁的说明文字"
  attr :autoplay, :boolean, default: false
  attr :slow, :boolean, default: false
  attr :big, :boolean, default: false

  def audio_button(assigns) do
    ~H"""
    <span
      id={@id}
      phx-hook="IeltsAudio"
      phx-update="ignore"
      data-src={@src}
      data-word={@word}
      data-lang={@lang}
      data-autoplay={to_string(@autoplay)}
      class="inline-flex items-center gap-1 align-middle"
    >
      <button
        type="button"
        data-action="play"
        aria-label="播放"
        class={[
          "inline-flex items-center justify-center rounded-full text-primary transition-colors hover:bg-primary/10",
          if(@big, do: "size-12 bg-primary/10", else: "size-7")
        ]}
      >
        <.icon name="hero-speaker-wave" class={if(@big, do: "size-6", else: "size-4")} />
      </button>
      <button
        :if={@slow}
        type="button"
        data-action="slow"
        class="rounded-full px-2 py-1 text-xs text-base-content/50 transition-colors hover:bg-base-200 hover:text-base-content"
      >
        0.7x
      </button>
      <span :if={@label} class="text-xs text-base-content/50">{@label}</span>
    </span>
    """
  end

  ## 例句高亮

  @doc "例句渲染，headword（含词形变化）用 <mark> 高亮。"
  attr :sentence, :string, required: true
  attr :word, :string, required: true

  def highlighted_sentence(assigns) do
    parts = Session.split_highlight(assigns.sentence, assigns.word)

    assigns =
      case parts do
        {before, hit, rest} ->
          assign(assigns, before: before, hit: hit, rest: rest, found: true)

        nil ->
          assign(assigns, before: assigns.sentence, hit: nil, rest: "", found: false)
      end

    ~H"""
    <span :if={!@found}>{@before}</span>
    <span :if={@found}>{@before}<mark class="rounded bg-primary/20 px-0.5 text-primary">{@hit}</mark>{@rest}</span>
    """
  end

  ## 词条区块

  @doc "义项列表（pos + zh + en）。"
  attr :word, Word, required: true

  def sense_list(assigns) do
    ~H"""
    <ol class="space-y-3">
      <li :for={sense <- @word.senses} class="flex gap-3">
        <span class="w-10 shrink-0 text-sm text-base-content/50">{sense["pos"]}</span>
        <div>
          <p class="font-medium">{sense["zh"]}</p>
          <p :if={sense["en"]} class="mt-0.5 text-sm text-base-content/60">{sense["en"]}</p>
        </div>
      </li>
    </ol>
    """
  end

  @doc "例句区块：ex[0] 日常、ex[1] 雅思语境，各带朗读。"
  attr :word, Word, required: true
  attr :id_prefix, :string, required: true

  def example_list(assigns) do
    ~H"""
    <div class="space-y-4">
      <div :for={{ex, idx} <- Enum.with_index(@word.examples)}>
        <p class="text-xs font-medium text-base-content/45">
          {if(idx == 0, do: "日常", else: "雅思语境")}
        </p>
        <p class="mt-1 leading-relaxed">
          <.highlighted_sentence sentence={ex["en"]} word={@word.word} />
          <.audio_button
            :if={ex_audio_kind(@word, idx)}
            id={"#{@id_prefix}-ex#{idx}"}
            src={audio_url(@word, ex_audio_kind(@word, idx))}
            word={ex["en"]}
          />
        </p>
        <p class="mt-0.5 text-sm text-base-content/60">{ex["zh"]}</p>
      </div>
    </div>
    """
  end

  defp ex_audio_kind(word, 0), do: if(Word.has_media?(word, :ex), do: "ex")
  defp ex_audio_kind(word, 1), do: if(Word.has_media?(word, :ex2), do: "ex2")

  @doc "词族 / 近义 / 反义横排 chips。"
  attr :label, :string, required: true
  attr :items, :list, required: true

  def word_row(assigns) do
    ~H"""
    <div :if={@items != []} class="flex flex-wrap items-baseline gap-2">
      <span class="w-12 shrink-0 text-xs text-base-content/45">{@label}</span>
      <span
        :for={item <- @items}
        class="rounded-full bg-base-200 px-2.5 py-0.5 text-sm text-base-content/80"
      >
        {item}
      </span>
    </div>
    """
  end

  @doc "学习状态徽章。"
  attr :memory, :any, default: nil

  def state_badge(assigns) do
    ~H"""
    <span :if={@memory && Ielts.mastered?(@memory)} class="badge badge-sm badge-success">已掌握</span>
    <span
      :if={@memory && !Ielts.mastered?(@memory)}
      class="badge badge-sm badge-warning badge-outline"
    >
      学习中
    </span>
    """
  end
end
