export const nodeVertexShader = `
  attribute vec3 aColor;
  attribute float aPhase;
  attribute float aState;
  uniform float uTime;
  uniform float uMotion;
  varying vec3 vColor;
  varying vec3 vNormal;
  varying vec3 vWorldPosition;
  varying float vState;
  varying float vPulse;

  void main() {
    float selected = step(2.5, aState);
    float dimmed = step(aState, -0.5);
    float breath = sin(uTime * 1.35 + aPhase) * 0.055 * uMotion;
    float pulse = sin(uTime * 3.2 + aPhase) * selected * uMotion;
    vec3 transformed = position * (1.0 + breath + pulse * 0.11 - dimmed * 0.28);
    vec4 worldPosition = instanceMatrix * vec4(transformed, 1.0);
    vColor = aColor;
    vState = aState;
    vPulse = pulse;
    vNormal = normalize(mat3(modelMatrix) * mat3(instanceMatrix) * normal);
    vWorldPosition = (modelMatrix * worldPosition).xyz;
    gl_Position = projectionMatrix * viewMatrix * modelMatrix * worldPosition;
  }
`

export const nodeFragmentShader = `
  varying vec3 vColor;
  varying vec3 vNormal;
  varying vec3 vWorldPosition;
  varying float vState;
  varying float vPulse;

  void main() {
    vec3 normal = normalize(vNormal);
    vec3 viewDirection = normalize(cameraPosition - vWorldPosition);
    vec3 lightDirection = normalize(vec3(0.4, 0.75, 1.0));
    float diffuse = max(dot(normal, lightDirection), 0.0);
    float fresnel = pow(1.0 - max(dot(normal, viewDirection), 0.0), 2.2);
    float selected = step(2.5, vState);
    float hovered = step(1.5, vState) * (1.0 - selected);
    vec3 color = vColor * (0.82 + diffuse * 0.34);
    color += vColor * fresnel * (0.75 + hovered * 0.55 + selected * 0.75);
    color += vColor * selected * (0.2 + vPulse * 0.18);
    gl_FragColor = vec4(color, 1.0);
  }
`

export const haloVertexShader = `
  attribute vec3 aColor;
  attribute float aPhase;
  attribute float aState;
  uniform float uTime;
  uniform float uMotion;
  varying vec3 vColor;
  varying vec3 vNormal;
  varying vec3 vWorldPosition;
  varying float vState;
  varying float vPulse;

  void main() {
    float selected = step(2.5, aState);
    float pulse = (sin(uTime * 2.7 + aPhase) * 0.5 + 0.5) * uMotion;
    float scale = 1.7 + selected * (0.22 + pulse * 0.38);
    vec4 worldPosition = instanceMatrix * vec4(position * scale, 1.0);
    vColor = aColor;
    vState = aState;
    vPulse = pulse;
    vNormal = normalize(mat3(modelMatrix) * mat3(instanceMatrix) * normal);
    vWorldPosition = (modelMatrix * worldPosition).xyz;
    gl_Position = projectionMatrix * viewMatrix * modelMatrix * worldPosition;
  }
`

export const haloFragmentShader = `
  uniform float uMotion;
  varying vec3 vColor;
  varying vec3 vNormal;
  varying vec3 vWorldPosition;
  varying float vState;
  varying float vPulse;

  void main() {
    vec3 normal = normalize(vNormal);
    vec3 viewDirection = normalize(cameraPosition - vWorldPosition);
    float fresnel = pow(1.0 - abs(dot(normal, viewDirection)), 2.5);
    float selected = step(2.5, vState);
    float hovered = step(1.5, vState) * (1.0 - selected);
    float alpha = fresnel * (0.11 + hovered * 0.2 + selected * (0.3 + vPulse * 0.18 * uMotion));
    gl_FragColor = vec4(vColor, alpha);
  }
`

export const edgeVertexShader = `
  attribute vec3 aColor;
  attribute float aActive;
  attribute float aProgress;
  varying vec3 vEdgeColor;
  varying float vActive;
  varying float vProgress;

  void main() {
    vEdgeColor = aColor;
    vActive = aActive;
    vProgress = aProgress;
    gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
  }
`

export const edgeFragmentShader = `
  uniform float uTime;
  uniform float uMotion;
  uniform float uHasSelection;
  uniform vec3 uActiveColor;
  varying vec3 vEdgeColor;
  varying float vActive;
  varying float vProgress;

  void main() {
    float head = fract(uTime * 0.24);
    float distanceToHead = abs(vProgress - head);
    distanceToHead = min(distanceToHead, 1.0 - distanceToHead);
    float flow = smoothstep(0.14, 0.0, distanceToHead) * uMotion;
    float baseAlpha = mix(0.18, 0.05, uHasSelection * (1.0 - vActive));
    float alpha = mix(baseAlpha, 0.78 + flow * 0.2, vActive);
    vec3 color = mix(vEdgeColor, uActiveColor * (1.0 + flow * 0.65), vActive);
    gl_FragColor = vec4(color, alpha);
  }
`

export const starVertexShader = `
  attribute float aSize;
  attribute float aPhase;
  uniform float uTime;
  uniform float uMotion;
  uniform float uPixelRatio;
  varying float vAlpha;

  void main() {
    vec4 viewPosition = modelViewMatrix * vec4(position, 1.0);
    float twinkle = 0.72 + sin(uTime * 0.8 + aPhase) * 0.28 * uMotion;
    vAlpha = twinkle;
    gl_PointSize = clamp(aSize * uPixelRatio * (260.0 / max(1.0, -viewPosition.z)), 0.8, 4.0);
    gl_Position = projectionMatrix * viewPosition;
  }
`

export const starFragmentShader = `
  varying float vAlpha;

  void main() {
    float distanceToCenter = length(gl_PointCoord - vec2(0.5));
    float alpha = smoothstep(0.5, 0.0, distanceToCenter) * vAlpha * 0.65;
    gl_FragColor = vec4(0.82, 0.9, 1.0, alpha);
  }
`
