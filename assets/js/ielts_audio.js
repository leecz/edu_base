// 雅思词汇音频播放。
// 用法（由 IeltsLive.Components.audio_button 渲染）：
//   <span id="..." phx-hook="IeltsAudio" phx-update="ignore"
//         data-src="/ielts-media/audio/uk/abandon.mp3" data-word="abandon"
//         data-lang="en-GB" data-autoplay="true">
//     <button data-action="play">...</button>
//     <button data-action="slow">0.7x</button>
//   </span>
//
// 录音播放失败（404/网络错误）时降级为 Web Speech Synthesis 朗读 data-word。
const IeltsAudio = {
  mounted() {
    this.failed = false

    this.el.addEventListener("click", (event) => {
      const button = event.target.closest("[data-action]")
      if (!button || !this.el.contains(button)) return
      event.preventDefault()
      this.play(button.dataset.action === "slow" ? 0.7 : 1)
    })

    if (this.el.dataset.autoplay === "true") {
      this.play(1)
    }
  },

  play(rate) {
    if (this.failed) return this.speakLocal(rate)

    const src = this.el.dataset.src
    if (!src) return this.speakLocal(rate)

    this.audio = this.audio || new Audio(src)
    this.audio.addEventListener("error", () => {
      this.failed = true
      this.speakLocal(rate)
    }, { once: true })

    this.audio.playbackRate = rate
    this.audio.currentTime = 0
    this.audio.play().catch(() => {
      this.failed = true
      this.speakLocal(rate)
    })
  },

  speakLocal(rate) {
    if (!("speechSynthesis" in window)) return

    const text = this.el.dataset.word
    if (!text) return

    window.speechSynthesis.cancel()

    const utterance = new SpeechSynthesisUtterance(text)
    utterance.lang = this.el.dataset.lang || "en-GB"
    utterance.rate = rate

    window.speechSynthesis.speak(utterance)
  },

  destroyed() {
    if (this.audio) {
      this.audio.pause()
      this.audio = null
    }
  }
}

export default IeltsAudio
