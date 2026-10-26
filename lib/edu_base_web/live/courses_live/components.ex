defmodule EduBaseWeb.CoursesLive.Components do
  @moduledoc """
  课程页共享：分册主题色 + 逐句点读播放器（`sentence_player/1`，
  新概念英语与 EnglishPod 365 共用）。
  """
  use Phoenix.Component

  import EduBaseWeb.CoreComponents

  # 每册一个主题色（参照新概念英语经典封面的色彩印象）
  @accents %{
    "NCE1" => %{
      badge: "bg-amber-500",
      text: "text-amber-600",
      hover_border: "hover:border-amber-400",
      soft: "bg-amber-500/10"
    },
    "NCE2" => %{
      badge: "bg-sky-600",
      text: "text-sky-600",
      hover_border: "hover:border-sky-500",
      soft: "bg-sky-600/10"
    },
    "NCE3" => %{
      badge: "bg-emerald-600",
      text: "text-emerald-600",
      hover_border: "hover:border-emerald-500",
      soft: "bg-emerald-600/10"
    },
    "NCE4" => %{
      badge: "bg-violet-600",
      text: "text-violet-600",
      hover_border: "hover:border-violet-500",
      soft: "bg-violet-600/10"
    },
    "ENGLISHPOD" => %{
      badge: "bg-rose-500",
      text: "text-rose-600",
      hover_border: "hover:border-rose-400",
      soft: "bg-rose-500/10"
    }
  }

  @default %{
    badge: "bg-primary",
    text: "text-primary",
    hover_border: "hover:border-primary",
    soft: "bg-primary/10"
  }

  def accent(key), do: Map.get(@accents, key, @default)

  @doc """
  分册编号：`"NCE1"` → `"1"`。
  """
  def book_number(key) do
    case String.trim_leading(key || "", "NCE") do
      "" -> "·"
      number -> number
    end
  end

  @doc """
  逐句点读播放器（新概念英语 / EnglishPod 共用）。

  - 有 `audio_url` 时用 `<audio>` + 时间轴同步高亮；
  - 没有音频时回退到浏览器 speechSynthesis（出现「全文朗读」按钮）；
  - `data-speak` 元素（词汇、对话行）任何时候都走 TTS 点读；
  - 可选 `[data-tab]`/`[data-panel]` 标签页切换，由 hook 在客户端完成。

  内容区（句子列表等）通过默认 slot 传入，列表项用 `data-idx` + `.sentence-no`
  标记以接入高亮。
  """
  attr :id, :any, required: true
  attr :sentences, :list, required: true
  attr :audio_url, :string, default: nil
  attr :show_translation, :boolean, default: false
  slot :controls
  slot :inner_block, required: true

  def sentence_player(assigns) do
    ~H"""
    <div
      id={"sentence-player-#{@id}"}
      phx-hook=".SentencePlayer"
      phx-update="ignore"
      data-sentences={Jason.encode!(@sentences)}
      class="mt-6"
    >
      <div class="sticky top-16 z-30 rounded-2xl border border-base-300 bg-base-100/95 p-4 shadow-md backdrop-blur">
        <audio
          :if={@audio_url}
          id="sentence-audio"
          controls
          preload="none"
          src={@audio_url}
          class="w-full"
        ></audio>
        <div class="mt-3 flex flex-wrap items-center gap-2">
          <.button
            :if={@audio_url == nil}
            type="button"
            id="play-all"
            data-play-all
            variant="primary"
            size="sm"
          >
            <.icon name="hero-play" class="size-4" /> 全文朗读
          </.button>
          <.button
            :if={@show_translation}
            type="button"
            id="toggle-translation"
            data-toggle-cn
            variant="outline"
            size="sm"
          >
            隐藏译文
          </.button>
          <.button type="button" id="toggle-loop" data-toggle-loop variant="outline" size="sm">
            单句循环
          </.button>
          <.button type="button" id="toggle-speed" data-speed variant="outline" size="sm" class="w-16">
            1x
          </.button>
          <span data-progress class="text-xs tabular-nums text-base-content/50">
            0 / {length(@sentences)}
          </span>
          {render_slot(@controls)}
          <p class="ml-auto hidden text-xs text-base-content/45 sm:block">点击任意句子单句点读</p>
        </div>
      </div>

      {render_slot(@inner_block)}

      <script :type={Phoenix.LiveView.ColocatedHook} name=".SentencePlayer">
        export default {
          mounted() {
            // .button 组件形态类：primary（填充）/ outline（描边）/ text（文字按钮）
            this.PRIMARY_CLS = ["bg-primary", "text-primary-content", "hover:bg-primary/85", "active:bg-primary"]
            this.OUTLINE_CLS = ["border", "border-base-300", "bg-transparent", "text-base-content", "hover:bg-base-200/60"]
            this.TEXT_CLS = ["text-base-content/70", "hover:bg-base-200/70", "hover:text-base-content"]
            this.swapClasses = (el, from, to) => {
              el.classList.remove(...from)
              el.classList.add(...to)
            }
            this.audio = this.el.querySelector("audio")
            this.sentences = JSON.parse(this.el.dataset.sentences || "[]")
            this.items = [...this.el.querySelectorAll("[data-idx]")]
            this.stopAt = null
            this.segment = null
            this.current = -1
            this.seeking = false
            this.loop = false
            this.speeds = [1, 0.75, 0.5, 1.25]
            this.speedIndex = 0
            this.token = 0
            this.playingAll = false
            this.progress = this.el.querySelector("[data-progress]")
            this.playAllBtn = this.el.querySelector("[data-play-all]")

            // TTS 嗓音（无音频时的整句朗读、词汇/对话行点读都用它）
            this.voice = null
            const pickVoice = () => {
              const voices = window.speechSynthesis.getVoices()
              this.voice = voices.find(v => /^en([-_]US)?/i.test(v.lang)) || voices.find(v => /^en/i.test(v.lang)) || null
            }
            pickVoice()
            window.speechSynthesis.onvoiceschanged = pickVoice

            this.items.forEach((item) => {
              item.addEventListener("click", () => this.playSegment(Number(item.dataset.idx)))
            })

            if (this.audio) {
              this.audio.addEventListener("timeupdate", () => this.onTimeUpdate())
              this.audio.addEventListener("seeked", () => { this.seeking = false })
              // 开始播放音频时停掉 TTS，避免双声道
              this.audio.addEventListener("play", () => this.stopSpeaking())
            }

            const cnToggle = this.el.querySelector("[data-toggle-cn]")
            if (cnToggle) {
              cnToggle.addEventListener("click", () => {
                const hidden = this.el.classList.toggle("hide-cn")
                cnToggle.textContent = hidden ? "显示译文" : "隐藏译文"
                this.el.querySelectorAll(".cn-line").forEach((el) => el.classList.toggle("hidden", hidden))
              })
            }

            const loopBtn = this.el.querySelector("[data-toggle-loop]")
            loopBtn.addEventListener("click", () => {
              this.loop = !this.loop
              this.swapClasses(loopBtn, this.loop ? this.OUTLINE_CLS : this.PRIMARY_CLS, this.loop ? this.PRIMARY_CLS : this.OUTLINE_CLS)
            })

            const speedBtn = this.el.querySelector("[data-speed]")
            speedBtn.addEventListener("click", () => {
              this.speedIndex = (this.speedIndex + 1) % this.speeds.length
              const rate = this.speeds[this.speedIndex]
              if (this.audio) this.audio.playbackRate = rate
              speedBtn.textContent = `${rate}x`
            })

            if (this.playAllBtn) {
              this.playAllBtn.addEventListener("click", () => {
                if (this.playingAll) {
                  this.stopSpeaking()
                } else {
                  this.playingAll = true
                  this.updatePlayButton()
                  this.speakSentence(this.current >= 0 ? this.current : 0)
                }
              })
            }

            this.el.querySelectorAll("[data-speak]").forEach((el) => {
              el.addEventListener("click", () => {
                if (this.audio) this.audio.pause()
                this.playingAll = false
                this.updatePlayButton()
                this.speakText(el.dataset.speak)
              })
            })

            // 可选的标签页切换（EnglishPod：全文 / 对话 / 词汇）
            const tabs = [...this.el.querySelectorAll("[data-tab]")]
            const panels = [...this.el.querySelectorAll("[data-panel]")]
            tabs.forEach((btn) => {
              btn.addEventListener("click", () => {
                tabs.forEach((b) => {
                  const on = b === btn
                  this.swapClasses(b, on ? this.TEXT_CLS : this.PRIMARY_CLS, on ? this.PRIMARY_CLS : this.TEXT_CLS)
                })
                panels.forEach((p) => p.classList.toggle("hidden", p.dataset.panel !== btn.dataset.tab))
              })
            })
          },
          playSegment(index) {
            if (this.audio) {
              const sentence = this.sentences[index]
              if (!sentence) return
              const next = this.sentences[index + 1]
              this.segment = index
              this.stopAt = next ? next.time : null
              // seek 期间的 timeupdate 仍按旧时间计算，先锁定高亮到目标句
              this.seeking = true
              this.audio.currentTime = sentence.time
              this.setActive(index)
              this.audio.play()
            } else {
              this.playingAll = false
              this.updatePlayButton()
              this.speakSentence(index)
            }
          },
          onTimeUpdate() {
            const t = this.audio.currentTime
            if (this.stopAt !== null && t >= this.stopAt - 0.05) {
              if (this.loop && this.segment !== null) {
                this.seeking = true
                this.audio.currentTime = this.sentences[this.segment].time
              } else {
                this.audio.pause()
                this.stopAt = null
                this.segment = null
              }
            }
            if (this.seeking) return
            let index = -1
            for (let i = this.sentences.length - 1; i >= 0; i--) {
              if (t >= this.sentences[i].time) { index = i; break }
            }
            this.setActive(index)
          },
          speakSentence(index) {
            const sentence = this.sentences[index]
            if (!sentence) { this.stopSpeaking(); return }
            this.setActive(index)
            this.speakText(sentence.english, () => {
              if (this.playingAll) this.speakSentence(index + 1)
              else if (this.loop) this.speakSentence(index)
            })
          },
          speakText(text, onend) {
            if (!text) return
            window.speechSynthesis.cancel()
            // cancel() 在部分浏览器会触发旧 utterance 的 onend，用 token 作废旧回调
            const token = ++this.token
            const utterance = new SpeechSynthesisUtterance(text)
            if (this.voice) utterance.voice = this.voice
            utterance.lang = "en-US"
            utterance.rate = this.speeds[this.speedIndex]
            utterance.onend = () => { if (token === this.token && onend) onend() }
            window.speechSynthesis.speak(utterance)
          },
          stopSpeaking() {
            this.playingAll = false
            this.token++
            window.speechSynthesis.cancel()
            this.updatePlayButton()
          },
          updatePlayButton() {
            if (this.playAllBtn) this.playAllBtn.innerHTML = this.playingAll ? "■ 停止" : "▶ 全文朗读"
          },
          setActive(index) {
            if (index === this.current) return
            this.current = index
            this.items.forEach((item, i) => {
              const active = i === index
              item.classList.toggle("bg-primary/10", active)
              const chip = item.querySelector(".sentence-no")
              chip.classList.toggle("bg-primary", active)
              chip.classList.toggle("text-white", active)
              chip.classList.toggle("bg-base-200", !active)
              chip.classList.toggle("text-base-content/50", !active)
            })
            if (index >= 0 && this.progress) {
              this.progress.textContent = `${index + 1} / ${this.sentences.length}`
            }
            const item = this.items[index]
            if (item) item.scrollIntoView({ block: "nearest", behavior: "smooth" })
          },
          destroyed() {
            this.token++
            window.speechSynthesis.cancel()
            window.speechSynthesis.onvoiceschanged = null
          }
        }
      </script>
    </div>
    """
  end
end
