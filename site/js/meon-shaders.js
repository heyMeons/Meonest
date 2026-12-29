(() => {
  'use strict';

  /* ========================================================================
     MeonShaders — Native Metal-to-WebGL2 GPU Shader Port (Zero Dependencies)
     Faithful GLSL ES 3.00 port of:
       1. CodexActivityStateSmokeShader.txt (all 8 task progress shaders)
       2. CodexActivityRippleGlowShader.txt + MeonActivityOrbView.swift (orb)
     Engineered with a single shared offscreen WebGL2 context (+ WebGL1 &
     Canvas2D fallbacks) so arbitrary mounted canvases consume strictly 1 GPU
     context with zero context-loss risk and 0% idle overhead offscreen.
     ======================================================================== */

  const STYLES = Object.freeze([
    Object.freeze({ id: 0, key: 'smoke', label: '状态烟雾' }),
    Object.freeze({ id: 1, key: 'diamond', label: '晶钻前沿' }),
    Object.freeze({ id: 2, key: 'quantum', label: '量子噪点' }),
    Object.freeze({ id: 3, key: 'slosh', label: '液态涌浪' }),
    Object.freeze({ id: 4, key: 'honeycomb', label: '蜂巢晶格' }),
    Object.freeze({ id: 5, key: 'threads', label: '流光丝缕' }),
    Object.freeze({ id: 6, key: 'aurora', label: '极光帷幕' }),
    Object.freeze({ id: 7, key: 'matrix', label: '脉冲矩阵' })
  ]);

  const STYLE_ALIASES = Object.freeze({
    smoke: 0,
    statesmoke: 0,
    diamond: 1,
    diamondfront: 1,
    quantum: 2,
    quantumnoise: 2,
    slosh: 3,
    liquidwave: 3,
    honeycomb: 4,
    threads: 5,
    fiberthreads: 5,
    aurora: 6,
    auroracurtain: 6,
    matrix: 7,
    pulsematrix: 7
  });

  function resolveStyleIndex(input) {
    if (typeof input === 'number' && Number.isFinite(input)) {
      const idx = Math.round(input);
      return Math.max(0, Math.min(7, idx));
    }
    if (typeof input === 'string') {
      const trimmed = input.trim();
      if (/^[0-7]$/.test(trimmed)) return Number(trimmed);
      const key = trimmed.toLowerCase().replace(/[^a-z0-9]/g, '');
      if (Object.prototype.hasOwnProperty.call(STYLE_ALIASES, key)) {
        return STYLE_ALIASES[key];
      }
    }
    return 0;
  }

  /* ========================================================================
     Exact Color & Motion Uniform Profiles (from MeonTaskProgressMetalView.swift
     & MeonActivityOrbView.swift)
     ======================================================================== */

  const TASK_BG = [19 / 255, 16 / 255, 25 / 255, 1];
  const OPACITY_STOP_POS = [0, 1 / 3, 2 / 3, 1];
  const OPACITY_STOP_VAL = [0.50, 2 / 3, 5 / 6, 1];

  const TASK_PROFILES = Object.freeze({
    thinking: Object.freeze({
      deep: [0.20, 0.12, 0.68, 1],
      mid: [0.50, 0.23, 0.88, 1],
      highlight: [0.34, 0.57, 1.00, 1],
      weights: [0, 0, 1, 0],
      velocity: [-0.8, 0],
      rate: 1.0,
      turbulence: 0.34,
      energy: 0.86,
      diffusion: 0.82,
      failure: 0,
      isCompleted: false,
      smokeOpacity: 1.0,
      completionHighlight: 0.0
    }),
    working: Object.freeze({
      deep: [0.05, 0.28, 0.52, 1],
      mid: [0.10, 0.54, 0.84, 1],
      highlight: [0.26, 0.80, 1.00, 1],
      weights: [0, 1, 0, 0],
      velocity: [-16.0, 0],
      rate: 1.5,
      turbulence: 0.58,
      energy: 1.00,
      diffusion: 1.00,
      failure: 0,
      isCompleted: false,
      smokeOpacity: 1.0,
      completionHighlight: 0.0
    }),
    waiting: Object.freeze({
      deep: [0.55, 0.21, 0.02, 1],
      mid: [0.95, 0.46, 0.05, 1],
      highlight: [1.00, 0.78, 0.22, 1],
      weights: [0, 0, 0, 1],
      velocity: [0, 0],
      rate: 1.0,
      turbulence: 0.20,
      energy: 0.90,
      diffusion: 0.55,
      failure: 0,
      isCompleted: false,
      smokeOpacity: 1.0,
      completionHighlight: 0.0
    }),
    completed: Object.freeze({
      deep: [0.02, 0.38, 0.22, 1],
      mid: [0.05, 0.70, 0.40, 1],
      highlight: [0.36, 0.95, 0.65, 1],
      weights: [0, 0.3, 0.4, 0],
      velocity: [-2.0, 0],
      rate: 0.45,
      turbulence: 0.12,
      energy: 0.76,
      diffusion: 0.30,
      failure: 0,
      isCompleted: true,
      smokeOpacity: 0.64,
      completionHighlight: 0.14
    }),
    compacting: Object.freeze({
      deep: [0.50, 0.53, 0.57, 1],
      mid: [0.68, 0.72, 0.77, 1],
      highlight: [0.88, 0.92, 0.98, 1],
      weights: [0, 0, 1, 0],
      velocity: [-0.8, 0],
      rate: 1.0,
      turbulence: 0.26,
      energy: 0.82,
      diffusion: 0.08,
      failure: 0,
      isCompleted: false,
      smokeOpacity: 1.0,
      completionHighlight: 0.0
    }),
    error: Object.freeze({
      deep: [0.55, 0.01, 0.05, 1],
      mid: [0.92, 0.08, 0.14, 1],
      highlight: [1.00, 0.36, 0.22, 1],
      weights: [0, 0, 0, 0],
      velocity: [0, 0],
      rate: 0.38,
      turbulence: 0.62,
      energy: 0.98,
      diffusion: 0.92,
      failure: 1,
      isCompleted: false,
      smokeOpacity: 1.0,
      completionHighlight: 0.0
    }),
    idle: Object.freeze({
      deep: [0.12, 0.23, 0.42, 1],
      mid: [0.25, 0.35, 0.58, 1],
      highlight: [0.44, 0.56, 0.75, 1],
      weights: [0, 0, 0, 0],
      velocity: [0, 0],
      rate: 0.25,
      turbulence: 0.12,
      energy: 0.48,
      diffusion: 0.25,
      failure: 0,
      isCompleted: false,
      smokeOpacity: 0.85,
      completionHighlight: 0.0
    })
  });

  const ORB_APPROVED_SPEED_MUL = 1.5;

  const ORB_PROFILES = Object.freeze({
    thinking: Object.freeze({
      primary: [0.20, 0.12, 0.68, 1],
      secondary: [0.50, 0.23, 0.88, 1],
      accent: [0.34, 0.57, 1.00, 1],
      upperHighlight: [0.79, 0.48, 1.00, 1],
      highlight: [0.96, 0.91, 1.00, 1],
      speed: 0.82,
      warp: 3.2,
      ridgeAmt: 0.50,
      sharp: 2.2,
      exposure: 2.00,
      completed: false,
      repTime: 1.45
    }),
    working: Object.freeze({
      primary: [0.04, 0.30, 0.78, 1],
      secondary: [0.02, 0.65, 0.90, 1],
      accent: [0.28, 0.94, 0.84, 1],
      upperHighlight: [0.64, 1.00, 0.96, 1],
      highlight: [0.92, 1.00, 1.00, 1],
      speed: 1.15,
      warp: 3.8,
      ridgeAmt: 0.68,
      sharp: 2.5,
      exposure: 2.05,
      completed: false,
      repTime: 2.15
    }),
    waiting: Object.freeze({
      primary: [0.55, 0.21, 0.02, 1],
      secondary: [0.95, 0.46, 0.05, 1],
      accent: [1.00, 0.78, 0.22, 1],
      upperHighlight: [1.00, 0.56, 0.12, 1],
      highlight: [1.00, 0.94, 0.72, 1],
      speed: 0.48,
      warp: 2.3,
      ridgeAmt: 0.38,
      sharp: 2.0,
      exposure: 1.86,
      completed: false,
      repTime: 0.90
    }),
    completed: Object.freeze({
      primary: [0.02, 0.38, 0.22, 1],
      secondary: [0.05, 0.70, 0.40, 1],
      accent: [0.36, 0.95, 0.65, 1],
      upperHighlight: [0.54, 1.00, 0.79, 1],
      highlight: [0.90, 1.00, 0.95, 1],
      speed: 0.28,
      warp: 1.8,
      ridgeAmt: 0.30,
      sharp: 1.8,
      exposure: 1.70,
      completed: true,
      repTime: 0.40
    }),
    compacting: Object.freeze({
      primary: [0.50, 0.56, 0.66, 1],
      secondary: [0.82, 0.86, 0.93, 1],
      accent: [0.98, 0.98, 1.00, 1],
      upperHighlight: [0.68, 0.76, 0.90, 1],
      highlight: [1.00, 1.00, 1.00, 1],
      speed: 0.72,
      warp: 2.9,
      ridgeAmt: 0.62,
      sharp: 2.6,
      exposure: 1.82,
      completed: false,
      repTime: 1.20
    }),
    error: Object.freeze({
      primary: [0.55, 0.01, 0.05, 1],
      secondary: [0.92, 0.08, 0.14, 1],
      accent: [1.00, 0.36, 0.22, 1],
      upperHighlight: [1.00, 0.58, 0.18, 1],
      highlight: [1.00, 0.88, 0.82, 1],
      speed: 0.96,
      warp: 3.9,
      ridgeAmt: 0.74,
      sharp: 2.8,
      exposure: 1.98,
      completed: false,
      repTime: 1.10
    }),
    idle: Object.freeze({
      primary: [0.12, 0.23, 0.42, 1],
      secondary: [0.25, 0.35, 0.58, 1],
      accent: [0.44, 0.56, 0.75, 1],
      upperHighlight: [0.66, 0.76, 0.94, 1],
      highlight: [0.90, 0.94, 1.00, 1],
      speed: 0.32,
      warp: 1.9,
      ridgeAmt: 0.28,
      sharp: 1.8,
      exposure: 1.55,
      completed: false,
      repTime: 1.60
    })
  });

  function normalizeStateName(name) {
    if (typeof name !== 'string') return 'thinking';
    const k = name.trim().toLowerCase().replace(/[^a-z]/g, '');
    if (k === 'thinking') return 'thinking';
    if (k === 'working' || k === 'running' || k === 'active') return 'working';
    if (
      k === 'waiting' ||
      k === 'waitingapproval' ||
      k === 'waitingquestion' ||
      k === 'awaitingconfirmation' ||
      k === 'attention' ||
      k === 'approval'
    ) {
      return 'waiting';
    }
    if (k === 'completed' || k === 'done' || k === 'success') return 'completed';
    if (k === 'compacting' || k === 'compactingcontext') return 'compacting';
    if (k === 'error' || k === 'failed' || k === 'interrupted') return 'error';
    if (k === 'idle' || k === 'standby') return 'idle';
    return 'thinking';
  }

  function wrapNonNegative(value, period) {
    const rem = value % period;
    return rem < 0 ? rem + period : rem;
  }

  function clamp(v, lo, hi) {
    return v < lo ? lo : v > hi ? hi : v;
  }

  function lerpVec4(out, target, t) {
    out[0] += (target[0] - out[0]) * t;
    out[1] += (target[1] - out[1]) * t;
    out[2] += (target[2] - out[2]) * t;
    out[3] += (target[3] - out[3]) * t;
  }

  /* ========================================================================
     GLSL Shaders — WebGL2 (GLSL ES 3.00) & WebGL1 (GLSL ES 1.00)
     ======================================================================== */

  const VERT_300 = `#version 300 es
precision highp float;
in vec2 a_pos;
out vec2 v_uv;
void main() {
  v_uv = a_pos * 0.5 + 0.5;
  gl_Position = vec4(a_pos, 0.0, 1.0);
}`;

  const VERT_100 = `precision highp float;
attribute vec2 a_pos;
varying vec2 v_uv;
void main() {
  v_uv = a_pos * 0.5 + 0.5;
  gl_Position = vec4(a_pos, 0.0, 1.0);
}`;

  function buildTaskFragSource(isWebGL2) {
    const header = isWebGL2
      ? `#version 300 es
precision highp float;
precision highp int;
in vec2 v_uv;
out vec4 fragColor;
#define OUT_COLOR fragColor
`
      : `precision highp float;
varying vec2 v_uv;
#define OUT_COLOR gl_FragColor
`;

    const hashFn = isWebGL2
      ? `float activityStateSmokeHash(vec2 p0) {
  uvec2 p = uvec2(ivec2(floor(p0 * 16.0)));
  uint h = (p.x * 0x9e3779b9u) ^ (p.y * 0x85ebca6bu);
  h ^= h >> 16u;
  h *= 0x7feb352du;
  h ^= h >> 15u;
  h *= 0x846ca68bu;
  h ^= h >> 16u;
  return float(h >> 8u) * (1.0 / 16777216.0);
}`
      : `float activityStateSmokeHash(vec2 p0) {
  vec2 p = floor(p0 * 16.0);
  vec3 p3 = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}`;

    return `${header}
uniform vec2 u_resolution;
uniform vec4 u_timing;       // x: frontPosition, y: pulse, z: fieldTime, w: effectTime
uniform vec4 u_physics;      // x: turbulence, y: energy, z: diffusion, w: effectStyle
uniform vec4 u_diffusionCfg; // x: diffusionSpeed, y: diffusionSpeedVariation, z: grain, w: completionActive
uniform vec4 u_completion;   // x: fillProgress, y: effectHighlight, z: darkening, w: smokeOpacity
uniform vec4 u_quantumWeights;
uniform vec4 u_quantumClock;
uniform vec4 u_quantumEnabled;
uniform vec4 u_opacityStopPositions;
uniform vec4 u_opacityStopOpacities;
uniform vec4 u_background;
uniform vec4 u_deepColor;
uniform vec4 u_midColor;
uniform vec4 u_highlightColor;

struct SmokeU {
  vec2 resolution;
  float frontPosition;
  float pulse;
  float fieldTime;
  float effectTime;
  float turbulence;
  float energy;
  float diffusion;
  float diffusionSpeed;
  float diffusionSpeedVariation;
  float grain;
  float effectStyle;
  float completionFillProgress;
  float completionEffectHighlight;
  float completionDarkening;
  float completionSmokeOpacity;
  float completionActive;
  vec4 quantumWeights;
  vec4 quantumClock;
  vec4 quantumEnabled;
  vec4 opacityStopPositions;
  vec4 opacityStopOpacities;
  vec4 background;
  vec4 deepColor;
  vec4 midColor;
  vec4 highlightColor;
};

float safePow(float x, float y) {
  return x <= 0.0 ? 0.0 : pow(x, y);
}

vec3 safePow3(vec3 v, vec3 e) {
  return vec3(safePow(v.x, e.x), safePow(v.y, e.y), safePow(v.z, e.z));
}

${hashFn}

float activityStateSmokeValueNoise(vec2 p) {
  vec2 cell = floor(p);
  vec2 fraction = fract(p);
  vec2 weight = fraction * fraction * (3.0 - 2.0 * fraction);
  return mix(
    mix(
      activityStateSmokeHash(cell),
      activityStateSmokeHash(cell + vec2(1.0, 0.0)),
      weight.x
    ),
    mix(
      activityStateSmokeHash(cell + vec2(0.0, 1.0)),
      activityStateSmokeHash(cell + vec2(1.0, 1.0)),
      weight.x
    ),
    weight.y
  );
}

float activityStateSmokeFBM(vec2 p0) {
  float value = 0.0;
  float amplitude = 0.5;
  vec2 p = p0;
  for (int index = 0; index < 4; ++index) {
    value += amplitude * activityStateSmokeValueNoise(p);
    p = p * 2.03 + 11.7;
    amplitude *= 0.5;
  }
  return value;
}

float activityStateSmokeReverseSmoothstep(float edge0, float edge1, float value) {
  float amount = clamp((value - edge0) / (edge1 - edge0), 0.0, 1.0);
  return amount * amount * (3.0 - 2.0 * amount);
}

float activityStateSmokeOpacitySegment(
  float value,
  float fromPosition,
  float toPosition,
  float fromOpacity,
  float toOpacity
) {
  float dist = max(toPosition - fromPosition, 0.0001);
  float amount = clamp((value - fromPosition) / dist, 0.0, 1.0);
  return mix(fromOpacity, toOpacity, amount);
}

float activityStateSmokeHorizontalOpacity(
  float relativeX,
  vec4 stopPositions,
  vec4 stopOpacities
) {
  if (relativeX <= stopPositions.y) {
    return activityStateSmokeOpacitySegment(
      relativeX, stopPositions.x, stopPositions.y, stopOpacities.x, stopOpacities.y
    );
  }
  if (relativeX <= stopPositions.z) {
    return activityStateSmokeOpacitySegment(
      relativeX, stopPositions.y, stopPositions.z, stopOpacities.y, stopOpacities.z
    );
  }
  return activityStateSmokeOpacitySegment(
    relativeX, stopPositions.z, stopPositions.w, stopOpacities.z, stopOpacities.w
  );
}

vec3 activityQuantumOriginalColor(float density, SmokeU u) {
  float breathing = 1.0 + (u.pulse - 0.5) * 0.18;
  vec3 color = u.background.rgb;
  float safeDensity = max(density, 0.0);
  color += u.deepColor.rgb * safeDensity * 0.72 * u.energy;
  color += u.midColor.rgb * safePow(safeDensity, 2.2) * 0.68 * u.energy;
  color += u.highlightColor.rgb * safePow(safeDensity, 7.0) * 0.55 * breathing * u.energy;
  if (u.effectStyle > 0.5) {
    float completionHighlightDensity = safePow(safeDensity, 3.0);
    if (u.effectStyle >= 1.5 && u.effectStyle < 2.5) {
      completionHighlightDensity = safePow(safeDensity, 1.5);
    }
    color += u.highlightColor.rgb * completionHighlightDensity * clamp(u.completionEffectHighlight, 0.0, 1.0) * u.energy;
  }
  return color;
}

float activityQuantumPulseCenter(float phase) {
  float cycle = fract(phase * 0.24);
  float eased = cycle * cycle * cycle * (cycle * (cycle * 6.0 - 15.0) + 10.0);
  return mix(-0.28, 1.28, eased);
}

float activityQuantumTransportPulse(vec2 pixel, vec2 resolution, float front, float phase) {
  vec2 safeResolution = max(resolution, vec2(1.0, 1.0));
  float position = pixel.x / max(safeResolution.x * front, 1.0);
  float height = pixel.y / safeResolution.y;
  float bend = 0.065 * sin(height * 7.0 + phase * 0.6)
    + 0.035 * sin(height * 19.0 - phase * 0.35);
  float width = max(0.080 + 0.025 * sin(height * 11.0 + phase * 0.4), 0.0001);
  float cycle = fract(phase * 0.24);
  float gate = smoothstep(0.04, 0.16, cycle) * (1.0 - smoothstep(0.84, 0.96, cycle));
  float pulseOffset = abs(position - activityQuantumPulseCenter(phase) - bend) / width;
  return exp(-0.5 * pulseOffset * pulseOffset) * gate;
}

float activityQuantumFrontCoverage(vec2 pixel, vec2 resolution, float front, float completion) {
  if (front <= 0.0) { return 0.0; }
  vec2 safeResolution = max(resolution, vec2(1.0, 1.0));
  float x = pixel.x / safeResolution.x;
  float y = pixel.y / safeResolution.y;
  float minimumFeather = min(48.0 / safeResolution.x, 0.18);
  float feather = clamp(front * 0.70, minimumFeather, 0.18);
  float retreat = feather * (0.10 + 0.05 * sin(y * 7.0) + 0.025 * sin(y * 19.0));
  float edge = max(front, minimumFeather) - retreat;
  float coverage = 1.0 - smoothstep(max(0.0, edge - feather), edge, x);
  coverage *= smoothstep(0.0, 0.005, front);
  return mix(coverage, 1.0, smoothstep(0.75, 1.0, completion));
}

float activityQuantumCompressionCoherence(vec2 pixel, float phase) {
  vec2 grid = pixel / 33.6;
  vec2 cell = floor(grid);
  vec2 fraction = fract(grid);
  vec2 blend = fraction * fraction * (3.0 - 2.0 * fraction);
  float value = 0.0;
  for (int row = 0; row < 2; ++row) {
    for (int column = 0; column < 2; ++column) {
      vec2 neighbour = cell + vec2(float(column), float(row));
      float seed = activityStateSmokeHash(neighbour + 263.0);
      float organize = 0.5 + 0.5 * sin(phase * 3.2 + seed * 6.283185);
      float weight = (column == 0 ? 1.0 - blend.x : blend.x)
                   * (row == 0 ? 1.0 - blend.y : blend.y);
      value += organize * weight;
    }
  }
  return value;
}

vec3 activityQuantumCompressionClusters(vec2 pixel, vec2 resolution, float front, float phase) {
  float organize = activityQuantumCompressionCoherence(pixel, phase);
  vec2 cell = floor(pixel / 2.35);
  vec2 jitter = vec2(
    activityStateSmokeHash(cell + 47.0),
    activityStateSmokeHash(cell + 83.0)
  ) - 0.5;
  vec2 flow = jitter * (0.22 * 2.35 * 0.49) * organize;
  return vec3(flow, smoothstep(0.30, 0.88, organize));
}

vec3 activityQuantumCompletionClusters(vec2 pixel, vec2 resolution, float front, float phase) {
  float width = max(resolution.x * front, 1.0);
  float count = clamp(ceil(width / 220.0), 1.0, 3.0);
  float highlight = 0.0;
  vec2 flow = vec2(0.0);
  for (int i = 0; i < 3; ++i) {
    if (float(i) >= count) { break; }
    float clock = phase / 4.8 - float(i) * 0.10;
    float generation = floor(clock);
    float age = fract(clock);
    vec2 key = vec2(generation, float(i) * 17.0);
    float rx = activityStateSmokeHash(key + 419.0);
    float ry = activityStateSmokeHash(key + 461.0);
    float life = smoothstep(0.0, 0.28, age) * (1.0 - smoothstep(0.65, 1.0, age));
    float gather = smoothstep(0.08, 0.48, age);
    float release = smoothstep(0.56, 1.0, age);
    float tightness = gather * (1.0 - release);
    float slot = (float(i) + 0.40 + rx * 0.20) / count;
    float arc = slot * 4.2 + generation * 1.7;
    vec2 center = vec2(width * slot, resolution.y * (0.50 + 0.38 * sin(arc)));
    center += vec2(sin(age * 5.0 + ry * 6.28) * 9.0, sin(age * 4.0 + rx * 6.28) * 5.0);
    float radius = mix(66.0, 35.0, tightness);
    vec2 delta = pixel - center;
    float arcSlopeY = resolution.y * 0.38 * 4.2 * cos(arc);
    float baseAngle = ((abs(width) + abs(arcSlopeY)) < 1e-6) ? 0.0 : atan(arcSlopeY, width);
    float angle = baseAngle + sin(age * 3.0 + ry * 6.28) * 0.22;
    vec2 local = vec2(
      delta.x * cos(angle) + delta.y * sin(angle),
      -delta.x * sin(angle) + delta.y * cos(angle)
    );
    local /= vec2(radius * (1.1 + rx * 0.35), radius * (0.75 + ry * 0.25));
    float theta = ((abs(local.x) + abs(local.y)) < 1e-6) ? 0.0 : atan(local.y, local.x);
    float contour = 1.0 + 0.14 * sin(theta * 3.0 + age * 5.0 + ry * 6.28)
                        + 0.08 * sin(theta * 5.0 - age * 3.0);
    float dist = length(local) / contour;
    float cluster = exp(-dist * dist * 1.6) * life;
    highlight += cluster * (0.70 + tightness * 0.90) * (1.0 - float(i) * 0.10);
    flow += delta / max(length(delta), 1.0) * cluster * tightness * 3.2;
  }
  return vec3(flow, min(highlight, 1.5));
}

float activityQuantumGrain(vec2 point, out vec2 cell, out float seed) {
  vec2 coordinate = point / 2.35;
  cell = floor(coordinate);
  cell -= floor(cell / 4096.0) * 4096.0;
  seed = activityStateSmokeHash(cell + 31.0);
  vec2 jitter = vec2(
    activityStateSmokeHash(cell + 47.0),
    activityStateSmokeHash(cell + 83.0)
  ) - 0.5;
  vec2 local = fract(coordinate) - 0.5 - jitter * 0.22;
  float radius = mix(0.17, 0.31, seed);
  float dist = length(local);
  float microDrop = 1.0 - smoothstep(radius, radius + 0.10, dist);
  float microBloom = exp(-max(dist - radius, 0.0) * 12.0);
  float occupancy = step(1.0 - 0.88, activityStateSmokeHash(cell + 151.0));
  return (microDrop + microBloom * 0.08) * occupancy;
}

float activityQuantumMotionDensity(vec2 pixel, vec2 resolution, float front, SmokeU u) {
  vec4 mode = u.quantumWeights;
  float phase = u.quantumClock.z;
  float failure = u.quantumClock.w;
  vec3 clusters = u.quantumEnabled.z > 0.5
    ? activityQuantumCompletionClusters(pixel, resolution, front, phase)
    : activityQuantumCompressionClusters(pixel, resolution, front, phase);
  vec2 point = pixel + u.quantumClock.xy + mode.z * clusters.xy;
  point.x += mode.x * sin(pixel.y * 0.044 + phase * 1.2) * 7.0
    + mode.z * sin(pixel.y * 0.037 + phase * 1.6) * 0.35;
  point.y += mode.x * sin(pixel.x * 0.023 + phase * 1.5) * 6.0
    + mode.z * sin(pixel.x * 0.028 - phase * 1.8) * 0.35;
  vec2 cell;
  float seed;
  float particle = activityQuantumGrain(point, cell, seed);
  float activation = u.quantumEnabled.w > 0.5 ? 1.0
    : activityQuantumFrontCoverage(pixel, resolution, front, u.completionFillProgress);
  float packet = activityQuantumTransportPulse(pixel, resolution, front, phase);
  float restingWeight = max(0.0, 1.0 - dot(mode, vec4(1.0)) - failure);
  float groupSeed = activityStateSmokeHash(floor(cell / 7.0) + 263.0);
  float twinkleRate = mix(2.4, 4.0, activityStateSmokeHash(cell + 197.0));
  float wave = 0.5 + 0.5 * sin(phase * twinkleRate + seed * 6.2831853);
  float sparkle = min((0.22 + wave * 0.62 + safePow(wave, 5.0) * 0.16) * 1.10, 1.0);
  float threshold = activityStateSmokeHash(cell + 347.0) * 0.60;
  float dissolve = smoothstep(threshold, threshold + 0.40, activation);
  float thinking = sparkle;
  float working = sparkle * (0.84 + 0.50 * packet);
  float compacting = sparkle * (u.quantumEnabled.z > 0.5
    ? 0.70 + 2.60 * clusters.z
    : 0.62 + 1.85 * safePow(clusters.z, 2.0));
  float waiting = sparkle;
  float interrupted = sparkle * (0.90 + 0.16 * (0.5 + 0.5 * sin(phase * 5.3 + groupSeed * 6.283185)));
  float intensity = restingWeight * 0.70 + mode.x * thinking + mode.y * working
    + mode.z * compacting + mode.w * waiting + failure * interrupted;
  return clamp(
    particle * intensity * dissolve * safePow(activation, 0.55) * u.quantumEnabled.y,
    0.0,
    1.0
  );
}

vec3 activityQuantumMotionColor(float density, SmokeU u) {
  vec3 tint = mix(u.midColor.rgb, u.highlightColor.rgb, 0.26);
  tint /= max(max(tint.r, max(tint.g, tint.b)), 0.001);
  float minimum = min(tint.r, min(tint.g, tint.b));
  float chromatic = smoothstep(0.12, 0.45, 1.0 - minimum);
  float neutral = minimum * 0.85 * chromatic;
  tint = max((tint - neutral) / max(1.0 - neutral, 0.001), vec3(0.0));
  float luminance = dot(tint, vec3(0.2126, 0.7152, 0.0722));
  float target = 0.54;
  tint = luminance < target
    ? mix(tint, vec3(1.0), (target - luminance) / max(1.0 - luminance, 0.001))
    : tint * target / max(luminance, 0.001);
  tint = safePow3(max(tint, vec3(0.0)), vec3(mix(1.0, 1.50, chromatic)));
  float light = safePow(density, 0.78) * smoothstep(0.03, 0.18, density);
  float exposure = mix(1.51, 1.78, chromatic) * (1.0 + u.quantumClock.w * 0.12);
  vec3 enhanced = u.background.rgb + tint * light * exposure
    + tint * light * u.completionEffectHighlight;
  vec3 reference = activityQuantumOriginalColor(density, u);
  return mix(enhanced, reference, clamp(u.quantumWeights.w, 0.0, 1.0));
}

// Style 3: Liquid Wave / Slosh
float activityProgressSloshDensity(vec2 uv, float front, float time, float pulse, float turbulence) {
  float verticalPhase = (uv.y - 0.5) * 6.2831853;
  float primaryWave = sin(verticalPhase * 1.10 - time * 1.40) * 0.026;
  float secondaryWave = sin(verticalPhase * 2.30 + time * 0.82 + 1.7) * 0.012;
  float localPulse = (pulse - 0.5) * 0.012;
  float boundary = front + (primaryWave + secondaryWave + localPulse) * (0.72 + turbulence * 0.28);
  float fill = 1.0 - smoothstep(boundary - 0.055, boundary + 0.018, uv.x);
  float frontDistance = abs(uv.x - boundary);
  float crest = exp(-frontDistance * 42.0);
  float firstEcho = exp(-abs(uv.x - (boundary - 0.082)) * 31.0);
  float secondEcho = exp(-abs(uv.x - (boundary - 0.164)) * 23.0);
  float fluidNoise = activityStateSmokeFBM(vec2(uv.x * 4.2 - time * 0.22, uv.y * 3.4 + time * 0.10));
  float caustic = smoothstep(0.34, 0.68, fluidNoise);
  float body = fill * (0.50 + caustic * 0.38);
  return clamp(
    body + crest * (0.76 + pulse * 0.20) + firstEcho * fill * 0.34 + secondEcho * fill * 0.18,
    0.0,
    1.0
  );
}

// Style 1: Diamond Front
float activityProgressDiamondDensity(
  vec2 uv,
  float aspect,
  float front,
  float time,
  float pulse,
  float turbulence,
  vec2 resolution
) {
  float rows = clamp(floor(resolution.y / 13.0 + 0.5), 4.5, 9.0);
  float columns = max(rows * aspect, 1.0);
  vec2 coordinate = vec2(uv.x * columns, uv.y * rows);
  float column = floor(coordinate.x);
  coordinate.y += mod(abs(column), 2.0) * 0.5;
  vec2 cell = floor(coordinate);
  vec2 local = fract(coordinate) - 0.5;
  float distanceToDiamond = abs(local.x) + abs(local.y);
  float core = 1.0 - smoothstep(0.27, 0.46, distanceToDiamond);
  float bloom = exp(-max(distanceToDiamond - 0.24, 0.0) * 9.5);
  float seed = activityStateSmokeHash(cell + 17.0);
  float centerX = (cell.x + 0.5) / columns;
  float stagger = (seed - 0.5) * (0.032 + turbulence * 0.020);
  float shimmer = sin(time * 2.8 + seed * 6.2831853) * (0.005 + pulse * 0.006);
  float activated = 1.0 - smoothstep(front - 0.022, front + 0.034, centerX + stagger + shimmer);
  float twinkle = 0.78 + 0.22 * sin(time * (1.8 + seed * 1.4) + seed * 6.2831853);
  float edgeFocus = exp(-abs(centerX - front) * 14.0);
  return clamp(
    (core * twinkle + bloom * (0.14 + edgeFocus * 0.24)) * activated * (0.72 + edgeFocus * 0.34),
    0.0,
    1.0
  );
}

// Style 4: Honeycomb Hex Cells
float activityProgressHoneycombDensity(
  vec2 uv,
  float aspect,
  float front,
  float time,
  float pulse,
  float turbulence,
  vec2 resolution
) {
  float hexRows = clamp(resolution.y / 17.5, 3.2, 6.2);
  vec2 s = vec2(1.0, 1.7320508);
  vec2 h = s * 0.5;
  vec2 grid = vec2(uv.x * aspect, uv.y) * hexRows;
  vec2 a = grid - s * floor(grid / s) - h;
  vec2 gridB = grid - h;
  vec2 b = gridB - s * floor(gridB / s) - h;
  bool useA = dot(a, a) < dot(b, b);
  vec2 gv = useA ? a : b;
  vec2 hc = grid - gv;

  float hexDist = max(abs(gv.x), abs(gv.x) * 0.5 + abs(gv.y) * 0.8660254);
  float cellBody = 1.0 - smoothstep(0.35, 0.46, hexDist);
  float cellRim = exp(-abs(hexDist - 0.405) * 28.0) * (1.0 - smoothstep(0.45, 0.50, hexDist));

  float seed = activityStateSmokeHash(floor(hc * 2.0 + 0.5) + 73.0);
  float centerX = clamp(hc.x / max(aspect * hexRows, 0.001), 0.0, 1.2);
  float stagger = (seed - 0.5) * (0.042 + turbulence * 0.024);
  float activated = 1.0 - smoothstep(front - 0.026, front + 0.030, centerX + stagger);

  float wave = 0.5 + 0.5 * sin(time * (2.1 + seed * 1.3) - centerX * 8.5 + seed * 6.2831853);
  float edgeFocus = exp(-abs(centerX - front) * 14.5);
  float density = (cellBody * (0.42 + 0.28 * wave) + cellRim * (0.62 + 0.38 * edgeFocus + pulse * 0.14))
    * activated * (0.76 + edgeFocus * 0.32);
  return clamp(density, 0.0, 1.0);
}

// Style 5: Weaving Fiber Threads
float activityProgressThreadsDensity(
  vec2 uv,
  float front,
  float time,
  float pulse,
  float turbulence,
  vec2 resolution
) {
  float threadCount = clamp(floor(resolution.y / 4.2), 10.0, 26.0);
  float yScaled = uv.y * threadCount;
  float lane = floor(yScaled);
  float seed = activityStateSmokeHash(vec2(lane, 29.0));
  float seed2 = activityStateSmokeHash(vec2(lane, 91.0));

  float waveFreq = 5.5 + seed * 5.0;
  float waveSpeed = 1.5 + seed2 * 1.6;
  float weave = sin(uv.x * waveFreq - time * waveSpeed + seed * 6.2831853) * (0.16 + turbulence * 0.12);
  float localY = fract(yScaled) - 0.5 - weave;
  float strand = exp(-localY * localY * 24.0);

  float strandFront = front
    + (seed - 0.5) * (0.085 + turbulence * 0.035)
    + sin(time * 2.1 + seed2 * 6.2831853) * 0.014;
  float fill = 1.0 - smoothstep(strandFront - 0.035, strandFront + 0.010, uv.x);

  float packetCenter = fract(time * (0.28 + seed2 * 0.24) + seed) * max(strandFront, 0.05);
  float packet = exp(-abs(uv.x - packetCenter) * 26.0) * fill;
  float tip = exp(-abs(uv.x - strandFront) * 44.0) * (1.0 - smoothstep(strandFront, strandFront + 0.022, uv.x));

  float baseGlow = fill * (0.18 + 0.12 * sin(uv.x * 9.0 - time * 1.2));
  return clamp(
    baseGlow + strand * (fill * (0.54 + packet * 0.36) + tip * (0.86 + pulse * 0.18)),
    0.0,
    1.0
  );
}

// Style 6: Aurora Borealis Curtains
float activityProgressAuroraDensity(
  vec2 uv,
  float aspect,
  float front,
  float time,
  float pulse,
  float turbulence
) {
  float tiltX = uv.x * aspect + (uv.y - 0.5) * 0.34;
  float foldA = 0.5 + 0.5 * sin(tiltX * 4.8 - time * 1.15 + sin(uv.y * 3.4 + time * 0.52) * 0.90);
  float foldB = 0.5 + 0.5 * sin(tiltX * 8.6 + time * 0.82 - cos(uv.y * 4.8 - time * 0.44) * 0.72);
  float fbm = activityStateSmokeFBM(vec2(tiltX * 2.2 - time * 0.20, uv.y * 1.8 + time * 0.10));

  float curtainRibbons = safePow(clamp(foldA * 0.58 + foldB * 0.42, 0.0, 1.0), 1.65);
  float verticalVeil = mix(0.58, 1.0, smoothstep(0.04, 0.78, 1.0 - abs(uv.y - 0.46) * 1.35));
  float boundary = front + ((foldA - 0.5) * 0.032 + (fbm - 0.5) * 0.046) * (0.72 + turbulence * 0.28);

  float fill = 1.0 - smoothstep(boundary - 0.075, boundary + 0.020, uv.x);
  float crest = exp(-abs(uv.x - boundary) * 30.0) * (0.65 + 0.35 * foldA);
  float density = fill * (0.30 + curtainRibbons * 0.58 * verticalVeil + fbm * 0.16)
    + crest * (0.64 + pulse * 0.22);
  return clamp(density, 0.0, 1.0);
}

// Style 7: Prismatic Telemetry Matrix
float activityProgressMatrixDensity(
  vec2 uv,
  float aspect,
  float front,
  float time,
  float pulse,
  float turbulence,
  vec2 resolution
) {
  float rows = clamp(floor(resolution.y / 9.0), 5.0, 13.0);
  float cols = max(floor(rows * aspect * 0.62), 6.0);
  float row = floor(uv.y * rows);
  float rowSeed = activityStateSmokeHash(vec2(row, 53.0));
  float speed = (0.85 + rowSeed * 1.35) * (0.80 + turbulence * 0.30);

  float shiftedX = uv.x * cols - time * speed;
  float col = floor(shiftedX);
  vec2 local = vec2(fract(shiftedX) - 0.5, fract(uv.y * rows) - 0.5);
  vec2 box = abs(local) - vec2(0.31, 0.26);
  float brickDist = length(max(box, vec2(0.0))) + min(max(box.x, box.y), 0.0);
  float brick = 1.0 - smoothstep(-0.04, 0.09, brickDist);

  float cellSeed = activityStateSmokeHash(vec2(col, row + 113.0));
  float trackFront = front + (rowSeed - 0.5) * 0.055;
  float distToFront = trackFront - uv.x;
  float inRange = 1.0 - smoothstep(-0.015, 0.025, uv.x - trackFront);

  float occupancyTarget = clamp(0.46 + exp(-max(distToFront, 0.0) * 7.5) * 0.46, 0.0, 0.96);
  float occupied = step(1.0 - occupancyTarget, cellSeed);
  float flicker = 0.72 + 0.28 * sin(time * (3.2 + cellSeed * 2.4) + cellSeed * 6.2831853);
  float scanHead = exp(-abs(uv.x - trackFront) * 34.0) * brick;

  return clamp(
    (brick * occupied * flicker * 0.74 + scanHead * (0.78 + pulse * 0.22)) * inRange,
    0.0,
    1.0
  );
}

vec4 activityStateSmokeSample(vec2 inUv, SmokeU u) {
  vec2 resolution = max(u.resolution, vec2(1.0, 1.0));
  vec2 pixel = floor(inUv * resolution) + 0.5;
  vec2 uv = pixel / resolution;
  float aspect = resolution.x / resolution.y;
  vec2 p = vec2(uv.x * aspect, uv.y);

  bool fullSurface = u.quantumEnabled.w > 0.5;
  float boundedFront = fullSurface ? 1.0 : clamp(u.frontPosition, 0.0, 0.95);
  float completionFront = fullSurface ? 1.35 : mix(
    boundedFront,
    1.12,
    clamp(u.completionFillProgress, 0.0, 1.0)
  );
  float density = 0.0;

  if (u.effectStyle < 0.5) {
    float front = aspect * completionFront;
    float frontDistance = p.x - front;
    vec2 samplePoint = vec2(p.x * 1.3 - u.fieldTime * 0.12, uv.y * 2.0 + u.fieldTime * 0.035);
    float warp = activityStateSmokeFBM(samplePoint * 1.7);
    float noise = activityStateSmokeFBM(samplePoint + vec2(warp * (0.95 + u.turbulence)));
    density = activityStateSmokeReverseSmoothstep(
      0.62,
      0.05,
      (p.x - front) * 1.4 + (0.5 - noise) * (1.15 + u.turbulence * 0.65)
    );
    float diffusionSpeedPhase = u.fieldTime * (1.25 + u.diffusion * 0.55);
    float diffusionClock = u.fieldTime * u.diffusionSpeed + sin(diffusionSpeedPhase) * u.diffusionSpeedVariation;
    float broadPlumeNoise = activityStateSmokeFBM(
      vec2(
        frontDistance * (0.62 + u.diffusion * 0.15) - diffusionClock * 0.28,
        uv.y * (1.15 + u.diffusion * 0.35) + diffusionClock * 0.07
      ) + vec2(2.7, -1.9) + warp * 0.32
    );
    float finePlumeNoise = activityStateSmokeFBM(
      vec2(
        frontDistance * (1.35 + u.diffusion * 0.50) - diffusionClock * 0.62,
        uv.y * (3.10 + u.diffusion * 0.45) - diffusionClock * 0.18
      ) + vec2(-1.4, 3.6) + noise * 0.28
    );
    float plumeFrontModulation = (broadPlumeNoise - 0.5) * 0.11 * u.diffusion;
    float plumeGate = smoothstep(-0.055, 0.075, frontDistance + plumeFrontModulation);
    float spreadPulse = 0.78 + 0.22 * sin(diffusionClock * 2.4 + broadPlumeNoise * 6.2831853);
    float plumeEnvelope = exp(
      -max(frontDistance, 0.0) * (2.35 - u.diffusion * 0.75) / max(spreadPulse, 0.50)
    );
    float plumeWisps = smoothstep(
      0.38,
      0.72,
      broadPlumeNoise * 0.58 + finePlumeNoise * 0.42 + noise * 0.16
    );
    float terminalDiffusion = plumeGate * plumeEnvelope * plumeWisps * (0.14 + u.diffusion * 0.66);
    density = clamp(max(density, terminalDiffusion), 0.0, 1.0);
  } else if (u.effectStyle < 1.5) {
    density = activityProgressDiamondDensity(
      uv, aspect, completionFront, u.fieldTime, u.pulse, u.turbulence, resolution
    );
  } else if (u.effectStyle < 2.5) {
    density = activityQuantumMotionDensity(pixel, resolution, completionFront, u);
  } else if (u.effectStyle < 3.5) {
    density = activityProgressSloshDensity(
      uv, completionFront, u.fieldTime, u.pulse, u.turbulence
    );
  } else if (u.effectStyle < 4.5) {
    density = activityProgressHoneycombDensity(
      uv, aspect, completionFront, u.fieldTime, u.pulse, u.turbulence, resolution
    );
  } else if (u.effectStyle < 5.5) {
    density = activityProgressThreadsDensity(
      uv, completionFront, u.fieldTime, u.pulse, u.turbulence, resolution
    );
  } else if (u.effectStyle < 6.5) {
    density = activityProgressAuroraDensity(
      uv, aspect, completionFront, u.fieldTime, u.pulse, u.turbulence
    );
  } else {
    density = activityProgressMatrixDensity(
      uv, aspect, completionFront, u.fieldTime, u.pulse, u.turbulence, resolution
    );
  }

  if (u.effectStyle > 0.5) {
    float effectProgressGate = mix(
      smoothstep(0.0005, 0.012, boundedFront),
      1.0,
      clamp(u.completionActive, 0.0, 1.0)
    );
    density *= effectProgressGate;
  }

  float breathing = 1.0 + (u.pulse - 0.5) * 0.18;
  vec3 color = u.background.rgb;
  float safeDensity = max(density, 0.0);
  color += u.deepColor.rgb * safeDensity * 0.72 * u.energy;
  color += u.midColor.rgb * safePow(safeDensity, 2.2) * 0.68 * u.energy;
  color += u.highlightColor.rgb * safePow(safeDensity, 7.0) * 0.55 * breathing * u.energy;

  if (u.effectStyle > 0.5) {
    float completionHighlightDensity = safePow(safeDensity, 3.0);
    if (u.effectStyle >= 1.5 && u.effectStyle < 2.5) {
      completionHighlightDensity = safePow(safeDensity, 1.5);
    }
    color += u.highlightColor.rgb * completionHighlightDensity
      * clamp(u.completionEffectHighlight, 0.0, 1.0) * u.energy;
  }

  if (u.effectStyle >= 1.5 && u.effectStyle < 2.5) {
    color = activityQuantumMotionColor(density, u);
  }

  color = mix(color, u.background.rgb * 0.62, clamp(u.completionDarkening, 0.0, 1.0));
  color += (activityStateSmokeHash(pixel) - 0.5) * u.grain;

  float opacityFront = max(boundedFront, 1.0 / resolution.x);
  float smokeRelativeX = clamp(uv.x / opacityFront, 0.0, 1.0);
  float normalHorizontalOpacity = activityStateSmokeHorizontalOpacity(
    smokeRelativeX, u.opacityStopPositions, u.opacityStopOpacities
  );
  float horizontalOpacity = fullSurface ? 1.0 : mix(
    normalHorizontalOpacity,
    1.0,
    clamp(u.quantumEnabled.z, 0.0, 1.0)
  );
  float smokeOpacity = clamp(u.completionSmokeOpacity, 0.0, 1.0) * horizontalOpacity;
  return vec4(clamp(color, vec3(0.0), vec3(1.0)) * smokeOpacity, smokeOpacity);
}

vec4 activityStateSmokeLoopedSample(vec2 inUv, SmokeU u) {
  bool quantum = u.effectStyle >= 1.5 && u.effectStyle < 2.5;
  float clock = quantum ? u.quantumClock.z : u.fieldTime;
  clock = clock - 256.0 * floor(clock / 256.0);
  if (quantum) { u.quantumClock.z = clock; }
  else { u.fieldTime = clock; }
  vec4 current = activityStateSmokeSample(inUv, u);
  if (clock <= 248.0) { return current; }
  float blend = smoothstep(248.0, 256.0, clock);
  if (quantum) { u.quantumClock.z = clock - 256.0; }
  else { u.fieldTime = clock - 256.0; }
  return mix(current, activityStateSmokeSample(inUv, u), blend);
}

void main() {
  SmokeU u;
  u.resolution = u_resolution;
  u.frontPosition = u_timing.x;
  u.pulse = u_timing.y;
  u.fieldTime = u_timing.z;
  u.effectTime = u_timing.w;
  u.turbulence = u_physics.x;
  u.energy = u_physics.y;
  u.diffusion = u_physics.z;
  u.effectStyle = u_physics.w;
  u.diffusionSpeed = u_diffusionCfg.x;
  u.diffusionSpeedVariation = u_diffusionCfg.y;
  u.grain = u_diffusionCfg.z;
  u.completionActive = u_diffusionCfg.w;
  u.completionFillProgress = u_completion.x;
  u.completionEffectHighlight = u_completion.y;
  u.completionDarkening = u_completion.z;
  u.completionSmokeOpacity = u_completion.w;
  u.quantumWeights = u_quantumWeights;
  u.quantumClock = u_quantumClock;
  u.quantumEnabled = u_quantumEnabled;
  u.opacityStopPositions = u_opacityStopPositions;
  u.opacityStopOpacities = u_opacityStopOpacities;
  u.background = u_background;
  u.deepColor = u_deepColor;
  u.midColor = u_midColor;
  u.highlightColor = u_highlightColor;
  OUT_COLOR = activityStateSmokeLoopedSample(v_uv, u);
}`;
  }

  function buildOrbFragSource(isWebGL2) {
    const header = isWebGL2
      ? `#version 300 es
precision highp float;
in vec2 v_uv;
out vec4 fragColor;
#define OUT_COLOR fragColor
#define SAFE_FWIDTH(x) fwidth(x)
`
      : `precision highp float;
varying vec2 v_uv;
#define OUT_COLOR gl_FragColor
#define SAFE_FWIDTH(x) 0.022
`;

    return `${header}
uniform vec2 u_size;
uniform vec4 u_p0; // x: time, y: speed, z: radius, w: zoom
uniform vec4 u_p1; // x: warp, y: ridgeAmt, z: sharp, w: shade
uniform vec4 u_p2; // x: sheen, y: gloss, z: shellMidAlpha, w: shellEdgeAlpha
uniform vec4 u_p3; // x: exposure, y: style, z: edgeSoftness, w: edgeGlow
uniform vec4 u_p4; // x: glassEnabled, y: glassOpacity, z: contourDeform, w: chromaticShift
uniform vec4 u_colorA;
uniform vec4 u_colorB;
uniform vec4 u_colorC;
uniform vec4 u_colorD;
uniform vec4 u_highlightColor;
uniform vec4 u_shellInner;
uniform vec4 u_shellMid;
uniform vec4 u_shellEdge;
uniform vec4 u_sheenColor;
uniform vec4 u_specColor;
uniform vec4 u_canvasColor;
uniform vec4 u_glowColor;
uniform vec4 u_completion; // x: amount, y: phase, z: cardCompletion, w: unused

const float GL_CLEAR_EA = 0.995;
const float GL_CLEAR_EB = 1.04;

float safePow(float x, float y) {
  return x <= 0.0 ? 0.0 : pow(x, y);
}

float mfEdgeD(float soft) {
  return soft - 0.005;
}

vec3 mfEdgeGlow(vec3 col, vec2 uv, vec2 ctr, float rad, float soft, float glow, vec3 glowRGB) {
  if (glow <= 0.0) { return col; }
  float r = length(uv - ctr);
  float outside = smoothstep(rad - max(soft, 0.0005), rad + max(soft, 0.0005), r);
  return col + glowRGB * (glow * exp(-max(r - rad, 0.0) * 11.0) * outside);
}

vec2 glsRotate(vec2 p, float angle) {
  float c = cos(angle);
  float s = sin(angle);
  return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

vec3 glsFinishPresetFluid(vec3 colorIn, vec2 p) {
  float shade = u_p1.w;
  vec3 color = mix(colorIn, u_highlightColor.xyz, shade * 0.22 * smoothstep(0.15, 1.15, dot(p, vec2(-0.32, 0.78))));
  color *= 1.0 - shade * 0.34 * smoothstep(-0.1, 1.2, dot(p, vec2(0.45, -0.62)));
  color *= 1.0 - shade * 0.22 * smoothstep(0.72, 1.08, length(p));
  return clamp(color, vec3(0.0), vec3(1.0));
}

vec2 glsSiriBand(
  vec2 q,
  float drift,
  float phaseOffset,
  float amplitude,
  float mainY,
  float envelope,
  float softness
) {
  float y = (amplitude * envelope) * sin(q.x + drift + phaseOffset);
  float distToLine = abs(q.y - y);
  float line = 0.018 / (sqrt(distToLine * distToLine + softness * softness) + 0.026);
  float bandDist = max(0.0, max(q.y - max(mainY, y), min(mainY, y) - q.y));
  float band = 0.018 / (bandDist + 0.075);
  return vec2(line, band);
}

// Style 9: MeonActivityOrbView authentic Siri-ribbon liquid glass core
vec3 glsSiriFluid(vec2 p, float t) {
  float scale = 0.74 + u_p0.w * 0.34;
  vec2 q = p / scale;
  float envelopeBase = cos(1.5707964 * min(abs(0.9 * q.x), 1.0));
  float envelope = envelopeBase * envelopeBase;
  float low = 0.5 + 0.5 * cos(t * 0.37);
  float mid = 0.5 + 0.5 * sin(t * 0.51 + 1.2);
  float high = 0.5 + 0.5 * cos(t * 0.73 + 2.1);
  float drift = t * 2.4;
  float ridgeAmt = u_p1.y;
  float warp = u_p1.x;
  float mainAmplitude = (0.25 + ridgeAmt * 0.075) + low * 0.018;
  float bandAmplitude = mainAmplitude + mid * 0.025 + high * 0.018;
  float mainY = (mainAmplitude * envelope) * sin(q.x * 1.1 + drift);

  float foldAmount = clamp(u_completion.x * u_completion.y * u_completion.z, 0.0, 1.0);
  if (foldAmount > 0.0) {
    float x = clamp(p.x, -0.43, 0.44) + 0.12;
    float down = -0.97 * x;
    float up = 1.11 * x;
    float checkY = -0.28 + 0.5 * (down + up + sqrt((down - up) * (down - up) + 0.0036));
    float overhang = max(-0.43 - p.x, p.x - 0.44);
    float ends = 1.0 - smoothstep(-0.014, 0.067, overhang);
    q.y -= foldAmount * checkY / scale;
    mainY *= 1.0 - foldAmount;
    bandAmplitude *= 1.0 - 0.96 * foldAmount;
    envelope = mix(envelope, ends, foldAmount);
  }

  float separation = (1.85 + warp * 0.2) + mid * 0.28;
  float softness = (0.035 + (1.0 - ridgeAmt) * 0.018) + mid * 0.006;

  vec2 b0 = glsSiriBand(q, drift, -separation, bandAmplitude, mainY, envelope, softness);
  vec2 b1 = glsSiriBand(q, drift, -separation * 0.34, bandAmplitude, mainY, envelope, softness);
  vec2 b2 = glsSiriBand(q, drift, separation * 0.34, bandAmplitude, mainY, envelope, softness);
  vec2 b3 = glsSiriBand(q, drift, separation, bandAmplitude, mainY, envelope, softness);

  float w0 = b0.x + b0.y;
  float w1 = b1.x + b1.y;
  float w2 = b2.x + b2.y;
  float w3 = b3.x + b3.y;
  float total = w0 + w1 + w2 + w3;
  float d0 = w0 * w0;
  float d1 = w1 * w1;
  float d2 = w2 * w2;
  float d3 = w3 * w3;
  float domTotal = max(d0 + d1 + d2 + d3, 0.0001);

  vec3 spectral = (u_colorA.xyz * d0 + u_colorC.xyz * d1 + u_colorB.xyz * d2 + u_colorD.xyz * d3) / domTotal;
  float energy = (1.0 - exp(-total * 0.58)) * envelope;
  float mainDist = abs(q.y - mainY);
  float whiteCore = exp(-(mainDist * mainDist) / 0.0028) * envelope;
  vec3 atmosphere = mix(u_colorD.xyz, u_colorB.xyz, smoothstep(-0.7, 0.7, q.y)) * 0.018;

  vec3 color = atmosphere + spectral * energy * 1.14;
  color += (u_highlightColor.xyz * whiteCore) * mix(0.18 + 0.1 * low, 0.84, foldAmount);
  color = color / (vec3(1.0) + color * 0.18);
  return glsFinishPresetFluid(color, p);
}

// Style 22: Chromatic Metal Liquid (available via opts.style = 22)
vec3 lqRamp4(float v, vec3 cA, vec3 cB, vec3 cC, vec3 cD) {
  vec3 c = mix(cA, cB, smoothstep(0.0, 0.45, v));
  c = mix(c, cC, smoothstep(0.38, 0.72, v));
  c = mix(c, cD, smoothstep(0.68, 1.0, v));
  return c;
}

float glsChromaticMetalPhase(vec2 p, float t) {
  float angle = 65.0 * 0.01745329252;
  float scale = 0.77;
  float stretch = mix(0.48, 1.58, 0.23);
  vec2 q = glsRotate(p / scale, angle);
  q = vec2(q.x / stretch, q.y * stretch);
  float cycle = t * 0.46;
  q.x += sin(q.y * 1.86 - cycle) * 0.095;
  q.x += sin((q.x + q.y) * 1.28 + cycle * 2.0 + 1.4) * 0.045;
  q.y += sin(q.x * 1.52 + cycle + 0.8) * 0.07;
  float repeats = 2.0;
  return q.x * repeats * 2.18
    + sin(q.y * (1.3 + repeats * 0.26) - cycle) * 0.56
    + sin((q.x - q.y) * 1.34 + cycle * 2.0 + 1.7) * 0.27
    + sin((q.x * 0.72 + q.y) * 2.1 - cycle * 3.0 + 0.35) * 0.11
    + sin(cycle) * 0.1
    + sin(cycle * 3.0 + 0.7) * 0.035
    + cycle;
}

float glsChromaticMetalTone(float phase) {
  float wave = 0.5 + 0.5 * cos(phase);
  float roughness = 0.22;
  float depth = 0.25;
  float edge = 0.025 + roughness * 0.18;
  float broadRefl = smoothstep(0.5 - edge, 0.5 + edge, wave);
  float hardRefl = safePow(wave, mix(13.0, 4.0, roughness));
  float blackFold = safePow(1.0 - wave, mix(9.0, 3.0, roughness));
  float body = mix(wave, broadRefl, 0.2 + depth * 0.3);
  return clamp(0.018 + body * (0.46 + depth * 0.12) + hardRefl * (0.3 + depth * 0.42) - blackFold * (0.07 + depth * 0.11), 0.0, 1.0);
}

vec3 glsChromaticMetalSample(vec2 p, float t) {
  float phase = glsChromaticMetalPhase(p, t);
  vec2 brushP = glsRotate(p / 0.77, 65.0 * 0.01745329252);
  float brushed = sin(brushP.y * 146.0 + sin(brushP.x * 11.0) * 0.58)
    + 0.48 * sin(brushP.y * 317.0 - brushP.x * 5.0);
  float tone = clamp(glsChromaticMetalTone(phase) + brushed * (0.004 + 0.22 * 0.014), 0.0, 1.0);
  return lqRamp4(tone, u_colorD.xyz, u_colorB.xyz, u_colorC.xyz, u_colorA.xyz);
}

vec3 glsChromaticMetalFluid(vec2 p, float t) {
  vec2 splitDir = glsRotate(vec2(0.0, 1.0), 65.0 * 0.01745329252);
  vec2 split = splitDir * u_p4.w * 0.045;
  vec3 redS = glsChromaticMetalSample(p + split, t);
  vec3 neut = glsChromaticMetalSample(p, t);
  vec3 blueS = glsChromaticMetalSample(p - split, t);
  vec3 optical = vec3(redS.x, neut.y, blueS.z);
  float fringe = clamp(length(optical - neut) * 4.0, 0.0, 1.0);
  vec3 color = mix(neut, optical, clamp(u_p4.w * (0.72 + fringe * 0.28), 0.0, 1.0));
  float centerTone = glsChromaticMetalTone(glsChromaticMetalPhase(p, t));
  float glint = safePow(centerTone, mix(12.0, 5.0, 0.22));
  color = mix(color, u_highlightColor.xyz, glint * 0.25 * 0.06);
  float radial2 = clamp(dot(p, p), 0.0, 1.0);
  vec3 nrm = normalize(vec3(p, sqrt(max(1.0 - radial2, 0.0))));
  float key = safePow(max(dot(nrm, normalize(vec3(-0.48, 0.62, 0.62))), 0.0), mix(7.0, 3.0, 0.22));
  float fill = safePow(max(dot(nrm, normalize(vec3(0.7, -0.34, 0.63))), 0.0), mix(10.0, 4.0, 0.22));
  float limb = 1.0 - nrm.z;
  float fresnel = safePow(limb, 3.0);
  float rim = safePow(limb, 10.0);
  color *= 0.86 + nrm.z * 0.14;
  color = mix(color, u_highlightColor.xyz, key * (0.05 + 0.25 * 0.13));
  color = mix(color, u_colorC.xyz, fill * (0.025 + 0.25 * 0.07));
  color = mix(color, u_colorD.xyz, fresnel * (0.12 + 0.25 * 0.15));
  color = mix(color, u_highlightColor.xyz, rim * (0.035 + 0.25 * 0.055));
  return glsFinishPresetFluid(color, p);
}

vec3 glsPresetFluid(vec2 p, int style, float t) {
  if (style == 22) {
    return glsChromaticMetalFluid(p, t);
  }
  return glsSiriFluid(p, t);
}

vec3 glsOver(vec3 dst, vec3 src, float a) {
  float k = clamp(a, 0.0, 1.0);
  return src * k + dst * (1.0 - k);
}

float glsRefractionProfile(float t) {
  float depth = clamp(t, 0.0, 1.0);
  float circular = sqrt(max(1.0 - (1.0 - depth) * (1.0 - depth), 0.0));
  return 1.0 - circular;
}

float glsHighlightLobe(vec2 normal, vec2 direction, float cut, float power) {
  float angular = clamp((dot(normal, direction) - cut) / max(1.0 - cut, 0.001), 0.0, 1.0);
  return safePow(angular, power);
}

vec2 glsContourWave(float angle, float t) {
  float wave = sin(angle * 3.0 + t * 0.62) * 0.52
    + sin(angle * 5.0 - t * 0.41 + 1.7) * 0.31
    + sin(angle * 2.0 + t * 0.23 + 3.1) * 0.17;
  float slope = cos(angle * 3.0 + t * 0.62) * 1.56
    + cos(angle * 5.0 - t * 0.41 + 1.7) * 1.55
    + cos(angle * 2.0 + t * 0.23 + 3.1) * 0.34;
  return vec2(wave, slope);
}

float glsContourScale(vec2 uv, float t, float amount) {
  if (amount <= 0.0) { return 1.0; }
  float angle = (abs(uv.x) + abs(uv.y)) < 1e-6 ? 0.0 : atan(uv.y, uv.x);
  vec2 w = glsContourWave(angle, t);
  float strength = u_p3.y >= 18.5 ? 0.11 : (u_p3.y >= 15.5 ? 0.16 : 0.09);
  return 1.0 + clamp(amount, 0.0, 1.0) * strength * w.x;
}

vec2 glsContourNormal(vec2 uv, float rad, float t, float amount) {
  float dist = length(uv);
  if (dist <= 0.0001) { return vec2(0.0); }
  vec2 radial = uv / dist;
  if (amount <= 0.0) { return radial; }
  float angle = (abs(uv.x) + abs(uv.y)) < 1e-6 ? 0.0 : atan(uv.y, uv.x);
  vec2 w = glsContourWave(angle, t);
  float strength = u_p3.y >= 18.5 ? 0.11 : (u_p3.y >= 15.5 ? 0.16 : 0.09);
  float slope = clamp(amount, 0.0, 1.0) * strength * w.y;
  vec2 tangent = vec2(-radial.y, radial.x);
  return normalize(radial - tangent * ((rad * slope) / dist));
}

float consoleRippleEdgeHalfWidth(float contourRadius) {
  vec2 safeSize = max(u_size, vec2(1.0, 1.0));
  float pixelWidth = 2.0 / max(min(safeSize.x, safeSize.y) * contourRadius, 1.0);
  return max(0.01 + mfEdgeD(u_p3.z), 1.5 * pixelWidth);
}

float qvCheckSegment(vec2 p, vec2 a, vec2 b) {
  vec2 edge = b - a;
  float t = clamp(dot(p - a, edge) / max(dot(edge, edge), 1e-6), 0.0, 1.0);
  return length(p - a - edge * t);
}

vec3 qvCompletionLight(vec3 base, vec2 p) {
  float amount = clamp(u_completion.x, 0.0, 1.0);
  if (amount < 0.001 || u_completion.z > 0.5) { return base; }
  float phase = u_completion.y;
  float check = smoothstep(0.25, 0.35, phase)
    * (1.0 - smoothstep(0.85, 0.975, phase)) * amount;
  vec2 joint = vec2(-0.12, -0.28);
  float dist = min(
    qvCheckSegment(p, vec2(-0.43, 0.02), joint),
    qvCheckSegment(p, joint, vec2(0.44, 0.34))
  );
  float aa = max(SAFE_FWIDTH(dist), 0.008);
  float stroke = 1.0 - smoothstep(0.075 - aa, 0.075 + aa, dist);
  float glow = exp(-dist * dist / 0.018) * 0.24;
  float inside = 1.0 - smoothstep(0.72, 0.94, length(p));
  vec3 resting = u_colorA.xyz * (0.24 + 0.14 * (p.y + 1.0));
  vec3 color = mix(base, resting, check * inside);
  return mix(color, u_highlightColor.xyz, min(stroke * 0.94 + glow, 1.0) * check * inside);
}

vec4 orbGlassLiquidAnim(vec2 uv) {
  vec2 safeSize = max(u_size, vec2(1.0, 1.0));
  float rad = max(u_p0.z, 0.05);
  float t = u_p0.x * u_p0.y;
  float contourRad = rad * glsContourScale(uv, t, u_p4.z);
  float edgeHalfWidth = consoleRippleEdgeHalfWidth(contourRad);

  if (length(uv) > contourRad * (1.0 + edgeHalfWidth)) {
    vec3 g = mfEdgeGlow(vec3(0.0), uv, vec2(0.0), contourRad, u_p3.z, u_p3.w, u_glowColor.xyz);
    return vec4(clamp(g, vec3(0.0), vec3(1.0)), 1.0);
  }

  vec2 p = uv / contourRad;
  float pd = length(p);
  int styleInt = int(floor(u_p3.y + 0.5));
  float clearFa = 1.0 - smoothstep(GL_CLEAR_EA, GL_CLEAR_EB, pd);
  vec2 normal = glsContourNormal(uv, rad, t, u_p4.z);

  float edgeDepth = max(1.0 - pd, 0.0);
  float refractionWidth = 0.015 + 0.95 * clamp(u_p2.z, 0.0, 1.0);
  float refractionT = edgeDepth / max(refractionWidth, 0.001);
  float refractionProfile = safePow(glsRefractionProfile(refractionT), 0.68);
  float refractionAmount = 1.6 * clamp(u_p4.y, 0.0, 1.0) * refractionProfile;
  vec2 refractedP = p - normal * refractionAmount;

  vec3 fcol = vec3(0.0);
  if (clearFa > 0.0) {
    if (u_p4.x > 0.5) {
      float channelSplit = 0.14 * clamp(u_p2.y, 0.0, 2.0) * clamp(u_p4.y, 0.0, 1.0) * refractionProfile;
      vec3 cR = glsPresetFluid(refractedP - normal * channelSplit, styleInt, t);
      vec3 cG = glsPresetFluid(refractedP, styleInt, t);
      vec3 cB = glsPresetFluid(refractedP + normal * channelSplit, styleInt, t);
      fcol = vec3(cR.x, cG.y, cB.z);
    } else {
      fcol = glsPresetFluid(p, styleInt, t);
    }
  }

  float lum = dot(fcol, vec3(0.213, 0.715, 0.072));
  vec3 clearSat = clamp(vec3(lum) + (fcol - vec3(lum)) * 1.22, vec3(0.0), vec3(1.0));
  vec3 col = glsOver(u_canvasColor.xyz, clearSat, 0.99 * clearFa);

  if (u_p4.x > 0.5) {
    float surfaceWidth = 0.026 + 0.055 * clamp(u_p2.w, 0.0, 1.0);
    float surfaceBand = (1.0 - smoothstep(0.0, surfaceWidth, edgeDepth)) * clearFa;
    float opticalRim = safePow(surfaceBand, 1.8);
    col = glsOver(col, u_shellInner.xyz, opticalRim * u_p4.y * 0.45);

    vec2 coolDir = normalize(vec2(0.84, 0.54));
    vec2 warmDir = normalize(vec2(-0.62, -0.78));
    float coolLobe = glsHighlightLobe(normal, coolDir, -0.32, 1.8);
    float warmLobe = glsHighlightLobe(normal, warmDir, -0.28, 2.0);
    float dispersion = opticalRim * clamp(u_p2.y, 0.0, 2.0) * (0.8 + 0.8 * u_p2.w);
    col = glsOver(col, u_shellMid.xyz, dispersion * coolLobe);
    col = glsOver(col, u_shellEdge.xyz, dispersion * warmLobe);

    float edgeShadow = opticalRim * (0.015 + 0.15 * u_p2.w)
      * (0.15 + 0.85 * max(dot(normal, vec2(0.45, -0.89)), 0.0));
    col *= 1.0 - edgeShadow;

    vec2 keyDir = normalize(vec2(-0.68, 0.73));
    vec2 fillDir = normalize(vec2(0.74, -0.67));
    float key = opticalRim * glsHighlightLobe(normal, keyDir, 0.2, 2.8) * clamp(u_p2.x, 0.0, 2.0) * 1.4;
    float fill = opticalRim * glsHighlightLobe(normal, fillDir, 0.4, 3.6) * clamp(u_p2.x, 0.0, 2.0) * 1.0;
    col = glsOver(col, u_sheenColor.xyz, key);
    col = glsOver(col, u_specColor.xyz, fill);
  }

  col = clamp(col * max(u_p3.x, 0.0), vec3(0.0), vec3(1.0));
  vec3 finalCol = mfEdgeGlow(col, uv, vec2(0.0), contourRad, u_p3.z, u_p3.w, u_glowColor.xyz);
  return vec4(clamp(finalCol, vec3(0.0), vec3(1.0)), 1.0);
}

void main() {
  vec2 safeSize = max(u_size, vec2(1.0, 1.0));
  vec2 fc = v_uv * safeSize;
  vec2 uv = (2.0 * fc - safeSize) / max(min(safeSize.x, safeSize.y), 1.0);

  vec4 sampleCol = orbGlassLiquidAnim(uv);
  float rad = max(u_p0.z, 0.05);
  float t = u_p0.x * u_p0.y;
  float contourRad = rad * glsContourScale(uv, t, u_p4.z);
  float pd = length(uv) / max(contourRad, 1e-5);
  float edgeHalfWidth = consoleRippleEdgeHalfWidth(contourRad);
  float ballA = 1.0 - smoothstep(1.0 - edgeHalfWidth, 1.0 + edgeHalfWidth, pd);
  float lum = max(sampleCol.x, max(sampleCol.y, sampleCol.z));

  vec2 q = (2.0 * fc - safeSize) / safeSize;
  float fitEnd = 1.0;
  float fitFeather = 2.0 / max(min(safeSize.x, safeSize.y), 1.0);
  float fitStart = min(mix(contourRad, fitEnd, 0.5), fitEnd - fitFeather);
  float fit = 1.0 - smoothstep(fitStart, fitEnd, max(abs(q.x), abs(q.y)));

  float alpha = (u_p3.w > 0.0) ? max(ballA, lum) : ballA;
  float outAlpha = clamp(alpha, 0.0, 1.0) * fit;
  vec3 rgb = qvCompletionLight(sampleCol.xyz, uv / rad);
  OUT_COLOR = vec4(rgb * outAlpha, outAlpha);
}`;
  }

  /* ========================================================================
     Shared Single-Context WebGL2 / WebGL1 Offscreen Engine
     ======================================================================== */

  const sharedGPU = {
    initialized: false,
    backend: 'canvas2d', // 'webgl2' | 'webgl1' | 'canvas2d'
    canvas: null,
    gl: null,
    vbo: null,
    vao: null,
    taskProg: null,
    taskLocs: null,
    orbProg: null,
    orbLocs: null,
    contextLost: false,
    lastError: null
  };

  function compileShader(gl, type, source) {
    const shader = gl.createShader(type);
    if (!shader) return null;
    gl.shaderSource(shader, source);
    gl.compileShader(shader);
    if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) {
      const info = gl.getShaderInfoLog(shader) || 'Unknown shader compile error';
      sharedGPU.lastError = info;
      gl.deleteShader(shader);
      return null;
    }
    return shader;
  }

  function linkProgram(gl, vertSrc, fragSrc, uniformNames) {
    const vs = compileShader(gl, gl.VERTEX_SHADER, vertSrc);
    if (!vs) return null;
    const fs = compileShader(gl, gl.FRAGMENT_SHADER, fragSrc);
    if (!fs) {
      gl.deleteShader(vs);
      return null;
    }
    const prog = gl.createProgram();
    if (!prog) {
      gl.deleteShader(vs);
      gl.deleteShader(fs);
      return null;
    }
    gl.attachShader(prog, vs);
    gl.attachShader(prog, fs);
    gl.bindAttribLocation(prog, 0, 'a_pos');
    gl.linkProgram(prog);
    gl.deleteShader(vs);
    gl.deleteShader(fs);

    if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
      sharedGPU.lastError = gl.getProgramInfoLog(prog) || 'Unknown program link error';
      gl.deleteProgram(prog);
      return null;
    }

    const locs = Object.create(null);
    for (let i = 0; i < uniformNames.length; i++) {
      locs[uniformNames[i]] = gl.getUniformLocation(prog, uniformNames[i]);
    }
    return { prog, locs };
  }

  const TASK_UNIFORM_NAMES = [
    'u_resolution',
    'u_timing',
    'u_physics',
    'u_diffusionCfg',
    'u_completion',
    'u_quantumWeights',
    'u_quantumClock',
    'u_quantumEnabled',
    'u_opacityStopPositions',
    'u_opacityStopOpacities',
    'u_background',
    'u_deepColor',
    'u_midColor',
    'u_highlightColor'
  ];

  const ORB_UNIFORM_NAMES = [
    'u_size',
    'u_p0',
    'u_p1',
    'u_p2',
    'u_p3',
    'u_p4',
    'u_colorA',
    'u_colorB',
    'u_colorC',
    'u_colorD',
    'u_highlightColor',
    'u_shellInner',
    'u_shellMid',
    'u_shellEdge',
    'u_sheenColor',
    'u_specColor',
    'u_canvasColor',
    'u_glowColor',
    'u_completion'
  ];

  function buildGPUResources(gl, isWebGL2) {
    const vbo = gl.createBuffer();
    if (!vbo) return false;
    gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
    gl.bufferData(
      gl.ARRAY_BUFFER,
      new Float32Array([-1, -1, 3, -1, -1, 3]),
      gl.STATIC_DRAW
    );

    let vao = null;
    if (isWebGL2 && typeof gl.createVertexArray === 'function') {
      vao = gl.createVertexArray();
      gl.bindVertexArray(vao);
      gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
      gl.enableVertexAttribArray(0);
      gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
      gl.bindVertexArray(null);
    }

    const vertSrc = isWebGL2 ? VERT_300 : VERT_100;
    const taskRes = linkProgram(gl, vertSrc, buildTaskFragSource(isWebGL2), TASK_UNIFORM_NAMES);
    const orbRes = linkProgram(gl, vertSrc, buildOrbFragSource(isWebGL2), ORB_UNIFORM_NAMES);

    if (!taskRes || !orbRes) {
      if (taskRes) gl.deleteProgram(taskRes.prog);
      if (orbRes) gl.deleteProgram(orbRes.prog);
      if (vao) gl.deleteVertexArray(vao);
      gl.deleteBuffer(vbo);
      return false;
    }

    sharedGPU.vbo = vbo;
    sharedGPU.vao = vao;
    sharedGPU.taskProg = taskRes.prog;
    sharedGPU.taskLocs = taskRes.locs;
    sharedGPU.orbProg = orbRes.prog;
    sharedGPU.orbLocs = orbRes.locs;
    return true;
  }

  function ensureGPU() {
    if (sharedGPU.initialized) {
      return !sharedGPU.contextLost && sharedGPU.backend !== 'canvas2d';
    }
    sharedGPU.initialized = true;

    const offscreen = document.createElement('canvas');
    offscreen.width = 512;
    offscreen.height = 192;
    sharedGPU.canvas = offscreen;

    const ctxAttrs = {
      alpha: true,
      antialias: false,
      depth: false,
      stencil: false,
      premultipliedAlpha: true,
      preserveDrawingBuffer: false,
      powerPreference: 'low-power'
    };

    let gl = null;
    let isWebGL2 = false;

    try {
      gl = offscreen.getContext('webgl2', ctxAttrs);
      if (gl) {
        isWebGL2 = true;
      }
    } catch (_) {
      gl = null;
    }

    if (gl && !buildGPUResources(gl, true)) {
      gl = null;
      isWebGL2 = false;
    }

    if (!gl) {
      // Fallback to WebGL1 on a fresh offscreen canvas (a canvas bound to webgl2 cannot switch context type)
      const offscreen1 = document.createElement('canvas');
      offscreen1.width = 512;
      offscreen1.height = 192;
      try {
        gl =
          offscreen1.getContext('webgl', ctxAttrs) ||
          offscreen1.getContext('experimental-webgl', ctxAttrs);
      } catch (_) {
        gl = null;
      }
      if (gl && buildGPUResources(gl, false)) {
        sharedGPU.canvas = offscreen1;
        isWebGL2 = false;
      } else {
        gl = null;
      }
    }

    if (!gl) {
      sharedGPU.backend = 'canvas2d';
      sharedGPU.gl = null;
      return false;
    }

    sharedGPU.gl = gl;
    sharedGPU.backend = isWebGL2 ? 'webgl2' : 'webgl1';

    sharedGPU.canvas.addEventListener(
      'webglcontextlost',
      (e) => {
        e.preventDefault();
        sharedGPU.contextLost = true;
      },
      false
    );

    sharedGPU.canvas.addEventListener(
      'webglcontextrestored',
      () => {
        sharedGPU.contextLost = false;
        const ok = buildGPUResources(sharedGPU.gl, sharedGPU.backend === 'webgl2');
        if (!ok) {
          sharedGPU.backend = 'canvas2d';
        } else {
          renderAllVisibleImmediate();
        }
      },
      false
    );

    return true;
  }

  function prepareViewport(w, h) {
    const offscreen = sharedGPU.canvas;
    const gl = sharedGPU.gl;
    if (offscreen.width < w || offscreen.height < h) {
      offscreen.width = Math.max(offscreen.width, Math.min(1280, w));
      offscreen.height = Math.max(offscreen.height, Math.min(768, h));
    }
    const vy = offscreen.height - h;
    gl.enable(gl.SCISSOR_TEST);
    gl.disable(gl.BLEND);
    gl.disable(gl.DEPTH_TEST);
    gl.viewport(0, vy, w, h);
    gl.scissor(0, vy, w, h);
    gl.clearColor(0, 0, 0, 0);
    gl.clear(gl.COLOR_BUFFER_BIT);
  }

  function drawFullscreenTriangle(gl) {
    if (sharedGPU.vao) {
      gl.bindVertexArray(sharedGPU.vao);
      gl.drawArrays(gl.TRIANGLES, 0, 3);
      gl.bindVertexArray(null);
    } else {
      gl.bindBuffer(gl.ARRAY_BUFFER, sharedGPU.vbo);
      gl.enableVertexAttribArray(0);
      gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
      gl.drawArrays(gl.TRIANGLES, 0, 3);
    }
  }

  /* ========================================================================
     High-Fidelity Canvas2D Fallback Renderer (Zero Black Screen Guarantee)
     ======================================================================== */

  function rgbCss(vec, alpha) {
    const r = Math.round(clamp(vec[0], 0, 1) * 255);
    const g = Math.round(clamp(vec[1], 0, 1) * 255);
    const b = Math.round(clamp(vec[2], 0, 1) * 255);
    return `rgba(${r},${g},${b},${clamp(alpha, 0, 1).toFixed(3)})`;
  }

  function drawTaskCanvas2D(inst, w, h) {
    const ctx = inst.ctx2d;
    const front = inst.fullSurface ? 1.0 : clamp(inst.smoothedFront, 0.08, 0.95);
    const frontX = w * front;
    const t = inst.fieldTime;
    const style = inst.style;
    const energy = inst.smoothedEnergy;
    const op = inst.smoothedSmokeOpacity;

    ctx.clearRect(0, 0, w, h);
    ctx.save();
    ctx.globalAlpha = op;

    // Base dark obsidian wash
    const bgGrad = ctx.createLinearGradient(0, 0, w, 0);
    bgGrad.addColorStop(0, 'rgba(19,16,25,0.52)');
    bgGrad.addColorStop(clamp(front, 0.1, 0.95), 'rgba(19,16,25,0.92)');
    bgGrad.addColorStop(1, 'rgba(19,16,25,0.96)');
    ctx.fillStyle = bgGrad;
    ctx.fillRect(0, 0, w, h);

    // Core luminous field
    const fillGrad = ctx.createLinearGradient(0, 0, Math.max(frontX * 1.15, 1), 0);
    fillGrad.addColorStop(0, rgbCss(inst.smoothedDeep, 0.55 * energy));
    fillGrad.addColorStop(0.68, rgbCss(inst.smoothedMid, 0.72 * energy));
    fillGrad.addColorStop(0.92, rgbCss(inst.smoothedHighlight, 0.50 * energy));
    fillGrad.addColorStop(1, rgbCss(inst.smoothedDeep, 0));
    ctx.fillStyle = fillGrad;
    ctx.fillRect(0, 0, w, h);

    ctx.globalCompositeOperation = 'lighter';

    if (style === 1) {
      // Diamond Front
      const rows = clamp(Math.round(h / 13), 5, 9);
      const cell = h / rows;
      const cols = Math.ceil(w / cell) + 1;
      for (let c = 0; c < cols; c++) {
        const cx = (c + 0.5) * cell;
        if (cx > frontX + cell) break;
        const fade = clamp(1 - (cx - frontX * 0.88) / (cell * 2.2), 0, 1);
        for (let r = 0; r < rows; r++) {
          const cy = (r + (c % 2 ? 0.5 : 0) + 0.5) * cell;
          const s = cell * 0.34 * (0.8 + 0.2 * Math.sin(t * 2.5 + c * 1.3 + r * 2.1));
          ctx.fillStyle = rgbCss(cx > frontX - cell * 1.6 ? inst.smoothedHighlight : inst.smoothedMid, 0.48 * fade);
          ctx.beginPath();
          ctx.moveTo(cx, cy - s);
          ctx.lineTo(cx + s, cy);
          ctx.lineTo(cx, cy + s);
          ctx.lineTo(cx - s, cy);
          ctx.closePath();
          ctx.fill();
        }
      }
    } else if (style === 2) {
      // Quantum Noise micro-particles
      const step = Math.max(4, Math.round(Math.min(w, h) / 18));
      for (let x = step * 0.5; x < frontX + step * 3; x += step) {
        const ratio = x / Math.max(frontX, 1);
        const fade = clamp(1 - (ratio - 0.72) / 0.35, 0, 1);
        if (fade <= 0.02) continue;
        for (let y = step * 0.5; y < h; y += step) {
          const hVal = Math.abs(Math.sin(x * 12.9898 + y * 78.233) * 43758.5453) % 1;
          if (hVal > fade * 0.85) continue;
          const tw = 0.35 + 0.65 * (0.5 + 0.5 * Math.sin(t * (2.4 + hVal * 2) + hVal * 6.28));
          ctx.fillStyle = rgbCss(tw > 0.78 ? inst.smoothedHighlight : inst.smoothedMid, tw * fade * 0.72);
          ctx.fillRect(x, y, Math.max(1.5, step * 0.34), Math.max(1.5, step * 0.34));
        }
      }
    } else if (style === 3) {
      // Slosh liquid wave crest
      ctx.beginPath();
      ctx.moveTo(0, 0);
      for (let y = 0; y <= h; y += 4) {
        const ny = y / Math.max(h, 1);
        const wave = Math.sin(ny * 6.9 - t * 1.4) * w * 0.026 + Math.sin(ny * 14.4 + t * 0.82) * w * 0.012;
        ctx.lineTo(frontX + wave, y);
      }
      ctx.lineTo(0, h);
      ctx.closePath();
      ctx.strokeStyle = rgbCss(inst.smoothedHighlight, 0.85);
      ctx.lineWidth = Math.max(2, w * 0.012);
      ctx.stroke();
    } else if (style === 4) {
      // Honeycomb hex cells
      const r = clamp(h / 9.5, 6, 14);
      const dx = r * 1.5;
      const dy = r * Math.sqrt(3);
      for (let c = 0; c * dx < frontX + r * 2; c++) {
        const cx = c * dx + r;
        const fade = clamp(1 - (cx - frontX * 0.86) / (r * 3), 0, 1);
        for (let row = -1; row * dy < h + dy; row++) {
          const cy = row * dy + (c % 2 ? dy * 0.5 : 0);
          ctx.strokeStyle = rgbCss(inst.smoothedHighlight, 0.45 * fade);
          ctx.lineWidth = 1;
          ctx.beginPath();
          for (let k = 0; k < 6; k++) {
            const a = (Math.PI / 3) * k;
            const px = cx + Math.cos(a) * r * 0.86;
            const py = cy + Math.sin(a) * r * 0.86;
            if (k === 0) ctx.moveTo(px, py);
            else ctx.lineTo(px, py);
          }
          ctx.closePath();
          ctx.stroke();
        }
      }
    } else if (style === 5) {
      // Fiber Threads
      const lanes = clamp(Math.floor(h / 5), 8, 22);
      for (let i = 0; i < lanes; i++) {
        const seed = (Math.sin(i * 19.31) * 43758.5) % 1;
        const laneFront = frontX + (seed - 0.5) * w * 0.08;
        const y0 = ((i + 0.5) / lanes) * h;
        ctx.strokeStyle = rgbCss(i % 3 === 0 ? inst.smoothedHighlight : inst.smoothedMid, 0.55);
        ctx.lineWidth = 1.25;
        ctx.beginPath();
        for (let x = 0; x <= laneFront; x += Math.max(6, w / 28)) {
          const y = y0 + Math.sin(x * 0.03 - t * (1.8 + Math.abs(seed)) + i) * (h / lanes) * 0.35;
          if (x === 0) ctx.moveTo(x, y);
          else ctx.lineTo(x, y);
        }
        ctx.stroke();
      }
    } else if (style === 6) {
      // Aurora Curtains
      for (let b = 0; b < 5; b++) {
        const cx = frontX * (0.18 + b * 0.2) + Math.sin(t * 0.9 + b * 1.4) * w * 0.05;
        const g = ctx.createRadialGradient(cx, h * 0.45, 2, cx, h * 0.5, h * 0.95);
        g.addColorStop(0, rgbCss(b === 4 ? inst.smoothedHighlight : inst.smoothedMid, 0.42));
        g.addColorStop(1, 'rgba(0,0,0,0)');
        ctx.fillStyle = g;
        ctx.fillRect(0, 0, w, h);
      }
    } else if (style === 7) {
      // Pulse Matrix bricks
      const rows = clamp(Math.floor(h / 9), 5, 11);
      const cellH = h / rows;
      const cellW = cellH * 1.5;
      const cols = Math.ceil(frontX / cellW) + 1;
      for (let r = 0; r < rows; r++) {
        const offset = ((t * (22 + (r % 3) * 14)) % cellW);
        for (let c = 0; c < cols; c++) {
          const x = c * cellW + offset - cellW;
          if (x > frontX) continue;
          const active = Math.sin(c * 3.7 + r * 7.1 + Math.floor(t * 2)) > -0.15;
          if (!active) continue;
          ctx.fillStyle = rgbCss(x > frontX - cellW * 1.4 ? inst.smoothedHighlight : inst.smoothedMid, 0.55);
          ctx.fillRect(x + 1.5, r * cellH + 1.5, cellW - 3, cellH - 3);
        }
      }
    } else {
      // Style 0: State Smoke soft drifting plumes
      for (let i = 0; i < 4; i++) {
        const px = frontX * (0.25 + i * 0.24) + Math.sin(t * 0.65 + i * 1.7) * w * 0.06;
        const py = h * (0.5 + 0.22 * Math.cos(t * 0.48 + i * 2.1));
        const rad = Math.max(h * 0.85, w * 0.16);
        const g = ctx.createRadialGradient(px, py, 0, px, py, rad);
        g.addColorStop(0, rgbCss(i === 3 ? inst.smoothedHighlight : inst.smoothedMid, 0.42 * energy));
        g.addColorStop(1, 'rgba(0,0,0,0)');
        ctx.fillStyle = g;
        ctx.fillRect(0, 0, w, h);
      }
    }

    ctx.restore();
  }

  function drawOrbCanvas2D(inst, w, h) {
    const ctx = inst.ctx2d;
    const cx = w * 0.5;
    const cy = h * 0.5;
    const r = Math.min(w, h) * 0.5 * inst.radius;
    const c = inst.cur;
    const t = inst.motionPhase;

    ctx.clearRect(0, 0, w, h);
    ctx.save();
    ctx.beginPath();
    ctx.arc(cx, cy, r, 0, Math.PI * 2);
    ctx.clip();

    // Obsidian glass sphere base (opaque core inside sphere mask)
    ctx.fillStyle = '#030409';
    ctx.fillRect(0, 0, w, h);
    const base = ctx.createRadialGradient(cx - r * 0.25, cy - r * 0.3, r * 0.05, cx, cy, r);
    base.addColorStop(0, rgbCss(c.secondary, 0.72));
    base.addColorStop(0.55, rgbCss(c.primary, 0.88));
    base.addColorStop(1, 'rgba(3,4,9,0.95)');
    ctx.fillStyle = base;
    ctx.fillRect(0, 0, w, h);

    // Flowing Siri-like luminous ribbon wave
    ctx.globalCompositeOperation = 'lighter';
    for (let k = -1; k <= 1; k++) {
      ctx.beginPath();
      for (let i = 0; i <= 28; i++) {
        const u = (i / 28) * 2 - 1;
        const env = Math.pow(Math.cos(Math.min(Math.abs(u * 0.9), 1) * Math.PI * 0.5), 2);
        const yOff = Math.sin(u * 2.2 + t * 2.2 + k * 0.85) * r * 0.34 * env;
        const px = cx + u * r * 0.92;
        const py = cy + yOff;
        if (i === 0) ctx.moveTo(px, py);
        else ctx.lineTo(px, py);
      }
      ctx.strokeStyle = rgbCss(k === 0 ? c.highlight : k < 0 ? c.accent : c.upperHighlight, k === 0 ? 0.85 : 0.55);
      ctx.lineWidth = Math.max(1.2, r * (k === 0 ? 0.14 : 0.22));
      ctx.stroke();
    }

    // Checkmark on completed state
    if (c.completionAmount > 0.35 && inst.checkmark) {
      ctx.globalCompositeOperation = 'source-over';
      ctx.strokeStyle = rgbCss(c.highlight, 0.95 * c.completionAmount);
      ctx.lineWidth = Math.max(1.5, r * 0.14);
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';
      ctx.beginPath();
      ctx.moveTo(cx - r * 0.42, cy - r * 0.02);
      ctx.lineTo(cx - r * 0.11, cy + r * 0.28);
      ctx.lineTo(cx + r * 0.43, cy - r * 0.33);
      ctx.stroke();
    }

    // Specular glass rim highlight
    ctx.globalCompositeOperation = 'source-over';
    const rim = ctx.createLinearGradient(cx - r, cy - r, cx + r, cy + r);
    rim.addColorStop(0, 'rgba(255,255,255,0.55)');
    rim.addColorStop(0.35, rgbCss(c.accent, 0.28));
    rim.addColorStop(0.75, rgbCss(c.secondary, 0.22));
    rim.addColorStop(1, 'rgba(255,255,255,0.30)');
    ctx.strokeStyle = rim;
    ctx.lineWidth = Math.max(1.2, r * 0.09);
    ctx.beginPath();
    ctx.arc(cx, cy, r - ctx.lineWidth * 0.5, 0, Math.PI * 2);
    ctx.stroke();

    ctx.restore();
  }

  /* ========================================================================
     Canvas Sizing, Visibility, Shared Clock & Reduced-Motion Scheduler
     ======================================================================== */

  const instances = new Set();
  const canvasToInstance = new WeakMap();
  let instanceSeedCounter = 0;

  let reducedMotion = false;
  const reducedMotionMQ =
    typeof window !== 'undefined' && typeof window.matchMedia === 'function'
      ? window.matchMedia('(prefers-reduced-motion: reduce)')
      : null;

  if (reducedMotionMQ) {
    reducedMotion = !!reducedMotionMQ.matches;
    const onMotionChange = (e) => {
      reducedMotion = !!e.matches;
      if (reducedMotion) {
        stopLoop();
        renderAllVisibleImmediate();
      } else {
        scheduleLoopIfNeeded();
      }
    };
    if (typeof reducedMotionMQ.addEventListener === 'function') {
      reducedMotionMQ.addEventListener('change', onMotionChange);
    } else if (typeof reducedMotionMQ.addListener === 'function') {
      reducedMotionMQ.addListener(onMotionChange);
    }
  }

  const intersectionObserver =
    typeof IntersectionObserver === 'function'
      ? new IntersectionObserver(
          (entries) => {
            for (let i = 0; i < entries.length; i++) {
              const entry = entries[i];
              const inst = canvasToInstance.get(entry.target);
              if (!inst || inst.destroyed) continue;
              const wasVisible = inst.inViewport;
              inst.inViewport = entry.isIntersecting;
              if (inst.inViewport && !wasVisible) {
                inst.dirty = true;
                if (reducedMotion) {
                  renderInstance(inst, 0);
                } else {
                  scheduleLoopIfNeeded();
                }
              }
            }
          },
          { rootMargin: '80px 0px', threshold: 0 }
        )
      : null;

  const resizeObserver =
    typeof ResizeObserver === 'function'
      ? new ResizeObserver((entries) => {
          for (let i = 0; i < entries.length; i++) {
            const inst = canvasToInstance.get(entries[i].target);
            if (!inst || inst.destroyed) continue;
            if (syncCanvasSize(inst)) {
              inst.dirty = true;
              if (reducedMotion || !rafId) {
                renderInstance(inst, 0);
              }
            }
          }
        })
      : null;

  function syncCanvasSize(inst) {
    const canvas = inst.canvas;
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const rect = canvas.getBoundingClientRect();
    let pxW = 0;
    let pxH = 0;

    if (rect.width >= 1 && rect.height >= 1) {
      pxW = Math.max(1, Math.min(1280, Math.round(rect.width * dpr)));
      pxH = Math.max(1, Math.min(768, Math.round(rect.height * dpr)));
    } else if (canvas.clientWidth >= 1 && canvas.clientHeight >= 1) {
      pxW = Math.max(1, Math.min(1280, Math.round(canvas.clientWidth * dpr)));
      pxH = Math.max(1, Math.min(768, Math.round(canvas.clientHeight * dpr)));
    } else {
      // Check if hidden via display:none; otherwise allow explicit attribute dimensions (e.g. off-DOM tests)
      let isDisplayNone = false;
      if (canvas.isConnected && typeof window.getComputedStyle === 'function') {
        try {
          isDisplayNone = window.getComputedStyle(canvas).display === 'none';
        } catch (_) {
          isDisplayNone = false;
        }
      }
      if (!isDisplayNone && canvas.width >= 1 && canvas.height >= 1) {
        pxW = Math.min(1280, canvas.width);
        pxH = Math.min(768, canvas.height);
      }
    }

    if (pxW < 1 || pxH < 1) {
      inst.width = 0;
      inst.height = 0;
      return false;
    }

    const changed = canvas.width !== pxW || canvas.height !== pxH || inst.width !== pxW || inst.height !== pxH;
    if (canvas.width !== pxW) canvas.width = pxW;
    if (canvas.height !== pxH) canvas.height = pxH;
    inst.width = pxW;
    inst.height = pxH;
    return changed;
  }

  let rafId = 0;
  let lastFrameMs = 0;

  function stopLoop() {
    if (rafId) {
      cancelAnimationFrame(rafId);
      rafId = 0;
    }
  }

  function hasActiveAnimatingInstance() {
    if (reducedMotion || (typeof document !== 'undefined' && document.hidden)) return false;
    for (const inst of instances) {
      if (!inst.destroyed && inst.inViewport && inst.canvas.isConnected) {
        return true;
      }
    }
    return false;
  }

  function scheduleLoopIfNeeded() {
    if (rafId) return;
    if (!hasActiveAnimatingInstance()) return;
    lastFrameMs = performance.now();
    rafId = requestAnimationFrame(tick);
  }

  function renderAllVisibleImmediate() {
    for (const inst of instances) {
      if (!inst.destroyed && inst.inViewport) {
        renderInstance(inst, 0);
      }
    }
  }

  function tick(nowMs) {
    rafId = 0;
    if (reducedMotion || (typeof document !== 'undefined' && document.hidden)) {
      return;
    }

    const dt = lastFrameMs > 0 ? clamp((nowMs - lastFrameMs) / 1000, 0, 0.1) : 1 / 60;
    lastFrameMs = nowMs;

    let anyVisible = false;
    for (const inst of instances) {
      if (inst.destroyed) continue;
      if (!inst.canvas.isConnected) continue;
      if (!inst.inViewport) continue;
      anyVisible = true;
      renderInstance(inst, dt);
    }

    if (anyVisible) {
      rafId = requestAnimationFrame(tick);
    }
  }

  if (typeof document !== 'undefined') {
    document.addEventListener('visibilitychange', () => {
      if (document.hidden) {
        stopLoop();
      } else {
        lastFrameMs = performance.now();
        scheduleLoopIfNeeded();
      }
    });
  }

  /* ========================================================================
     Per-Instance Step & Render Dispatch
     ======================================================================== */

  function renderInstance(inst, dt) {
    if (inst.destroyed) return;
    if (inst.width < 1 || inst.height < 1) {
      syncCanvasSize(inst);
      if (inst.width < 1 || inst.height < 1) return;
    }
    if (inst.kind === 'task') {
      stepAndDrawTask(inst, dt);
    } else {
      stepAndDrawOrb(inst, dt);
    }
    inst.dirty = false;
  }

  function stepAndDrawTask(inst, dt) {
    const prof = inst.profile;
    const snap = reducedMotion || dt <= 0;

    if (snap) {
      inst.smoothedDeep[0] = prof.deep[0];
      inst.smoothedDeep[1] = prof.deep[1];
      inst.smoothedDeep[2] = prof.deep[2];
      inst.smoothedMid[0] = prof.mid[0];
      inst.smoothedMid[1] = prof.mid[1];
      inst.smoothedMid[2] = prof.mid[2];
      inst.smoothedHighlight[0] = prof.highlight[0];
      inst.smoothedHighlight[1] = prof.highlight[1];
      inst.smoothedHighlight[2] = prof.highlight[2];
      inst.smoothedWeights[0] = prof.weights[0];
      inst.smoothedWeights[1] = prof.weights[1];
      inst.smoothedWeights[2] = prof.weights[2];
      inst.smoothedWeights[3] = prof.weights[3];
      inst.smoothedFront = inst.targetFront;
      inst.smoothedTurbulence = prof.turbulence;
      inst.smoothedEnergy = prof.energy;
      inst.smoothedDiffusion = prof.diffusion;
      inst.smoothedFailure = prof.failure;
      inst.smoothedCompletionFill = prof.isCompleted ? 1 : 0;
      inst.smoothedCompletionActive = prof.isCompleted ? 1 : 0;
      inst.smoothedCompletionHighlight = prof.completionHighlight;
      inst.smoothedSmokeOpacity = prof.smokeOpacity;
    } else {
      const blend = 1 - Math.exp(-dt * 9.5);
      lerpVec4(inst.smoothedDeep, prof.deep, blend);
      lerpVec4(inst.smoothedMid, prof.mid, blend);
      lerpVec4(inst.smoothedHighlight, prof.highlight, blend);
      lerpVec4(inst.smoothedWeights, prof.weights, blend);
      inst.smoothedFront += (inst.targetFront - inst.smoothedFront) * blend;
      inst.smoothedTurbulence += (prof.turbulence - inst.smoothedTurbulence) * blend;
      inst.smoothedEnergy += (prof.energy - inst.smoothedEnergy) * blend;
      inst.smoothedDiffusion += (prof.diffusion - inst.smoothedDiffusion) * blend;
      inst.smoothedFailure += (prof.failure - inst.smoothedFailure) * blend;
      const targetComp = prof.isCompleted ? 1 : 0;
      inst.smoothedCompletionFill += (targetComp - inst.smoothedCompletionFill) * blend;
      inst.smoothedCompletionActive += (targetComp - inst.smoothedCompletionActive) * blend;
      inst.smoothedCompletionHighlight += (prof.completionHighlight - inst.smoothedCompletionHighlight) * blend;
      inst.smoothedSmokeOpacity += (prof.smokeOpacity - inst.smoothedSmokeOpacity) * blend;

      const effectiveRate = Math.max(0.2, prof.rate);
      inst.fieldTime = wrapNonNegative(inst.fieldTime + dt * effectiveRate, 256.0);
      inst.effectTime = wrapNonNegative(inst.effectTime + dt * prof.rate, 256.0);
      inst.pulsePhase = wrapNonNegative(inst.pulsePhase + dt * effectiveRate * 2.2, Math.PI * 2);
      inst.quantumPosX = (inst.quantumPosX + prof.velocity[0] * dt) % (4096.0 * 2.35);
      inst.quantumPhase = wrapNonNegative(inst.quantumPhase + prof.rate * dt, 256.0);
    }

    const w = inst.width;
    const h = inst.height;
    const frontPos = clamp(inst.smoothedFront, 0.08, 0.95);
    const pulse = 0.5 + 0.35 * Math.sin(inst.pulsePhase);

    if (ensureGPU()) {
      const gl = sharedGPU.gl;
      const L = sharedGPU.taskLocs;
      prepareViewport(w, h);
      gl.useProgram(sharedGPU.taskProg);

      gl.uniform2f(L.u_resolution, w, h);
      gl.uniform4f(L.u_timing, frontPos, pulse, inst.fieldTime, inst.effectTime);
      gl.uniform4f(L.u_physics, inst.smoothedTurbulence, inst.smoothedEnergy, inst.smoothedDiffusion, inst.style);
      gl.uniform4f(L.u_diffusionCfg, 1.55, 0.25, 0.01, inst.smoothedCompletionActive);
      gl.uniform4f(
        L.u_completion,
        inst.smoothedCompletionFill,
        inst.smoothedCompletionHighlight,
        0.0,
        inst.smoothedSmokeOpacity
      );
      gl.uniform4fv(L.u_quantumWeights, inst.smoothedWeights);
      gl.uniform4f(L.u_quantumClock, inst.quantumPosX, 0.0, inst.quantumPhase, inst.smoothedFailure);
      gl.uniform4f(L.u_quantumEnabled, 1.0, 1.0, 0.0, inst.fullSurface ? 1.0 : 0.0);
      gl.uniform4fv(L.u_opacityStopPositions, OPACITY_STOP_POS);
      gl.uniform4fv(L.u_opacityStopOpacities, OPACITY_STOP_VAL);
      gl.uniform4fv(L.u_background, TASK_BG);
      gl.uniform4fv(L.u_deepColor, inst.smoothedDeep);
      gl.uniform4fv(L.u_midColor, inst.smoothedMid);
      gl.uniform4fv(L.u_highlightColor, inst.smoothedHighlight);

      drawFullscreenTriangle(gl);

      const ctx = inst.ctx2d;
      ctx.clearRect(0, 0, w, h);
      ctx.drawImage(sharedGPU.canvas, 0, 0, w, h, 0, 0, w, h);
    } else {
      drawTaskCanvas2D(inst, w, h);
    }
  }

  function cloneOrbState(prof, checkmark) {
    return {
      primary: prof.primary.slice(),
      secondary: prof.secondary.slice(),
      accent: prof.accent.slice(),
      upperHighlight: prof.upperHighlight.slice(),
      highlight: prof.highlight.slice(),
      speed: prof.speed * ORB_APPROVED_SPEED_MUL,
      warp: prof.warp,
      ridgeAmt: prof.ridgeAmt,
      sharp: prof.sharp,
      exposure: prof.exposure,
      completionAmount: prof.completed && checkmark ? 1.0 : 0.0
    };
  }

  function copyOrbState(dst, src) {
    for (let i = 0; i < 4; i++) {
      dst.primary[i] = src.primary[i];
      dst.secondary[i] = src.secondary[i];
      dst.accent[i] = src.accent[i];
      dst.upperHighlight[i] = src.upperHighlight[i];
      dst.highlight[i] = src.highlight[i];
    }
    dst.speed = src.speed;
    dst.warp = src.warp;
    dst.ridgeAmt = src.ridgeAmt;
    dst.sharp = src.sharp;
    dst.exposure = src.exposure;
    dst.completionAmount = src.completionAmount;
  }

  function lerpOrbState(out, from, to, t) {
    for (let i = 0; i < 4; i++) {
      out.primary[i] = from.primary[i] + (to.primary[i] - from.primary[i]) * t;
      out.secondary[i] = from.secondary[i] + (to.secondary[i] - from.secondary[i]) * t;
      out.accent[i] = from.accent[i] + (to.accent[i] - from.accent[i]) * t;
      out.upperHighlight[i] = from.upperHighlight[i] + (to.upperHighlight[i] - from.upperHighlight[i]) * t;
      out.highlight[i] = from.highlight[i] + (to.highlight[i] - from.highlight[i]) * t;
    }
    out.speed = from.speed + (to.speed - from.speed) * t;
    out.warp = from.warp + (to.warp - from.warp) * t;
    out.ridgeAmt = from.ridgeAmt + (to.ridgeAmt - from.ridgeAmt) * t;
    out.sharp = from.sharp + (to.sharp - from.sharp) * t;
    out.exposure = from.exposure + (to.exposure - from.exposure) * t;
    out.completionAmount = from.completionAmount + (to.completionAmount - from.completionAmount) * t;
  }

  function stepAndDrawOrb(inst, dt) {
    const snap = reducedMotion || dt <= 0;
    if (snap) {
      copyOrbState(inst.cur, inst.to);
      copyOrbState(inst.from, inst.to);
      inst.transitionElapsed = 1.0;
    } else {
      if (inst.transitionElapsed < 1.0) {
        inst.transitionElapsed = Math.min(1.0, inst.transitionElapsed + dt / 0.42);
        const s = inst.transitionElapsed;
        const smooth = s * s * (3 - 2 * s);
        lerpOrbState(inst.cur, inst.from, inst.to, smooth);
      } else {
        copyOrbState(inst.cur, inst.to);
      }
      const spd = Math.max(inst.cur.speed, 0.001);
      const period = 65536.0 * spd;
      inst.motionPhase = wrapNonNegative(inst.motionPhase + dt * spd, period);
    }

    const c = inst.cur;
    const spd = Math.max(c.speed, 0.001);
    const wrappedTime = reducedMotion
      ? inst.profile.repTime
      : wrapNonNegative(inst.motionPhase / spd, 65536.0);

    const w = inst.width;
    const h = inst.height;

    if (ensureGPU()) {
      const gl = sharedGPU.gl;
      const L = sharedGPU.orbLocs;
      prepareViewport(w, h);
      gl.useProgram(sharedGPU.orbProg);

      gl.uniform2f(L.u_size, w, h);
      gl.uniform4f(L.u_p0, wrappedTime, spd, inst.radius, 0.36);
      gl.uniform4f(L.u_p1, c.warp, c.ridgeAmt, c.sharp, 0.12);
      gl.uniform4f(L.u_p2, 0.28, 0.30, 0.57, 0.18);
      gl.uniform4f(L.u_p3, c.exposure, inst.style, 0.005, 0.0);
      gl.uniform4f(L.u_p4, 1.0, 0.49, 0.0, 0.42);

      gl.uniform4fv(L.u_colorA, c.primary);
      gl.uniform4fv(L.u_colorB, c.secondary);
      gl.uniform4fv(L.u_colorC, c.accent);
      gl.uniform4fv(L.u_colorD, c.upperHighlight);
      gl.uniform4fv(L.u_highlightColor, c.highlight);
      gl.uniform4fv(L.u_shellInner, c.highlight);
      gl.uniform4fv(L.u_shellMid, c.accent);
      gl.uniform4fv(L.u_shellEdge, c.secondary);
      gl.uniform4f(L.u_sheenColor, 0.91764706, 0.95686275, 1.0, 1.0);
      gl.uniform4f(L.u_specColor, 0.86274511, 0.91764706, 1.0, 1.0);
      gl.uniform4f(L.u_canvasColor, 0.01176471, 0.01568628, 0.03529412, 1.0);
      gl.uniform4f(L.u_glowColor, 0.58431375, 0.42352942, 1.0, 1.0);
      gl.uniform4f(L.u_completion, c.completionAmount, 0.48, 0.0, 0.0);

      drawFullscreenTriangle(gl);

      const ctx = inst.ctx2d;
      ctx.clearRect(0, 0, w, h);
      ctx.drawImage(sharedGPU.canvas, 0, 0, w, h, 0, 0, w, h);
    } else {
      drawOrbCanvas2D(inst, w, h);
    }
  }

  /* ========================================================================
     Public Mount APIs
     ======================================================================== */

  function registerInstance(inst) {
    const prev = canvasToInstance.get(inst.canvas);
    if (prev && !prev.destroyed) {
      prev.destroy();
    }

    canvasToInstance.set(inst.canvas, inst);
    instances.add(inst);

    if (intersectionObserver) intersectionObserver.observe(inst.canvas);
    if (resizeObserver) resizeObserver.observe(inst.canvas);

    syncCanvasSize(inst);
    renderInstance(inst, 0);

    if (!reducedMotion) {
      scheduleLoopIfNeeded();
    }
  }

  function unregisterInstance(inst) {
    if (inst.destroyed) return;
    inst.destroyed = true;
    instances.delete(inst);
    if (canvasToInstance.get(inst.canvas) === inst) {
      canvasToInstance.delete(inst.canvas);
    }
    if (intersectionObserver) {
      try {
        intersectionObserver.unobserve(inst.canvas);
      } catch (_) {}
    }
    if (resizeObserver) {
      try {
        resizeObserver.unobserve(inst.canvas);
      } catch (_) {}
    }
    if (!hasActiveAnimatingInstance()) {
      stopLoop();
    }
  }

  const NOOP_TASK_CONTROLLER = Object.freeze({
    setStyle() {},
    setState() {},
    setFront() {},
    setFullSurface() {},
    destroy() {}
  });

  const NOOP_ORB_CONTROLLER = Object.freeze({
    setState() {},
    destroy() {}
  });

  function mountTaskShader(canvas, opts) {
    if (!canvas || typeof canvas.getContext !== 'function') {
      return NOOP_TASK_CONTROLLER;
    }
    const ctx2d = canvas.getContext('2d');
    if (!ctx2d) {
      return NOOP_TASK_CONTROLLER;
    }

    const cfg = opts && typeof opts === 'object' ? opts : {};
    const stateKey = normalizeStateName(cfg.state || 'thinking');
    const profile = TASK_PROFILES[stateKey] || TASK_PROFILES.thinking;
    const styleIdx = resolveStyleIndex(cfg.style != null ? cfg.style : 0);
    const front = typeof cfg.front === 'number' && Number.isFinite(cfg.front) ? clamp(cfg.front, 0.08, 0.95) : 0.72;
    const fullSurface = !!cfg.fullSurface;
    const phaseJitter = (instanceSeedCounter++ % 7) * 0.37;

    const inst = {
      kind: 'task',
      canvas,
      ctx2d,
      width: 0,
      height: 0,
      inViewport: true,
      dirty: true,
      destroyed: false,
      style: styleIdx,
      stateKey,
      profile,
      targetFront: front,
      fullSurface,
      smoothedDeep: profile.deep.slice(),
      smoothedMid: profile.mid.slice(),
      smoothedHighlight: profile.highlight.slice(),
      smoothedWeights: profile.weights.slice(),
      smoothedFront: front,
      smoothedTurbulence: profile.turbulence,
      smoothedEnergy: profile.energy,
      smoothedDiffusion: profile.diffusion,
      smoothedFailure: profile.failure,
      smoothedCompletionFill: profile.isCompleted ? 1 : 0,
      smoothedCompletionActive: profile.isCompleted ? 1 : 0,
      smoothedCompletionHighlight: profile.completionHighlight,
      smoothedSmokeOpacity: profile.smokeOpacity,
      // Phase-aligned with MeonStateSmokeOffscreenRenderer for rich initial frame
      fieldTime: 1.85 + phaseJitter,
      effectTime: 1.45 + phaseJitter,
      pulsePhase: Math.asin((0.62 - 0.5) / 0.35) + phaseJitter,
      quantumPosX: profile.velocity[0] * 0.6,
      quantumPhase: profile.rate * 1.4 + phaseJitter,
      destroy() {
        unregisterInstance(inst);
      }
    };

    registerInstance(inst);

    return {
      setStyle(idx) {
        if (inst.destroyed) return;
        const next = resolveStyleIndex(idx);
        if (next === inst.style) return;
        inst.style = next;
        inst.dirty = true;
        renderInstance(inst, 0);
      },
      setState(stateName) {
        if (inst.destroyed) return;
        const nextKey = normalizeStateName(stateName);
        inst.stateKey = nextKey;
        inst.profile = TASK_PROFILES[nextKey] || TASK_PROFILES.thinking;
        inst.dirty = true;
        if (reducedMotion || !rafId) {
          renderInstance(inst, 0);
        }
      },
      setFront(f) {
        if (inst.destroyed) return;
        if (typeof f !== 'number' || !Number.isFinite(f)) return;
        inst.targetFront = clamp(f, 0.08, 0.95);
        inst.dirty = true;
        if (reducedMotion || !rafId) {
          renderInstance(inst, 0);
        }
      },
      setFullSurface(flag) {
        if (inst.destroyed) return;
        inst.fullSurface = !!flag;
        inst.dirty = true;
        if (reducedMotion || !rafId) {
          renderInstance(inst, 0);
        }
      },
      destroy() {
        inst.destroy();
      }
    };
  }

  function mountOrbShader(canvas, opts) {
    if (!canvas || typeof canvas.getContext !== 'function') {
      return NOOP_ORB_CONTROLLER;
    }
    const ctx2d = canvas.getContext('2d');
    if (!ctx2d) {
      return NOOP_ORB_CONTROLLER;
    }

    const cfg = opts && typeof opts === 'object' ? opts : {};
    const stateKey = normalizeStateName(cfg.state || 'thinking');
    const profile = ORB_PROFILES[stateKey] || ORB_PROFILES.thinking;
    const radius = typeof cfg.radius === 'number' && Number.isFinite(cfg.radius) ? clamp(cfg.radius, 0.45, 0.96) : 0.88;
    const style = typeof cfg.style === 'number' && Number.isFinite(cfg.style) ? cfg.style : 9;
    const checkmark = cfg.checkmark !== false;
    const initState = cloneOrbState(profile, checkmark);

    const inst = {
      kind: 'orb',
      canvas,
      ctx2d,
      width: 0,
      height: 0,
      inViewport: true,
      dirty: true,
      destroyed: false,
      stateKey,
      profile,
      radius,
      style,
      checkmark,
      from: cloneOrbState(profile, checkmark),
      to: cloneOrbState(profile, checkmark),
      cur: initState,
      transitionElapsed: 1.0,
      motionPhase: profile.repTime * Math.max(initState.speed, 0.001),
      destroy() {
        unregisterInstance(inst);
      }
    };

    registerInstance(inst);

    return {
      setState(stateName) {
        if (inst.destroyed) return;
        const nextKey = normalizeStateName(stateName);
        if (nextKey === inst.stateKey) return;
        const nextProfile = ORB_PROFILES[nextKey] || ORB_PROFILES.thinking;
        inst.stateKey = nextKey;
        inst.profile = nextProfile;
        copyOrbState(inst.from, inst.cur);
        inst.to = cloneOrbState(nextProfile, inst.checkmark);
        inst.transitionElapsed = reducedMotion ? 1.0 : 0.0;
        inst.dirty = true;
        if (reducedMotion || !rafId) {
          renderInstance(inst, 0);
        }
      },
      destroy() {
        inst.destroy();
      }
    };
  }

  window.MeonShaders = Object.freeze({
    STYLES,
    mountTaskShader,
    mountOrbShader,
    getBackend() {
      ensureGPU();
      return sharedGPU.backend;
    },
    getStats() {
      let visible = 0;
      for (const inst of instances) {
        if (!inst.destroyed && inst.inViewport) visible++;
      }
      return {
        backend: sharedGPU.initialized ? sharedGPU.backend : 'uninitialized',
        contextLost: sharedGPU.contextLost,
        lastError: sharedGPU.lastError,
        activeCount: instances.size,
        visibleCount: visible
      };
    }
  });
})();
