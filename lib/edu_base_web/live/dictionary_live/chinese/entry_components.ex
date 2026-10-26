defmodule EduBaseWeb.DictionaryLive.Chinese.EntryComponents do
  @moduledoc """
  汉字与词语的详情展示组件，供搜索页（内联展示）与详情页共用。

  详情内的组字链接通过 `show_entry` 事件上抛，由所在 LiveView 决定
  是内联展开还是跳转页面。
  """
  use EduBaseWeb, :html

  alias EduBase.Dictionary.Chinese
  alias EduBase.Dictionary.Chinese.Word

  attr :char, :any, required: true
  attr :learned, :any, default: nil

  def character_detail(assigns) do
    ~H"""
    <div class="flex flex-col gap-8 sm:flex-row" id="character-detail">
      <div class="shrink-0 text-center">
        <%= if path = Chinese.stroke_data_path(@char.char) do %>
          <div
            id={"stroke-detail-#{@char.char}"}
            phx-hook=".StrokeLoop"
            phx-update="ignore"
            data-url={path}
            class="mx-auto h-36 w-36 rounded-xl border border-base-300 bg-base-200/40 p-2"
          >
            <%!-- 笔顺加载失败时保留字形兜底 --%>
            <div class="flex h-full items-center justify-center text-7xl font-serif">
              {@char.char}
            </div>
          </div>
        <% else %>
          <div class="text-8xl font-serif leading-none">{@char.char}</div>
        <% end %>
        <div class="mt-3 text-xl text-base-content/70">{@char.pinyin}</div>
        <div class="mt-2 flex items-center justify-center gap-1">
          <.button
            type="button"
            id={"speak-char-#{@char.char}"}
            phx-hook="Speak"
            data-text={@char.char}
            data-lang="zh-CN"
            aria-label={"朗读「#{@char.char}」"}
            variant="text"
            size="sm"
            circle
            class="text-base-content/50 hover:text-primary"
          >
            <.icon name="hero-speaker-wave" class="size-5" />
          </.button>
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

    <script :type={Phoenix.LiveView.ColocatedHook} name=".StrokeLoop">
      export default {
        mounted() { this.load() },
        destroyed() { clearTimeout(this._timer) },
        async load() {
          try {
            const res = await fetch(this.el.dataset.url)
            if (!res.ok) return
            const data = await res.json()
            this.build(data)
            this.loop()
          } catch (e) { /* 静默降级：笔顺加载失败时仅显示字形 */ }
        },
        build(data) {
          const strokes = data.strokes || []
          const medians = data.medians || []
          const ns = "http://www.w3.org/2000/svg"

          const svg = document.createElementNS(ns, "svg")
          svg.setAttribute("viewBox", "0 0 1024 1024")
          svg.classList.add("h-full", "w-full")

          const group = document.createElementNS(ns, "g")
          group.setAttribute("transform", "scale(1, -1) translate(0, -900)")
          svg.appendChild(group)

          strokes.forEach((d) => {
            const ghost = document.createElementNS(ns, "path")
            ghost.setAttribute("d", d)
            ghost.setAttribute("fill", "currentColor")
            ghost.setAttribute("opacity", "0.12")
            group.appendChild(ghost)
          })

          this.solids = strokes.map((d) => {
            const solid = document.createElementNS(ns, "path")
            solid.setAttribute("d", d)
            solid.setAttribute("fill", "currentColor")
            solid.setAttribute("opacity", "0")
            group.appendChild(solid)
            return solid
          })

          this.pens = medians.map((points) => {
            const d = "M " + points.map(([x, y]) => `${x} ${y}`).join(" L ")
            const pen = document.createElementNS(ns, "path")
            pen.setAttribute("d", d)
            pen.setAttribute("fill", "none")
            pen.setAttribute("stroke", "#e11d48")
            pen.setAttribute("stroke-width", "90")
            pen.setAttribute("stroke-linecap", "round")
            pen.setAttribute("opacity", "0")
            group.appendChild(pen)
            return pen
          })

          this.el.replaceChildren(svg)
        },
        async loop() {
          this.solids.forEach((s) => s.setAttribute("opacity", "0"))
          for (let i = 0; i < this.pens.length; i++) { await this.draw(i) }
          this._timer = setTimeout(() => this.loop(), 1000)
        },
        draw(i) {
          return new Promise((resolve) => {
            const pen = this.pens[i]
            const len = pen.getTotalLength()
            pen.style.strokeDasharray = `${len}px`
            pen.style.strokeDashoffset = `${len}px`
            pen.setAttribute("opacity", "0.35")
            const duration = Math.min(600, Math.max(150, len * 0.6))
            const anim = pen.animate(
              [{ strokeDashoffset: `${len}px` }, { strokeDashoffset: "0px" }],
              { duration, easing: "ease-in-out", fill: "forwards" }
            )
            anim.onfinish = () => {
              pen.setAttribute("opacity", "0")
              this.solids[i] && this.solids[i].setAttribute("opacity", "1")
              resolve()
            }
          })
        }
      }
    </script>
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
        <.button
          type="button"
          id={"speak-word-#{@word.id}"}
          phx-hook="Speak"
          data-text={@word.word}
          data-lang="zh-CN"
          aria-label={"朗读「#{@word.word}」"}
          variant="text"
          size="sm"
          circle
          class="self-center text-base-content/50 hover:text-primary"
        >
          <.icon name="hero-speaker-wave" class="size-5" />
        </.button>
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
