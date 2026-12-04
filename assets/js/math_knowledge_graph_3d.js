import * as THREE from "three"
import {OrbitControls} from "three/examples/jsm/controls/OrbitControls.js"
import {
  edgeFragmentShader,
  edgeVertexShader,
  haloFragmentShader,
  haloVertexShader,
  nodeFragmentShader,
  nodeVertexShader,
  starFragmentShader,
  starVertexShader
} from "./math_graph_3d_shaders"

const MathKnowledgeGraph3D = {
  mounted() {
    this.payload = JSON.parse(this.el.dataset.graph)
    this.reducedMotion = matchMedia("(prefers-reduced-motion: reduce)")
    this.scene = new THREE.Scene()
    this.createGalaxy()
    this.camera = new THREE.PerspectiveCamera(42, 1, 0.1, 2000)
    this.renderer = new THREE.WebGLRenderer({antialias: true, alpha: false, powerPreference: "high-performance"})
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.75))
    this.renderer.outputColorSpace = THREE.SRGBColorSpace
    this.renderer.domElement.className = "absolute inset-0 h-full w-full touch-none outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-[#1b6c80]"
    this.renderer.domElement.tabIndex = 0
    this.renderer.domElement.setAttribute("role", "application")
    this.renderer.domElement.setAttribute("aria-label", "三维数学知识图谱。拖动旋转，滚轮缩放，点击节点查看详情；也可使用右侧关联列表进行键盘导航。")
    this.el.querySelector("p")?.remove()
    this.el.prepend(this.renderer.domElement)

    this.label = document.createElement("div")
    this.label.className = "math-graph-3d-label hidden"
    this.label.setAttribute("aria-hidden", "true")
    this.el.appendChild(this.label)

    this.legend = document.createElement("div")
    this.legend.className = "math-graph-legend"
    this.el.appendChild(this.legend)

    this.controls = new OrbitControls(this.camera, this.renderer.domElement)
    this.controls.enableDamping = true
    this.controls.dampingFactor = 0.075
    this.controls.rotateSpeed = 0.62
    this.controls.panSpeed = 0.65
    this.controls.zoomSpeed = 0.8
    this.controls.minDistance = 18
    this.controls.maxDistance = 720

    this.resizeObserver = new ResizeObserver(() => this.resize())
    this.resizeObserver.observe(this.el)
    this.themeObserver = new MutationObserver(() => this.updateTheme())
    this.themeObserver.observe(document.documentElement, {attributes: true, attributeFilter: ["data-theme"]})

    this.onPointerMove = event => this.pointerMove(event)
    this.onPointerDown = event => {
      this.pointerStart = {x: event.clientX, y: event.clientY}
    }
    this.onPointerUp = event => this.pointerUp(event)
    this.onPointerLeave = () => {
      this.hoveredId = null
      this.applyStates()
    }
    this.onKeyDown = event => this.keyDown(event)
    this.renderer.domElement.addEventListener("pointermove", this.onPointerMove)
    this.renderer.domElement.addEventListener("pointerdown", this.onPointerDown)
    this.renderer.domElement.addEventListener("pointerup", this.onPointerUp)
    this.renderer.domElement.addEventListener("pointerleave", this.onPointerLeave)
    this.renderer.domElement.addEventListener("keydown", this.onKeyDown)

    this.el.querySelectorAll("[data-graph-action]").forEach(button => {
      button.addEventListener("click", () => {
        const action = button.dataset.graphAction
        if (action === "fit") this.fit()
        if (action === "zoom-in") this.zoomBy(0.8)
        if (action === "zoom-out") this.zoomBy(1.25)
      })
    })

    this.handleEvent("graph:update", payload => this.updatePayload(payload))
    this.updateTheme()
    this.resize()
    this.updatePayload(this.payload)
    this.renderer.setAnimationLoop(time => this.render(time))
  },

  destroyed() {
    this.renderer?.setAnimationLoop(null)
    this.resizeObserver?.disconnect()
    this.themeObserver?.disconnect()
    this.controls?.dispose()
    this.disposeGraph()
    this.starfield?.geometry.dispose()
    this.starfield?.material.dispose()
    this.scene.background?.dispose()
    this.renderer?.dispose()
  },

  createGalaxy() {
    const canvas = document.createElement("canvas")
    canvas.width = 1024
    canvas.height = 1024
    const context = canvas.getContext("2d")
    let seed = 27027
    const random = () => {
      seed = Math.imul(1664525, seed) + 1013904223 | 0
      return (seed >>> 0) / 4294967296
    }

    context.fillStyle = "#02030c"
    context.fillRect(0, 0, 1024, 1024)
    context.save()
    context.translate(512, 512)
    context.rotate(-0.48)
    const band = context.createLinearGradient(0, -280, 0, 280)
    band.addColorStop(0, "rgba(2,3,12,0)")
    band.addColorStop(0.3, "rgba(30,64,125,0.12)")
    band.addColorStop(0.5, "rgba(82,68,140,0.2)")
    band.addColorStop(0.7, "rgba(21,85,110,0.11)")
    band.addColorStop(1, "rgba(2,3,12,0)")
    context.fillStyle = band
    context.fillRect(-900, -280, 1800, 560)

    context.globalCompositeOperation = "screen"
    for (let index = 0; index < 30; index += 1) {
      const x = (random() - 0.5) * 1400
      const y = (random() - 0.5) * 240
      const radius = 70 + random() * 180
      const cloud = context.createRadialGradient(x, y, 0, x, y, radius)
      const blue = index % 3 !== 0
      cloud.addColorStop(0, blue ? "rgba(35,83,145,0.07)" : "rgba(112,69,145,0.06)")
      cloud.addColorStop(1, "rgba(2,3,12,0)")
      context.fillStyle = cloud
      context.fillRect(x - radius, y - radius, radius * 2, radius * 2)
    }
    context.restore()

    for (let index = 0; index < 900; index += 1) {
      const x = random() * 1024
      const y = random() * 1024
      const radius = 0.25 + Math.pow(random(), 3) * 1.25
      const alpha = 0.18 + random() * 0.65
      context.fillStyle = `rgba(218,232,255,${alpha})`
      context.beginPath()
      context.arc(x, y, radius, 0, Math.PI * 2)
      context.fill()
    }

    const texture = new THREE.CanvasTexture(canvas)
    texture.colorSpace = THREE.SRGBColorSpace
    this.scene.background = texture

    const count = 420
    const positions = new Float32Array(count * 3)
    const sizes = new Float32Array(count)
    const phases = new Float32Array(count)
    for (let index = 0; index < count; index += 1) {
      const angle = random() * Math.PI * 2
      const cosine = random() * 2 - 1
      const sine = Math.sqrt(1 - cosine * cosine)
      const radius = 360 + random() * 210
      positions.set([
        Math.cos(angle) * sine * radius,
        cosine * radius,
        Math.sin(angle) * sine * radius
      ], index * 3)
      sizes[index] = 1.2 + random() * 2.4
      phases[index] = random() * Math.PI * 2
    }
    const geometry = new THREE.BufferGeometry()
    geometry.setAttribute("position", new THREE.BufferAttribute(positions, 3))
    geometry.setAttribute("aSize", new THREE.BufferAttribute(sizes, 1))
    geometry.setAttribute("aPhase", new THREE.BufferAttribute(phases, 1))
    const material = new THREE.ShaderMaterial({
      vertexShader: starVertexShader,
      fragmentShader: starFragmentShader,
      uniforms: {
        uTime: {value: 0},
        uMotion: {value: this.motionValue()},
        uPixelRatio: {value: Math.min(window.devicePixelRatio || 1, 1.75)}
      },
      transparent: true,
      depthWrite: false,
      blending: THREE.AdditiveBlending
    })
    this.starfield = new THREE.Points(geometry, material)
    this.starfield.frustumCulled = false
    this.scene.add(this.starfield)
  },

  updatePayload(payload) {
    const signature = JSON.stringify([payload.nodes.map(node => [node.id, node.x, node.y, node.z]), payload.edges])
    const changed = this.signature !== signature
    this.payload = payload
    this.selectedId = payload.selected_id
    if (changed) {
      this.signature = signature
      this.buildGraph()
      this.fit()
    } else {
      this.applyStates()
    }
  },

  buildGraph() {
    this.disposeGraph()
    this.nodes = this.payload.nodes
    this.edges = this.payload.edges
    this.nodeById = new Map(this.nodes.map((node, index) => [node.id, {...node, index}]))
    this.hoveredId = null
    this.highlightedCategory = null
    const empty = this.el.querySelector("#graph-empty")
    if (empty) empty.style.display = this.nodes.length ? "none" : "grid"
    this.buildLegend()
    if (!this.nodes.length) return

    this.graphGroup = new THREE.Group()
    this.scene.add(this.graphGroup)
    const count = this.nodes.length
    const geometry = new THREE.SphereGeometry(1, 20, 14)
    this.phases = new Float32Array(count)
    this.states = new Float32Array(count)
    this.colors = new Float32Array(count * 3)
    geometry.setAttribute("aPhase", new THREE.InstancedBufferAttribute(this.phases, 1))
    geometry.setAttribute("aState", new THREE.InstancedBufferAttribute(this.states, 1))
    geometry.setAttribute("aColor", new THREE.InstancedBufferAttribute(this.colors, 3))

    this.nodeMaterial = new THREE.ShaderMaterial({
      vertexShader: nodeVertexShader,
      fragmentShader: nodeFragmentShader,
      uniforms: {uTime: {value: 0}, uMotion: {value: this.motionValue()}}
    })
    this.haloMaterial = new THREE.ShaderMaterial({
      vertexShader: haloVertexShader,
      fragmentShader: haloFragmentShader,
      uniforms: {uTime: {value: 0}, uMotion: {value: this.motionValue()}},
      transparent: true,
      depthWrite: false,
      side: THREE.BackSide,
      blending: THREE.AdditiveBlending
    })
    this.nodeMesh = new THREE.InstancedMesh(geometry, this.nodeMaterial, count)
    this.haloMesh = new THREE.InstancedMesh(geometry, this.haloMaterial, count)
    this.nodeMesh.frustumCulled = false
    this.haloMesh.frustumCulled = false
    this.graphGroup.add(this.nodeMesh, this.haloMesh)

    const matrix = new THREE.Matrix4()
    this.nodes.forEach((node, index) => {
      this.phases[index] = index * 0.61803398875 % 1 * Math.PI * 2
      const radius = Math.min(5.4, 2.3 + Math.sqrt(node.degree || 0) * 0.27)
      matrix.makeScale(radius, radius, radius)
      matrix.setPosition(node.x, node.y, node.z)
      this.nodeMesh.setMatrixAt(index, matrix)
      this.haloMesh.setMatrixAt(index, matrix)
    })
    this.nodeMesh.instanceMatrix.needsUpdate = true
    this.haloMesh.instanceMatrix.needsUpdate = true

    const positions = new Float32Array(this.edges.length * 6)
    const active = new Float32Array(this.edges.length * 2)
    const progress = new Float32Array(this.edges.length * 2)
    const edgeColors = new Float32Array(this.edges.length * 6)
    this.edges.forEach((edge, index) => {
      const source = this.nodeById.get(edge.source)
      const target = this.nodeById.get(edge.target)
      if (!source || !target) return
      positions.set([source.x, source.y, source.z, target.x, target.y, target.z], index * 6)
      progress[index * 2 + 1] = 1
      const color = this.categoryColor(source.category, 0.54)
      edgeColors.set([color.r, color.g, color.b, color.r, color.g, color.b], index * 6)
    })
    const edgeGeometry = new THREE.BufferGeometry()
    edgeGeometry.setAttribute("position", new THREE.BufferAttribute(positions, 3))
    edgeGeometry.setAttribute("aActive", new THREE.BufferAttribute(active, 1))
    edgeGeometry.setAttribute("aProgress", new THREE.BufferAttribute(progress, 1))
    edgeGeometry.setAttribute("aColor", new THREE.BufferAttribute(edgeColors, 3))
    this.edgeMaterial = new THREE.ShaderMaterial({
      vertexShader: edgeVertexShader,
      fragmentShader: edgeFragmentShader,
      uniforms: {
        uTime: {value: 0},
        uMotion: {value: this.motionValue()},
        uHasSelection: {value: 0},
        uActiveColor: {value: new THREE.Color("#c2d1d8")}
      },
      transparent: true,
      depthWrite: false,
      depthTest: false,
      blending: THREE.NormalBlending
    })
    this.edgeLines = new THREE.LineSegments(edgeGeometry, this.edgeMaterial)
    this.edgeLines.frustumCulled = false
    this.graphGroup.add(this.edgeLines)
    this.applyStates()
  },

  disposeGraph() {
    if (!this.graphGroup) return
    this.scene.remove(this.graphGroup)
    const geometries = new Set()
    const materials = new Set()
    this.graphGroup.traverse(object => {
      if (object.geometry) geometries.add(object.geometry)
      if (object.material) materials.add(object.material)
    })
    geometries.forEach(geometry => geometry.dispose())
    materials.forEach(material => material.dispose())
    this.graphGroup = null
    this.nodeMesh = null
    this.haloMesh = null
    this.edgeLines = null
  },

  buildLegend() {
    if (!this.legend) return
    this.legend.replaceChildren()
    const title = document.createElement("span")
    title.className = "math-graph-legend-title"
    title.textContent = "领域"
    this.legend.appendChild(title)

    const categories = []
    const seen = new Set()
    this.nodes.forEach(node => {
      if (!seen.has(node.category)) {
        seen.add(node.category)
        categories.push({id: node.category, label: node.category_label})
      }
    })
    categories.sort((a, b) => a.label.localeCompare(b.label, "zh-CN"))

    categories.forEach(category => {
      const button = document.createElement("button")
      button.type = "button"
      button.className = "math-graph-legend-item"
      button.dataset.category = category.id
      button.setAttribute("aria-label", `高亮${category.label}领域`)
      button.setAttribute("aria-pressed", "false")
      button.title = `高亮${category.label}领域的全部节点`
      button.style.setProperty("--legend-color", this.categoryColor(category.id).getStyle())
      const dot = document.createElement("span")
      dot.className = "math-graph-legend-dot"
      const text = document.createElement("span")
      text.textContent = category.label
      button.append(dot, text)
      button.addEventListener("click", () => {
        this.highlightedCategory = this.highlightedCategory === category.id ? null : category.id
        this.updateLegend()
        this.applyStates()
      })
      this.legend.appendChild(button)
    })
  },

  updateLegend() {
    this.legend?.querySelectorAll("[data-category]").forEach(button => {
      const active = button.dataset.category === this.highlightedCategory
      button.classList.toggle("is-active", active)
      button.setAttribute("aria-pressed", String(active))
    })
    if (this.highlightedCategory) {
      this.el.dataset.highlightedCategory = this.highlightedCategory
    } else {
      delete this.el.dataset.highlightedCategory
    }
  },

  categoryColor(category, lightness = 0.6) {
    let hash = 2166136261
    for (let index = 0; index < category.length; index += 1) {
      hash = Math.imul(hash ^ category.charCodeAt(index), 16777619)
    }
    return new THREE.Color().setHSL((hash >>> 0) / 4294967296, 0.32, lightness)
  },

  applyStates() {
    if (!this.nodeMesh || !this.nodes?.length) return
    const activeId = this.hoveredId || this.selectedId
    const connected = new Set()
    if (activeId) {
      this.edges.forEach(edge => {
        if (edge.source === activeId) connected.add(edge.target)
        if (edge.target === activeId) connected.add(edge.source)
      })
    }

    const active = new THREE.Color("#e4ebee")
    this.nodes.forEach((node, index) => {
      let state
      if (node.id === this.selectedId) {
        state = 3
      } else if (node.id === this.hoveredId) {
        state = 2
      } else if (this.highlightedCategory) {
        state = node.category === this.highlightedCategory || connected.has(node.id) ? 1 : -1
      } else {
        state = connected.has(node.id) ? 1 : 0
      }
      this.states[index] = state
      const lightness = state < 0 ? 0.22 : state === 1 ? 0.68 : 0.6
      const color = state >= 2 ? active : this.categoryColor(node.category, lightness)
      this.colors[index * 3] = color.r
      this.colors[index * 3 + 1] = color.g
      this.colors[index * 3 + 2] = color.b
    })
    this.nodeMesh.geometry.attributes.aState.needsUpdate = true
    this.nodeMesh.geometry.attributes.aColor.needsUpdate = true

    const edgeActive = this.edgeLines?.geometry.attributes.aActive
    if (edgeActive) {
      this.edges.forEach((edge, index) => {
        const source = this.nodeById.get(edge.source)
        const target = this.nodeById.get(edge.target)
        const nodeActive = activeId && (edge.source === activeId || edge.target === activeId)
        const categoryActive = this.highlightedCategory &&
          (source.category === this.highlightedCategory || target.category === this.highlightedCategory)
        const value = nodeActive || categoryActive ? 1 : 0
        edgeActive.array[index * 2] = value
        edgeActive.array[index * 2 + 1] = value
      })
      edgeActive.needsUpdate = true
      this.edgeMaterial.uniforms.uHasSelection.value = activeId || this.highlightedCategory ? 1 : 0
    }
    this.updateLabel()
  },

  updateTheme() {
    if (this.edgeMaterial) {
      this.edgeMaterial.uniforms.uActiveColor.value = new THREE.Color("#c2d1d8")
    }
    this.applyStates()
  },

  resize() {
    const width = Math.max(1, this.el.clientWidth)
    const height = Math.max(1, this.el.clientHeight)
    this.camera.aspect = width / height
    this.camera.updateProjectionMatrix()
    this.renderer.setSize(width, height, false)
  },

  fit() {
    if (!this.nodes?.length) return
    const points = this.nodes.map(node => new THREE.Vector3(node.x, node.y, node.z))
    const box = new THREE.Box3().setFromPoints(points)
    const center = box.getCenter(new THREE.Vector3())
    const sphere = box.getBoundingSphere(new THREE.Sphere())
    const distance = Math.max(90, sphere.radius / Math.tan(THREE.MathUtils.degToRad(this.camera.fov * 0.5)) * 1.16)
    const direction = new THREE.Vector3(0.9, 0.22, 1).normalize()
    this.camera.position.copy(center).addScaledVector(direction, distance)
    this.camera.near = Math.max(0.1, distance / 1000)
    this.camera.far = Math.max(1200, distance * 8)
    this.camera.updateProjectionMatrix()
    this.controls.target.copy(center)
    this.controls.update()
  },

  zoomBy(factor) {
    const offset = this.camera.position.clone().sub(this.controls.target)
    const distance = THREE.MathUtils.clamp(offset.length() * factor, this.controls.minDistance, this.controls.maxDistance)
    offset.setLength(distance)
    this.camera.position.copy(this.controls.target).add(offset)
    this.controls.update()
  },

  pick(event) {
    if (!this.nodeMesh) return null
    const rect = this.renderer.domElement.getBoundingClientRect()
    const pointer = new THREE.Vector2(
      (event.clientX - rect.left) / rect.width * 2 - 1,
      -(event.clientY - rect.top) / rect.height * 2 + 1
    )
    const raycaster = new THREE.Raycaster()
    raycaster.setFromCamera(pointer, this.camera)
    const hit = raycaster.intersectObject(this.nodeMesh, false)[0]
    return hit ? this.nodes[hit.instanceId] : null
  },

  pointerMove(event) {
    if (this.pointerStart) return
    const node = this.pick(event)
    const nextId = node?.id || null
    if (nextId !== this.hoveredId) {
      this.hoveredId = nextId
      this.renderer.domElement.style.cursor = node ? "pointer" : "grab"
      this.renderer.domElement.title = node?.title || ""
      this.applyStates()
    }
  },

  pointerUp(event) {
    if (!this.pointerStart) return
    const distance = Math.hypot(event.clientX - this.pointerStart.x, event.clientY - this.pointerStart.y)
    this.pointerStart = null
    if (distance <= 5) {
      const node = this.pick(event)
      if (node) {
        this.pushEvent("select_node", {id: node.id})
      } else {
        this.selectedId = null
        this.applyStates()
        this.pushEvent("clear_selection", {})
      }
    }
  },

  keyDown(event) {
    if (["+", "="].includes(event.key)) {
      event.preventDefault()
      this.zoomBy(0.82)
    }
    if (event.key === "-") {
      event.preventDefault()
      this.zoomBy(1.22)
    }
    if (event.key === "0") {
      event.preventDefault()
      this.fit()
    }
  },

  updateLabel() {
    if (!this.label) return
    const id = this.hoveredId || this.selectedId
    const node = id && this.nodeById?.get(id)
    if (!node) {
      this.label.classList.add("hidden")
      return
    }
    const point = new THREE.Vector3(node.x, node.y, node.z).project(this.camera)
    if (point.z < -1 || point.z > 1) {
      this.label.classList.add("hidden")
      return
    }
    this.label.textContent = `${node.title} · ${node.category_label}`
    this.label.style.left = `${(point.x + 1) / 2 * this.el.clientWidth}px`
    this.label.style.top = `${(-point.y + 1) / 2 * this.el.clientHeight}px`
    this.label.classList.remove("hidden")
  },

  motionValue() {
    return this.reducedMotion.matches ? 0 : 1
  },

  render(time) {
    if (document.hidden) return
    const seconds = time / 1000
    const motion = this.motionValue()
    if (this.nodeMaterial) {
      this.nodeMaterial.uniforms.uTime.value = seconds
      this.nodeMaterial.uniforms.uMotion.value = motion
      this.haloMaterial.uniforms.uTime.value = seconds
      this.haloMaterial.uniforms.uMotion.value = motion
      this.edgeMaterial.uniforms.uTime.value = seconds
      this.edgeMaterial.uniforms.uMotion.value = motion
    }
    if (this.starfield) {
      this.starfield.material.uniforms.uTime.value = seconds
      this.starfield.material.uniforms.uMotion.value = motion
    }
    this.controls.update()
    this.updateLabel()
    this.renderer.render(this.scene, this.camera)
  }
}

export default MathKnowledgeGraph3D
