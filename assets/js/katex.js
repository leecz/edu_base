import katex from "katex"

const KaTeX = {
  mounted() {
    this.renderFormula()
  },

  updated() {
    this.renderFormula()
  },

  renderFormula() {
    const latex = this.el.dataset.latex
    const mathStyle = this.el.dataset.mathStyle
    if (!latex || !mathStyle) return

    katex.render(latex, this.el, {
      displayMode: mathStyle === "display",
      throwOnError: false,
      trust: false,
      strict: "warn",
      output: "htmlAndMathml"
    })
  }
}

export default KaTeX
