defmodule EduBaseWeb.DictionaryLive.English.EntryComponents do
  @moduledoc """
  英汉词典词条展示组件（ECDICT 数据）。
  """

  use EduBaseWeb, :html

  alias EduBase.Dictionary.English

  attr :word, :any, required: true
  attr :learned, :any, default: nil

  # 详情面板：移动端紧跟结果列表，桌面端固定为右侧栏
  def english_detail(assigns) do
    ~H"""
    <div
      id={"en-detail-#{@word.id}"}
      tabindex="-1"
      phx-mounted={JS.focus()}
      class="scroll-mt-24 rounded-2xl border border-primary/30 bg-base-100 p-6 shadow-sm outline-none lg:sticky lg:top-24 lg:col-start-2 lg:row-start-1 lg:max-h-[calc(100vh-8rem)] lg:overflow-y-auto"
    >
      <div class="flex items-start gap-3">
        <div>
          <h2 class="text-2xl font-semibold">{@word.word}</h2>
          <p :if={@word.phonetic} class="mt-1 text-base-content/60">/{@word.phonetic}/</p>
        </div>
        <.button
          type="button"
          id={"speak-en-#{@word.id}"}
          phx-hook="Speak"
          data-text={@word.word}
          data-lang="en-US"
          data-voice="youdao"
          aria-label={"朗读 #{@word.word}"}
          variant="text"
          size="sm"
          circle
          class="shrink-0 text-base-content/50 hover:text-primary"
        >
          <.icon name="hero-speaker-wave" class="size-5" />
        </.button>
        <.learn_button type="english_word" ref_key={@word.word} learned={@learned} />
        <.button
          type="button"
          id="close-en-detail"
          phx-click="close_entry"
          aria-label="关闭详情"
          variant="text"
          size="sm"
          circle
          class="ml-auto shrink-0 text-base-content/60"
        >
          <.icon name="hero-x-mark" class="w-5 h-5" />
        </.button>
      </div>

      <div :if={labels(@word) != []} class="mt-3 flex flex-wrap gap-2">
        <span :for={label <- labels(@word)} class="badge badge-outline badge-sm">{label}</span>
      </div>

      <p :if={@word.frq || @word.bnc} class="mt-2 text-xs text-base-content/50">
        <span :if={@word.frq}>当代词频 #{@word.frq}</span>
        <span :if={@word.frq && @word.bnc}> · </span>
        <span :if={@word.bnc}>BNC 词频 #{@word.bnc}</span>
      </p>

      <.en_section :if={@word.translation} title="中文释义" text={@word.translation} />
      <.en_section :if={@word.definition} title="英文释义" text={@word.definition} />

      <section :if={English.exchanges(@word) != []} class="mt-5">
        <h3 class="text-sm font-semibold text-base-content/50 tracking-wide">词形变化</h3>
        <dl class="mt-2 grid grid-cols-[auto_1fr] gap-x-4 gap-y-1.5 text-sm">
          <%= for {label, value} <- English.exchanges(@word) do %>
            <dt class="text-base-content/50">{label}</dt>
            <dd class="font-medium">{value}</dd>
          <% end %>
        </dl>
      </section>
    </div>
    """
  end

  defp labels(word) do
    Enum.concat([
      English.tags(word),
      if(word.oxford, do: ["牛津3000"], else: []),
      if(word.collins, do: ["柯林斯#{String.duplicate("★", word.collins)}"], else: [])
    ])
  end

  attr :title, :string, required: true
  attr :text, :string, required: true

  defp en_section(assigns) do
    ~H"""
    <section class="mt-5 rounded-r-xl border-l-[3px] border-primary/60 bg-base-200 p-4">
      <h3 class="text-sm font-semibold text-base-content/50 tracking-wide">{@title}</h3>
      <p class="mt-2 max-w-[38rem] text-sm md:text-base leading-[1.75] text-pretty text-base-content/75 whitespace-pre-line">
        {@text}
      </p>
    </section>
    """
  end
end
