const MathKnowledgeGraph = {
  mounted() {
    this.payload = JSON.parse(this.el.dataset.graph)
    this.nodes = []
    this.edges = []
    this.scale = 1
    this.offset = {x: 0, y: 0}
    this.pointers = new Map()
    this.canvas = document.createElement("canvas")
    this.canvas.className = "absolute inset-0 h-full w-full touch-none outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-[#1b6c80]"
    this.canvas.tabIndex = 0
    this.canvas.setAttribute("role", "application")
    this.canvas.setAttribute("aria-label", "数学概念图谱。拖动平移，滚轮缩放，点击概念查看详情；也可使用右侧关联列表进行键盘导航。")
    this.el.querySelector("p")?.remove()
    this.el.prepend(this.canvas)
    this.ctx = this.canvas.getContext("2d")

    this.resizeObserver = new ResizeObserver(() => {
      this.resize()
      this.fit()
      this.draw()
    })
    this.resizeObserver.observe(this.el)

    this.onWheel = event => this.zoomAt(event)
    this.onPointerDown = event => this.pointerDown(event)
    this.onPointerMove = event => this.pointerMove(event)
    this.onPointerUp = event => this.pointerUp(event)
    this.onKeyDown = event => this.keyDown(event)
    this.canvas.addEventListener("wheel", this.onWheel, {passive: false})
    this.canvas.addEventListener("pointerdown", this.onPointerDown)
    this.canvas.addEventListener("pointermove", this.onPointerMove)
    this.canvas.addEventListener("pointerup", this.onPointerUp)
    this.canvas.addEventListener("pointercancel", this.onPointerUp)
    this.canvas.addEventListener("pointerleave", () => {
      if (!this.drag) {
        this.hovered = null
        this.draw()
      }
    })
    this.canvas.addEventListener("keydown", this.onKeyDown)

    this.el.querySelectorAll("[data-graph-action]").forEach(button => {
      button.addEventListener("click", () => {
        const action = button.dataset.graphAction
        if (action === "fit") this.fit()
        if (action === "zoom-in") this.zoomBy(1.25)
        if (action === "zoom-out") this.zoomBy(0.8)
        this.draw()
      })
    })

    this.handleEvent("graph:update", payload => {
      const previousSignature = this.signature
      this.payload = payload
      const nextSignature = this.graphSignature(payload)
      if (previousSignature !== nextSignature) {
        this.loadGraph()
        this.layout()
        this.fit()
      }
      this.draw()
    })

    this.themeObserver = new MutationObserver(() => this.draw())
    this.themeObserver.observe(document.documentElement, {attributes: true, attributeFilter: ["data-theme"]})
    this.resize()
    this.loadGraph()
    this.layout()
    this.fit()
    this.draw()
  },

  destroyed() {
    this.resizeObserver?.disconnect()
    this.themeObserver?.disconnect()
  },

  graphSignature(payload) {
    return JSON.stringify([payload.nodes.map(node => node.id), payload.edges])
  },

  loadGraph() {
    this.signature = this.graphSignature(this.payload)
    this.nodes = this.payload.nodes.map((node, index) => ({
      ...node,
      index,
      x: 0,
      y: 0,
      vx: 0,
      vy: 0,
      radius: Math.min(11, 3.8 + Math.sqrt(node.degree || 0) * 0.55)
    }))
    this.nodeById = new Map(this.nodes.map(node => [node.id, node]))
    this.edges = this.payload.edges
      .map(edge => ({source: this.nodeById.get(edge.source), target: this.nodeById.get(edge.target)}))
      .filter(edge => edge.source && edge.target)
    this.hovered = null
    const empty = this.el.querySelector("#graph-empty")
    if (empty) {
      empty.style.display = this.nodes.length ? "none" : "grid"
    }
  },

  layout() {
    const groups = new Map()
    this.nodes.forEach(node => {
      if (!groups.has(node.category)) groups.set(node.category, [])
      groups.get(node.category).push(node)
    })

    const groupList = [...groups.entries()].sort(([a], [b]) => a.localeCompare(b))
    const columns = Math.ceil(Math.sqrt(groupList.length * 1.2))
    const goldenAngle = Math.PI * (3 - Math.sqrt(5))

    groupList.forEach(([, nodes], groupIndex) => {
      const column = groupIndex % columns
      const row = Math.floor(groupIndex / columns)
      const center = {
        x: (column - (columns - 1) / 2) * 370,
        y: (row - (Math.ceil(groupList.length / columns) - 1) / 2) * 330
      }
      const radius = Math.max(42, Math.sqrt(nodes.length) * 25)
      nodes.forEach((node, index) => {
        const angle = index * goldenAngle
        const distance = radius * Math.sqrt((index + 0.5) / Math.max(nodes.length, 1))
        node.x = center.x + Math.cos(angle) * distance
        node.y = center.y + Math.sin(angle) * distance
        node.center = center
      })
    })

    for (let tick = 0; tick < 140; tick += 1) {
      this.edges.forEach(edge => {
        const dx = edge.target.x - edge.source.x
        const dy = edge.target.y - edge.source.y
        const distance = Math.max(1, Math.hypot(dx, dy))
        const force = (distance - 52) * 0.0007
        const fx = dx / distance * force
        const fy = dy / distance * force
        edge.source.vx += fx
        edge.source.vy += fy
        edge.target.vx -= fx
        edge.target.vy -= fy
      })

      const grid = new Map()
      const cellSize = 72
      this.nodes.forEach(node => {
        const key = `${Math.floor(node.x / cellSize)},${Math.floor(node.y / cellSize)}`
        if (!grid.has(key)) grid.set(key, [])
        grid.get(key).push(node)
      })

      this.nodes.forEach(node => {
        const gx = Math.floor(node.x / cellSize)
        const gy = Math.floor(node.y / cellSize)
        for (let x = gx - 1; x <= gx + 1; x += 1) {
          for (let y = gy - 1; y <= gy + 1; y += 1) {
            const nearby = grid.get(`${x},${y}`) || []
            nearby.forEach(other => {
              if (other.index <= node.index) return
              let dx = node.x - other.x
              let dy = node.y - other.y
              let distance = Math.hypot(dx, dy)
              if (distance < 1) {
                dx = (node.index % 3) - 1
                dy = (other.index % 3) - 1
                distance = 1
              }
              if (distance < 72) {
                const force = (72 - distance) * 0.035
                const fx = dx / distance * force
                const fy = dy / distance * force
                node.vx += fx
                node.vy += fy
                other.vx -= fx
                other.vy -= fy
              }
            })
          }
        }

        node.vx += (node.center.x - node.x) * 0.014
        node.vy += (node.center.y - node.y) * 0.014
      })

      this.nodes.forEach(node => {
        node.vx *= 0.78
        node.vy *= 0.78
        const speed = Math.hypot(node.vx, node.vy)
        if (speed > 5) {
          node.vx = node.vx / speed * 5
          node.vy = node.vy / speed * 5
        }
        node.x += node.vx
        node.y += node.vy
      })
    }
  },

  resize() {
    const rect = this.el.getBoundingClientRect()
    this.width = Math.max(1, rect.width)
    this.height = Math.max(1, rect.height)
    const ratio = Math.min(window.devicePixelRatio || 1, 2)
    this.canvas.width = Math.round(this.width * ratio)
    this.canvas.height = Math.round(this.height * ratio)
    this.canvas.style.width = `${this.width}px`
    this.canvas.style.height = `${this.height}px`
    this.ctx.setTransform(ratio, 0, 0, ratio, 0, 0)
    this.ratio = ratio
  },

  fit() {
    if (!this.nodes.length) return
    const xs = this.nodes.map(node => node.x)
    const ys = this.nodes.map(node => node.y)
    const minX = Math.min(...xs)
    const maxX = Math.max(...xs)
    const minY = Math.min(...ys)
    const maxY = Math.max(...ys)
    const padding = 54
    this.scale = Math.min(
      1.4,
      Math.max(0.08, Math.min((this.width - padding * 2) / Math.max(1, maxX - minX), (this.height - padding * 2) / Math.max(1, maxY - minY)))
    )
    this.offset = {
      x: this.width / 2 - (minX + maxX) / 2 * this.scale,
      y: this.height / 2 - (minY + maxY) / 2 * this.scale
    }
  },

  zoomBy(factor, point = {x: this.width / 2, y: this.height / 2}) {
    const world = this.toWorld(point)
    this.scale = Math.max(0.08, Math.min(4, this.scale * factor))
    this.offset = {x: point.x - world.x * this.scale, y: point.y - world.y * this.scale}
  },

  zoomAt(event) {
    event.preventDefault()
    const point = this.eventPoint(event)
    this.zoomBy(Math.exp(-event.deltaY * 0.0015), point)
    this.draw()
  },

  colors() {
    const styles = getComputedStyle(document.documentElement)
    const dark = document.documentElement.dataset.theme === "dark"
    return {
      edge: dark ? "rgba(240,232,223,0.10)" : "rgba(98,88,78,0.13)",
      activeEdge: dark ? "#6bb7c5" : "#1b6c80",
      node: styles.getPropertyValue("--color-base-content").trim() || "#26211c",
      muted: dark ? "#8f877f" : "#a49a8f",
      connected: dark ? "#a9d5dd" : "#4f91a1",
      selected: dark ? "#6bb7c5" : "#1b6c80",
      label: styles.getPropertyValue("--color-base-content").trim() || "#26211c",
      labelMuted: dark ? "#b4aaa0" : "#6b6259",
      surface: styles.getPropertyValue("--color-base-100").trim() || "#ffffff"
    }
  },

  draw() {
    if (!this.ctx) return
    const ctx = this.ctx
    const colors = this.colors()
    ctx.setTransform(this.ratio, 0, 0, this.ratio, 0, 0)
    ctx.clearRect(0, 0, this.width, this.height)
    ctx.save()
    ctx.translate(this.offset.x, this.offset.y)
    ctx.scale(this.scale, this.scale)

    const selected = this.nodeById.get(this.payload.selected_id)
    const active = this.hovered || selected
    const connected = new Set()
    if (active) {
      this.edges.forEach(edge => {
        if (edge.source === active) connected.add(edge.target)
        if (edge.target === active) connected.add(edge.source)
      })
    }

    ctx.lineWidth = 0.7 / this.scale
    this.edges.forEach(edge => {
      const emphasized = active && (edge.source === active || edge.target === active)
      ctx.strokeStyle = emphasized ? colors.activeEdge : colors.edge
      ctx.globalAlpha = active && !emphasized ? 0.25 : 1
      ctx.beginPath()
      ctx.moveTo(edge.source.x, edge.source.y)
      ctx.lineTo(edge.target.x, edge.target.y)
      ctx.stroke()
    })
    ctx.globalAlpha = 1

    this.nodes.forEach(node => {
      const isSelected = node === selected
      const isHovered = node === this.hovered
      const isConnected = connected.has(node)
      ctx.globalAlpha = active && !isSelected && !isHovered && !isConnected && node !== active ? 0.36 : 1
      ctx.fillStyle = isSelected || isHovered ? colors.selected : isConnected ? colors.connected : colors.muted
      const radius = isSelected ? Math.max(10, node.radius) : isHovered ? node.radius + 2 : node.radius
      ctx.beginPath()
      if (node.language === "it") {
        ctx.rect(node.x - radius, node.y - radius, radius * 2, radius * 2)
      } else {
        ctx.arc(node.x, node.y, radius, 0, Math.PI * 2)
      }
      ctx.fill()
      if (isSelected) {
        ctx.strokeStyle = colors.surface
        ctx.lineWidth = 3 / this.scale
        ctx.stroke()
      }
    })
    ctx.restore()
    ctx.globalAlpha = 1

    this.drawLabels(colors, active, connected)
  },

  drawLabels(colors, active, connected) {
    const ctx = this.ctx
    const occupied = []
    const showAll = this.nodes.length <= 32 || this.scale > 1.25
    const candidates = [...this.nodes].sort((a, b) => {
      const score = node => (node === active ? 100000 : node === this.nodeById.get(this.payload.selected_id) ? 90000 : connected.has(node) ? 50000 + node.degree : node.degree)
      return score(b) - score(a)
    })

    candidates.forEach(node => {
      if (!showAll && node !== active && node !== this.nodeById.get(this.payload.selected_id) && !connected.has(node) && (node.degree < 18 || this.scale < 0.52)) return
      const point = this.toScreen(node)
      if (point.x < -80 || point.x > this.width + 80 || point.y < -30 || point.y > this.height + 30) return
      const fontSize = node === active ? 13 : 11.5
      ctx.font = `${node === active ? 600 : 500} ${fontSize}px "DM Sans", system-ui, sans-serif`
      const title = node.title.length > 34 ? `${node.title.slice(0, 33)}…` : node.title
      const width = ctx.measureText(title).width
      const box = {
        x: point.x - width / 2 - 4,
        y: point.y + node.radius * this.scale + 5,
        width: width + 8,
        height: fontSize + 7
      }
      if (occupied.some(other => box.x < other.x + other.width && box.x + box.width > other.x && box.y < other.y + other.height && box.y + box.height > other.y)) return
      occupied.push(box)
      ctx.fillStyle = colors.surface
      ctx.globalAlpha = 0.9
      ctx.fillRect(box.x, box.y, box.width, box.height)
      ctx.globalAlpha = 1
      ctx.fillStyle = node === active ? colors.selected : colors.labelMuted
      ctx.textAlign = "center"
      ctx.textBaseline = "top"
      ctx.fillText(title, point.x, box.y + 3)
    })
  },

  eventPoint(event) {
    const rect = this.canvas.getBoundingClientRect()
    return {x: event.clientX - rect.left, y: event.clientY - rect.top}
  },

  toWorld(point) {
    return {x: (point.x - this.offset.x) / this.scale, y: (point.y - this.offset.y) / this.scale}
  },

  toScreen(point) {
    return {x: point.x * this.scale + this.offset.x, y: point.y * this.scale + this.offset.y}
  },

  nodeAt(point) {
    const world = this.toWorld(point)
    let nearest = null
    let nearestDistance = Infinity
    this.nodes.forEach(node => {
      const distance = Math.hypot(world.x - node.x, world.y - node.y)
      const hitRadius = Math.max(10 / this.scale, node.radius + 3 / this.scale)
      if (distance <= hitRadius && distance < nearestDistance) {
        nearest = node
        nearestDistance = distance
      }
    })
    return nearest
  },

  pointerDown(event) {
    this.canvas.setPointerCapture(event.pointerId)
    const point = this.eventPoint(event)
    const node = this.nodeAt(point)
    this.pointers.set(event.pointerId, point)
    this.drag = {id: event.pointerId, start: point, last: point, node, moved: false}
  },

  pointerMove(event) {
    const point = this.eventPoint(event)
    this.pointers.set(event.pointerId, point)
    if (this.drag && this.drag.id === event.pointerId) {
      const dx = point.x - this.drag.last.x
      const dy = point.y - this.drag.last.y
      if (Math.hypot(point.x - this.drag.start.x, point.y - this.drag.start.y) > 4) this.drag.moved = true
      if (this.drag.node) {
        this.drag.node.x += dx / this.scale
        this.drag.node.y += dy / this.scale
      } else {
        this.offset.x += dx
        this.offset.y += dy
      }
      this.drag.last = point
      this.draw()
    } else {
      this.hovered = this.nodeAt(point)
      this.canvas.style.cursor = this.hovered ? "pointer" : "grab"
      this.canvas.title = this.hovered?.title || ""
      this.draw()
    }
  },

  pointerUp(event) {
    if (!this.drag || this.drag.id !== event.pointerId) return
    if (this.drag.node && !this.drag.moved) {
      this.pushEvent("select_node", {id: this.drag.node.id})
    } else if (!this.drag.node && !this.drag.moved) {
      this.pushEvent("clear_selection", {})
    }
    this.pointers.delete(event.pointerId)
    this.drag = null
  },

  keyDown(event) {
    const moves = {ArrowLeft: [30, 0], ArrowRight: [-30, 0], ArrowUp: [0, 30], ArrowDown: [0, -30]}
    if (moves[event.key]) {
      event.preventDefault()
      const [x, y] = moves[event.key]
      this.offset.x += x
      this.offset.y += y
      this.draw()
    }
    if (["+", "="].includes(event.key)) {
      event.preventDefault()
      this.zoomBy(1.2)
      this.draw()
    }
    if (event.key === "-") {
      event.preventDefault()
      this.zoomBy(0.8)
      this.draw()
    }
    if (event.key === "0") {
      event.preventDefault()
      this.fit()
      this.draw()
    }
  }
}

export default MathKnowledgeGraph
