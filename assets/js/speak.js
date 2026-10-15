// 语音朗读。
// 用法：<button phx-hook="Speak" data-text="..." data-lang="zh-CN|en-US" data-voice="youdao">
//
// 带 data-voice="youdao" 时优先使用有道发音接口（真实录音），
// 网络不可用或接口失败时回退到浏览器的 window.speechSynthesis。
const Speak = {
  mounted() {
    this.el.addEventListener("click", (event) => {
      event.preventDefault()
      event.stopPropagation()

      const text = this.el.dataset.text
      if (!text) return

      window.speechSynthesis && window.speechSynthesis.cancel()

      if (this.el.dataset.voice === "youdao" && navigator.onLine !== false) {
        this.playYoudao(text)
      } else {
        this.speakLocal(text)
      }
    })
  },

  playYoudao(text) {
    const url = `https://dict.youdao.com/dictvoice?type=0&audio=${encodeURIComponent(text)}`
    const audio = new Audio(url)

    audio.addEventListener("error", () => this.speakLocal(text), { once: true })
    audio.play().catch(() => this.speakLocal(text))
  },

  speakLocal(text) {
    if (!("speechSynthesis" in window)) return

    const utterance = new SpeechSynthesisUtterance(text)
    utterance.lang = this.el.dataset.lang || "zh-CN"
    utterance.rate = Number(this.el.dataset.rate || 1)

    window.speechSynthesis.speak(utterance)
  }
}

export default Speak
