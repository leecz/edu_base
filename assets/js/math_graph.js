import MathKnowledgeGraph2D from "./math_knowledge_graph"

const MathGraph = {
  mounted() {
    this.cancelled = false
    const payload = JSON.parse(this.el.dataset.graph)
    const hasLayout = payload.nodes.every(node => [node.x, node.y, node.z].every(Number.isFinite))
    const canvas = document.createElement("canvas")
    const hasWebGL = Boolean(canvas.getContext("webgl2"))

    if (hasLayout && hasWebGL) {
      import("./math_knowledge_graph_3d")
        .then(({default: engine}) => {
          if (!this.cancelled) this.mountEngine(engine)
        })
        .catch(() => {
          if (!this.cancelled) this.mountEngine(MathKnowledgeGraph2D)
        })
    } else {
      this.mountEngine(MathKnowledgeGraph2D)
    }
  },

  mountEngine(engine) {
    this.engine = engine
    Object.entries(engine).forEach(([name, method]) => {
      if (!["mounted", "destroyed"].includes(name)) this[name] = method
    })
    engine.mounted.call(this)
  },

  destroyed() {
    this.cancelled = true
    this.engine?.destroyed?.call(this)
  }
}

export default MathGraph
