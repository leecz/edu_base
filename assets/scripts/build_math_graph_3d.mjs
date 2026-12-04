import {readFileSync} from "node:fs"
import {
  forceCollide,
  forceLink,
  forceManyBody,
  forceSimulation,
  forceX,
  forceY,
  forceZ
} from "d3-force-3d"

const graph = JSON.parse(readFileSync(process.argv[2], "utf8"))

function randomSource(seed) {
  return () => {
    seed |= 0
    seed = seed + 0x6d2b79f5 | 0
    let value = Math.imul(seed ^ seed >>> 15, 1 | seed)
    value = value + Math.imul(value ^ value >>> 7, 61 | value) ^ value
    return ((value ^ value >>> 14) >>> 0) / 4294967296
  }
}

const random = randomSource(27027)
const nodes = graph.nodes.map(node => ({...node}))
const degreeById = new Map(nodes.filter(node => !node.id.startsWith("it--")).map(node => [node.id, node.degree || 0]))
const baseLevels = {
  "introduction": 0,
  "pages": 0,
  "numbers": 0,
  "sets": 6,
  "logic": 10,
  "polynomials": 14,
  "powers-radicals-logarithms": 18,
  "trigonometry": 20,
  "equations": 24,
  "inequalities": 28,
  "lines-planes-conic-sections": 32,
  "functions": 36,
  "vectors-and-matrices": 42,
  "linear-systems": 46,
  "complex-numbers": 50,
  "algebraic-structures": 58,
  "limits": 64,
  "sequences": 68,
  "series": 74,
  "probability-and-statistics": 78,
  "derivatives": 84,
  "differential-calculus-theorems": 90,
  "integrals": 96,
  "kinematics": 102,
  "differential-equations": 110,
  "various": 60,
  "category": 58
}

const maxDegreeByCategory = new Map()
nodes.forEach(node => {
  const degree = node.id.startsWith("it--") ? degreeById.get(node.id.slice(4)) || 0 : node.degree || 0
  node.effectiveDegree = degree
  maxDegreeByCategory.set(node.category, Math.max(maxDegreeByCategory.get(node.category) || 0, degree))
})

nodes.forEach(node => {
  const maxDegree = maxDegreeByCategory.get(node.category) || 1
  const centrality = 1 - node.effectiveDegree / maxDegree
  node.difficulty = (baseLevels[node.category] ?? 55) + centrality * 22
})

nodes.sort((a, b) => a.difficulty - b.difficulty || a.id.localeCompare(b.id))
nodes.forEach((node, index) => {
  const progress = index / Math.max(1, nodes.length - 1)
  const angle = progress * Math.PI * 10 + (index % 2) * Math.PI + (random() - 0.5) * 0.12
  const radius = 22 + progress * 112 + random() * 6
  node.targetX = Math.cos(angle) * radius
  node.targetY = -155 + progress * 310
  node.targetZ = Math.sin(angle) * radius
  node.x = node.targetX + (random() - 0.5) * 3
  node.y = node.targetY + (random() - 0.5) * 2
  node.z = node.targetZ + (random() - 0.5) * 3
})

const links = graph.edges.map(edge => ({source: edge.source, target: edge.target}))
const simulation = forceSimulation(nodes, 3)
  .numDimensions(3)
  .randomSource(random)
  .force("link", forceLink(links).id(node => node.id).distance(32).strength(0.006))
  .force("charge", forceManyBody().strength(-3).distanceMax(90))
  .force("collide", forceCollide(node => 4.2 + Math.sqrt(node.effectiveDegree) * 0.25).iterations(2))
  .force("spiralX", forceX(node => node.targetX).strength(0.34))
  .force("spiralY", forceY(node => node.targetY).strength(0.72))
  .force("spiralZ", forceZ(node => node.targetZ).strength(0.34))
  .alpha(1)
  .alphaDecay(0.032)
  .velocityDecay(0.42)
  .stop()

for (let tick = 0; tick < 320; tick += 1) simulation.tick()

const layout = nodes.map(node => ({
  id: node.id,
  x: Number(node.x.toFixed(3)),
  y: Number(node.y.toFixed(3)),
  z: Number(node.z.toFixed(3)),
  difficulty: Number(node.difficulty.toFixed(2))
}))

process.stdout.write(JSON.stringify({version: 2, algorithm: "d3-force-3d-double-helix", nodes: layout}))
