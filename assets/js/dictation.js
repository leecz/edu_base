// 默写练习 hook：新概念课文与文章默写共用。
// 元素需带 data-sentences（JSON：[{english, chinese}]），并提供
// [data-progress] [data-cn] [data-words] [data-result] [data-next-wrap] [data-next]
// [data-playground] [data-done] [data-stats] [data-hint] [data-skip] [data-restart] [data-sound]
export default {
  mounted() {
    this.sentences = JSON.parse(this.el.dataset.sentences || "[]")
      .filter((s) => this.wordsOf(s.english).length > 0)
    this.index = 0
    this.mistakes = 0
    this.sound = true
    this.audioCtx = null

    this.$progress = this.el.querySelector("[data-progress]")
    this.$cn = this.el.querySelector("[data-cn]")
    this.$words = this.el.querySelector("[data-words]")
    this.$result = this.el.querySelector("[data-result]")
    this.$nextWrap = this.el.querySelector("[data-next-wrap]")
    this.$playground = this.el.querySelector("[data-playground]")
    this.$done = this.el.querySelector("[data-done]")
    this.$stats = this.el.querySelector("[data-stats]")

    this.el.querySelector("[data-hint]").addEventListener("click", () => this.hint())
    this.el.querySelector("[data-skip]").addEventListener("click", () => this.skip())
    this.el.querySelector("[data-next]").addEventListener("click", () => this.next())
    this.el.querySelector("[data-restart]").addEventListener("click", () => this.restart())

    const soundBtn = this.el.querySelector("[data-sound]")
    soundBtn.addEventListener("click", () => {
      this.sound = !this.sound
      soundBtn.textContent = this.sound ? "音效：开" : "音效：关"
    })

    // 完成一句后，回车进入下一句（等价于点「下一句」按钮）
    this.onEnter = (e) => {
      if (e.key === "Enter" && this.completed) this.next()
    }
    document.addEventListener("keydown", this.onEnter)

    this.renderSentence()
  },

  destroyed() {
    document.removeEventListener("keydown", this.onEnter)
  },

  wordsOf(english) {
    return english.match(/[A-Za-z'’\-]+/g) || []
  },

  renderSentence() {
    const sentence = this.sentences[this.index]
    this.words = this.wordsOf(sentence.english)
    this.flagged = new Set()
    this.hinted = false
    this.hintCounted = false
    this.completed = false
    this.skipped = false
    this.sentenceStart = Date.now()
    this.active = 0

    this.$progress.textContent = `第 ${this.index + 1} / ${this.sentences.length} 句`
    this.$cn.textContent = sentence.chinese || "（本句无中文，直接默写）"
    this.$result.classList.add("hidden")
    this.$result.classList.remove("bg-warning/10", "text-warning")
    this.$result.classList.add("bg-success/10", "text-success")
    this.$nextWrap.classList.add("hidden")

    this.$words.replaceChildren()
    this.inputs = this.words.map((word, i) => {
      const input = document.createElement("input")
      input.type = "text"
      input.autocomplete = "off"
      input.autocapitalize = "off"
      input.spellcheck = false
      input.dataset.idx = i
      input.style.width = `${word.length + 2}ch`
      input.className = this.inputClass("neutral")
      input.addEventListener("input", () => this.onInput(input, i))
      input.addEventListener("keydown", (e) => this.onKeydown(e, i))
      this.$words.appendChild(input)
      return input
    })

    this.inputs[0] && this.inputs[0].focus()
  },

  inputClass(state) {
    const base =
      "border-0 border-b-2 rounded-none bg-transparent px-0 pb-1 text-center font-mono " +
      "text-xl tracking-widest outline-none transition-colors duration-150 focus:border-current"
    const colors = {
      neutral: "border-base-content/30 text-base-content",
      ok: "border-primary text-base-content",
      wrong: "border-error text-error",
      correct: "border-success text-success",
      hinted: "border-warning text-warning"
    }
    return `${base} ${colors[state]}`
  },

  setState(input, state) {
    input.dataset.state = state
    input.className = this.inputClass(state)
  },

  onInput(input, i) {
    if (input.readOnly) return
    this.keySound()
    this.active = i
    const target = this.words[i].toLowerCase()
    const value = input.value.trim().toLowerCase()

    if (value === target) {
      // 输对不锁定、不变焦：光标留在原地继续闪烁，空格才跳到下一个单词；
      // 继续多输入字母会落入 wrong 分支给出错误反馈
      this.setState(input, "correct")
      input.dataset.done = "1"
      this.checkComplete()
    } else if (target.startsWith(value)) {
      delete input.dataset.done
      this.setState(input, "ok")
    } else {
      delete input.dataset.done
      this.setState(input, "wrong")
      this.errorSound()
    }
  },

  onKeydown(event, i) {
    if (event.key === " ") {
      event.preventDefault()
      const input = this.inputs[i]
      if (!input.readOnly && input.value.trim().toLowerCase() !== this.words[i].toLowerCase()) {
        this.setState(input, "wrong")
        delete input.dataset.done
        this.flagMistake(i)
        this.errorSound()
      }
      this.focusNext(i)
    } else if (event.key === "Backspace" && this.inputs[i].value === "" && i > 0) {
      event.preventDefault()
      const prev = this.inputs[i - 1]
      prev.readOnly = false
      delete prev.dataset.done
      prev.focus()
    }
  },

  focusNext(from) {
    for (let j = from + 1; j < this.inputs.length; j++) {
      if (!this.inputs[j].readOnly && !this.inputs[j].dataset.done) {
        this.inputs[j].focus()
        this.active = j
        return
      }
    }
    this.checkComplete()
  },

  checkComplete() {
    const done = this.inputs.every((input) => input.readOnly || input.dataset.done === "1")
    if (!done) return

    this.completed = true

    const sentence = this.sentences[this.index]
    this.$result.textContent = sentence.english
    this.$result.classList.remove("hidden", "bg-warning/10", "text-warning")
    this.$result.classList.add("bg-success/10", "text-success")
    this.bellSound()
    setTimeout(() => this.carriageSound(), 500)

    // 不自动跳，点「下一句」或按回车继续（最后一句则跳到结果页）
    this.$nextWrap.classList.remove("hidden")
    this.el.querySelector("[data-next]").textContent =
      this.index + 1 < this.sentences.length ? "下一句" : "查看结果"
    this.el.querySelector("[data-next]").focus()

    // 上报本句作答（服务端仅在登录时落库）
    this.pushEvent("sentence_done", {
      index: this.index,
      english: sentence.english,
      user_input: this.inputs.map((input) => input.value).join(" "),
      mistakes: this.flagged.size,
      hints: this.hintCounted ? 1 : 0,
      skipped: this.skipped,
      duration_ms: Date.now() - this.sentenceStart,
      word_count: this.words.length
    })
  },

  hint() {
    // 开关式：再点一次关闭提示；每句只在首次打开时计一次「需巩固」
    if (this.completed) return

    if (this.hinted) {
      this.hinted = false
      this.$result.classList.add("hidden")
      return
    }

    this.hinted = true
    if (!this.hintCounted) {
      this.hintCounted = true
      this.mistakes++
    }

    const sentence = this.sentences[this.index]
    this.$result.textContent = sentence.english
    this.$result.classList.remove("hidden", "bg-success/10", "text-success")
    this.$result.classList.add("bg-warning/10", "text-warning")
  },

  skip() {
    this.skipped = true
    this.inputs.forEach((input, i) => {
      if (!input.readOnly && !input.dataset.done) {
        input.value = this.words[i]
        this.setState(input, "hinted")
        input.readOnly = true
        this.flagMistake(i)
      }
    })
    this.checkComplete()
  },

  next() {
    if (this.index + 1 < this.sentences.length) {
      this.index++
      this.renderSentence()
    } else {
      this.finish()
    }
  },

  finish() {
    this.$playground.classList.add("hidden")
    this.$done.classList.remove("hidden")
    const total = this.sentences.reduce((n, s) => n + this.wordsOf(s.english).length, 0)
    this.$stats.textContent =
      `共 ${this.sentences.length} 句 · ${total} 个单词 · ${this.mistakes} 处需要巩固`
    this.bellSound()
    this.pushEvent("finish", {})
  },

  restart() {
    this.index = 0
    this.mistakes = 0
    this.$done.classList.add("hidden")
    this.$playground.classList.remove("hidden")
    this.renderSentence()
  },

  flagMistake(i) {
    if (this.flagged.has(i)) return
    this.flagged.add(i)
    this.mistakes++
  },

  // —— 打字机音效（WebAudio 合成，无需音频文件）——

  ctx() {
    if (!this.audioCtx) {
      this.audioCtx = new (window.AudioContext || window.webkitAudioContext)()
    }
    return this.audioCtx
  },

  keySound() {
    if (!this.sound) return
    const ctx = this.ctx()
    const t = ctx.currentTime

    // 击键脆响：窄带噪声
    const len = Math.floor(ctx.sampleRate * 0.025)
    const buffer = ctx.createBuffer(1, len, ctx.sampleRate)
    const data = buffer.getChannelData(0)
    for (let i = 0; i < len; i++) data[i] = (Math.random() * 2 - 1) * (1 - i / len)
    const noise = ctx.createBufferSource()
    noise.buffer = buffer
    const band = ctx.createBiquadFilter()
    band.type = "bandpass"
    band.frequency.value = 1800 + Math.random() * 1400
    band.Q.value = 1.2
    const noiseGain = ctx.createGain()
    noiseGain.gain.setValueAtTime(0.22, t)
    noiseGain.gain.exponentialRampToValueAtTime(0.001, t + 0.03)
    noise.connect(band).connect(noiseGain).connect(ctx.destination)
    noise.start(t)

    // 机械撞击：低频短促正弦
    const osc = ctx.createOscillator()
    osc.type = "sine"
    osc.frequency.value = 160 + Math.random() * 40
    const oscGain = ctx.createGain()
    oscGain.gain.setValueAtTime(0.12, t)
    oscGain.gain.exponentialRampToValueAtTime(0.001, t + 0.05)
    osc.connect(oscGain).connect(ctx.destination)
    osc.start(t)
    osc.stop(t + 0.06)
  },

  errorSound() {
    if (!this.sound) return
    const ctx = this.ctx()
    const t = ctx.currentTime
    const osc = ctx.createOscillator()
    osc.type = "square"
    osc.frequency.setValueAtTime(140, t)
    const gain = ctx.createGain()
    gain.gain.setValueAtTime(0.06, t)
    gain.gain.exponentialRampToValueAtTime(0.001, t + 0.12)
    osc.connect(gain).connect(ctx.destination)
    osc.start(t)
    osc.stop(t + 0.12)
  },

  bellSound() {
    if (!this.sound) return
    const ctx = this.ctx()
    const t = ctx.currentTime
    const osc = ctx.createOscillator()
    osc.type = "sine"
    osc.frequency.value = 2093
    const gain = ctx.createGain()
    gain.gain.setValueAtTime(0.18, t)
    gain.gain.exponentialRampToValueAtTime(0.001, t + 1.2)
    osc.connect(gain).connect(ctx.destination)
    osc.start(t)
    osc.stop(t + 1.2)
  },

  carriageSound() {
    if (!this.sound) return
    const ctx = this.ctx()
    const t = ctx.currentTime
    const len = Math.floor(ctx.sampleRate * 0.3)
    const buffer = ctx.createBuffer(1, len, ctx.sampleRate)
    const data = buffer.getChannelData(0)
    for (let i = 0; i < len; i++) data[i] = Math.random() * 2 - 1
    const noise = ctx.createBufferSource()
    noise.buffer = buffer
    const band = ctx.createBiquadFilter()
    band.type = "bandpass"
    band.frequency.setValueAtTime(900, t)
    band.frequency.exponentialRampToValueAtTime(2600, t + 0.28)
    band.Q.value = 2
    const gain = ctx.createGain()
    gain.gain.setValueAtTime(0.0001, t)
    gain.gain.exponentialRampToValueAtTime(0.12, t + 0.05)
    gain.gain.exponentialRampToValueAtTime(0.001, t + 0.3)
    noise.connect(band).connect(gain).connect(ctx.destination)
    noise.start(t)
  }
}
