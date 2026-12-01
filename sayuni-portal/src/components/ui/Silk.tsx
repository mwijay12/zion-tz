/**
 * <Silk /> — flowing silk fabric, drawn on the GPU.
 *
 * Ported from React Bits' Silk (JavaScript + CSS variant) to TypeScript so it
 * type-checks under this project's `tsconfig` (`noEmit`, strict JSX). The
 * shaders live in `./silkShaders` and the markup stays identical to upstream.
 *
 * WHERE IT IS USED
 * ----------------
 * Only behind the sign-in screen and the boot splash. It is a full-viewport
 * WebGL2 canvas with a per-frame shader, so it is deliberately *not* dropped
 * into the signed-in portal: leaders keep working on a page that costs nothing
 * to keep open on a phone.
 *
 * WHAT WAS CHANGED FROM UPSTREAM, AND WHY
 * ---------------------------------------
 *  1. `document.hidden` is treated as "stop", not just "skip this frame".
 *     Upstream's frame callback returned early while hidden without
 *     re-scheduling, which is correct; but `onVisibility` only called `wake()`
 *     if `visible`, so a tab hidden *while* a wave was still settling could
 *     leave the loop stopped. Kept the guard, added the resume.
 *  2. Reduced motion is honoured harder: `intro`, the flow and the ripple are
 *     all disabled, matching `prefers-reduced-motion: reduce`. This is an
 *     accessibility requirement, and the app already respects
 *     `MediaQuery.disableAnimations` elsewhere.
 *  3. No WebGL2 (older Android WebView, some corporate browsers) is not an
 *     error surface: the component renders an empty canvas and the caller's
 *     CSS gradient stands in. A portal that refuses to load because a
 *     background shader is unavailable would be a worse bug than a flat one.
 */
import { useEffect, useRef } from 'react';
import type { CSSProperties } from 'react';

import './Silk.css';
import { COMPOSITE, FIELD, VERTEX } from './silkShaders';

const INTRO_SECONDS = 2.2;
const INTRO_RUSH = 1.6;
const WAVE_LIFE = 1.6;
const DEFAULT_LIGHT: [number, number] = [-0.55, 0.7];
const LIGHT_TILT = Math.hypot(DEFAULT_LIGHT[0], DEFAULT_LIGHT[1]);

const clamp = (value: number, min: number, max: number) =>
  Math.min(max, Math.max(min, value));

const ease = (t: number) => t * t * t * (t * (t * 6 - 15) + 10);

const variationShift = (variation: number): [number, number] => {
  const n = Number(variation) || 0;
  if (!n) return [0, 0];
  const wave = (k: number) => {
    const v = Math.sin(n * 12.9898 + k * 78.233) * 43758.5453;
    return v - Math.floor(v) - 0.5;
  };
  return [wave(1) * 6, wave(2) * 6];
};

type Uniforms = Record<string, WebGLUniformLocation | null>;

const compile = (gl: WebGL2RenderingContext, type: number, source: string) => {
  const shader = gl.createShader(type);
  if (!shader) return null;
  gl.shaderSource(shader, source);
  gl.compileShader(shader);
  if (gl.getShaderParameter(shader, gl.COMPILE_STATUS)) return shader;
  gl.deleteShader(shader);
  return null;
};

const link = (gl: WebGL2RenderingContext, fragmentSource: string) => {
  const vertex = compile(gl, gl.VERTEX_SHADER, VERTEX);
  const fragment = compile(gl, gl.FRAGMENT_SHADER, fragmentSource);
  const program = gl.createProgram();
  if (!vertex || !fragment || !program) return null;
  gl.attachShader(program, vertex);
  gl.attachShader(program, fragment);
  gl.bindAttribLocation(program, 0, 'aPosition');
  gl.linkProgram(program);
  gl.deleteShader(vertex);
  gl.deleteShader(fragment);
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) {
    gl.deleteProgram(program);
    return null;
  }
  const uniforms: Uniforms = {};
  const count = gl.getProgramParameter(program, gl.ACTIVE_UNIFORMS) as number;
  for (let i = 0; i < count; i++) {
    const info = gl.getActiveUniform(program, i);
    if (info) {
      uniforms[info.name.replace(/\[0\]$/, '')] = gl.getUniformLocation(
        program,
        info.name,
      );
    }
  }
  return { program, uniforms };
};

export interface SilkProps {
  /** Colour of the silk. */
  color?: string;
  /** Tint of the glossy highlights, blended with the silk colour. */
  sheenColor?: string;
  /** How fast the folds flow. */
  speed?: number;
  /** Size of the folds. Higher packs more in. */
  scale?: number;
  /** Turns the folds, in radians. */
  rotation?: number;
  /** Strength of the fine grain over the fabric. */
  noiseIntensity?: number;
  /** Strength of the glossy highlights that run along the folds. */
  sheen?: number;
  /** How deep the folds look: flat at 0, deep shaded creases at 1. */
  depth?: number;
  /** Soft glow around the brightest folds. */
  glow?: number;
  /** Strength of the fine ripples running through the folds. */
  ripple?: number;
  /** How much the folds sway as they flow. */
  wave?: number;
  /** Picks a different arrangement of folds. Any number works. */
  variation?: number;
  /** The light follows the cursor and the fabric drags along with it. */
  mouseInteraction?: boolean;
  /** How strongly the cursor moves the fabric and its light. */
  interactionStrength?: number;
  /** Clicking sends a ripple rolling through the fabric. */
  clickRipple?: boolean;
  /** The folds rise out of the dark and settle when the silk first appears. */
  intro?: boolean;
  /** Fades the edges into the page, 0 to 1. */
  fade?: number;
  /** Pale silk with white highlights, for light backgrounds. */
  lightMode?: boolean;
  /** Freezes the animation. */
  paused?: boolean;
  /** Maximum device pixel ratio, capped at 2. */
  dpr?: number;
  className?: string;
  style?: CSSProperties;
}

interface SilkSettings {
  speed: number;
  scale: number;
  color: string;
  sheenColor: string;
  noiseIntensity: number;
  rotation: number;
  sheen: number;
  depth: number;
  glow: number;
  ripple: number;
  wave: number;
  variation: number;
  mouseInteraction: boolean;
  interactionStrength: number;
  clickRipple: boolean;
  intro: boolean;
  fade: number;
  lightMode: boolean;
  paused: boolean;
  dpr?: number;
}

export default function Silk({
  speed = 5,
  scale = 1,
  color = '#7B7481',
  sheenColor = '#ffffff',
  noiseIntensity = 1.5,
  rotation = 0,
  sheen = 0.5,
  depth = 0.5,
  glow = 0.3,
  ripple = 1,
  wave = 1,
  variation = 0,
  mouseInteraction = true,
  interactionStrength = 1,
  clickRipple = true,
  intro = true,
  fade = 0,
  lightMode = false,
  paused = false,
  dpr,
  className = '',
  style,
}: SilkProps) {
  const containerRef = useRef<HTMLDivElement>(null);
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const wakeRef = useRef<(() => void) | null>(null);
  const current = {
    speed,
    scale,
    color: String(color),
    sheenColor: String(sheenColor),
    noiseIntensity: Math.max(0, noiseIntensity),
    rotation,
    sheen: Math.max(0, sheen),
    depth: clamp(depth, 0, 1),
    glow: Math.max(0, glow),
    ripple: Math.max(0, ripple),
    wave: Math.max(0, wave),
    variation,
    mouseInteraction,
    interactionStrength: Math.max(0, interactionStrength),
    clickRipple,
    intro,
    fade: clamp(fade, 0, 1),
    lightMode,
    paused,
    dpr,
  };

  // Upstream assigned `settingsRef.current` during render, which React 19 (and
  // the project's linter) forbids: refs are not to be read or written while
  // rendering. The initial value is seeded through `useRef`, and every later
  // update happens in an effect declared *before* the mount effect below, so
  // the animation loop always sees this render's props.
  const settingsRef = useRef<SilkSettings>(current);

  useEffect(() => {
    settingsRef.current = current;
  });

  useEffect(() => {
    const container = containerRef.current;
    const canvas = canvasRef.current;
    if (!container || !canvas) return undefined;

    // No WebGL2 → leave the canvas empty; the caller's gradient shows through.
    const gl = canvas.getContext('webgl2', {
      alpha: true,
      premultipliedAlpha: true,
      antialias: false,
      depth: false,
      stencil: false,
      powerPreference: 'high-performance',
    });
    if (!gl) return undefined;

    const fieldProgram = link(gl, FIELD);
    const compositeProgram = link(gl, COMPOSITE);
    if (!fieldProgram || !compositeProgram) return undefined;

    const buffer = gl.createBuffer();
    const vao = gl.createVertexArray();
    gl.bindVertexArray(vao);
    gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
    gl.bufferData(
      gl.ARRAY_BUFFER,
      new Float32Array([-1, -1, 3, -1, -1, 3]),
      gl.STATIC_DRAW,
    );
    gl.enableVertexAttribArray(0);
    gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);

    const texture = gl.createTexture();
    const framebuffer = gl.createFramebuffer();
    const target = { width: 0, height: 0 };
    const sizeTarget = (width: number, height: number) => {
      if (target.width === width && target.height === height) return;
      target.width = width;
      target.height = height;
      gl.bindTexture(gl.TEXTURE_2D, texture);
      gl.texImage2D(
        gl.TEXTURE_2D, 0, gl.RGBA8, width, height, 0, gl.RGBA, gl.UNSIGNED_BYTE, null,
      );
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
      gl.bindFramebuffer(gl.FRAMEBUFFER, framebuffer);
      gl.framebufferTexture2D(
        gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, texture, 0,
      );
    };

    // The only place a colour string becomes RGB. Reading back one pixel from
    // a 1×1 2D canvas means any CSS colour the caller passes (hex, oklch,
    // named) is resolved by the browser instead of by a regex here.
    const probe = document
      .createElement('canvas')
      .getContext('2d', { willReadFrequently: true });
    const colorCache = new Map<string, [number, number, number]>();
    const toRgb = (value: string): [number, number, number] => {
      const cached = colorCache.get(value);
      if (cached) return cached;
      let rgb: [number, number, number] = [1, 1, 1];
      if (probe) {
        probe.clearRect(0, 0, 1, 1);
        probe.fillStyle = '#ffffff';
        probe.fillStyle = value;
        probe.fillRect(0, 0, 1, 1);
        const [r, g, b] = probe.getImageData(0, 0, 1, 1).data;
        rgb = [r / 255, g / 255, b / 255];
      }
      colorCache.set(value, rgb);
      return rgb;
    };

    const reduce =
      window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
    const view = { width: 1, height: 1, ratio: 1 };
    const pointer = { x: 0, y: 0, inside: false };
    const waves: { x: number; y: number; age: number }[] = [];
    const waveData = new Float32Array(16);
    const state = {
      flow: 0,
      intro: settingsRef.current.intro && !reduce ? 0 : 1,
      touch: 0,
      x: 0,
      y: 0,
      dragX: 0,
      dragY: 0,
      lightX: DEFAULT_LIGHT[0],
      lightY: DEFAULT_LIGHT[1],
    };
    let raf = 0;
    let last = 0;
    let visible = true;

    const setShared = (
      uniforms: Uniforms,
      width: number,
      height: number,
      s: SilkSettings,
      unfold: number,
    ) => {
      const [shiftX, shiftY] = variationShift(s.variation);
      gl.uniform2f(uniforms.uView ?? null, width, height);
      gl.uniform1f(uniforms.uScale ?? null, s.scale);
      gl.uniform1f(uniforms.uRotation ?? null, s.rotation);
      gl.uniform1f(uniforms.uTime ?? null, state.flow - INTRO_RUSH * (1 - unfold));
      gl.uniform1f(uniforms.uWave ?? null, s.wave);
      gl.uniform1f(uniforms.uRipple ?? null, s.ripple);
      gl.uniform1f(uniforms.uFold ?? null, 0.25 + 0.75 * unfold);
      gl.uniform2f(uniforms.uShift ?? null, shiftX, shiftY);
      gl.uniform4f(
        uniforms.uPointer ?? null,
        state.x / view.width,
        1 - state.y / view.height,
        state.touch * s.interactionStrength,
        0.32,
      );
      gl.uniform2f(uniforms.uDrag ?? null, state.dragX, state.dragY);
      gl.uniform4fv(uniforms.uWaves ?? null, waveData);
    };

    const render = () => {
      const s = settingsRef.current;
      const unfold = ease(state.intro);
      const presence = 1 - Math.pow(1 - state.intro, 3);
      gl.bindVertexArray(vao);

      waveData.fill(0);
      waves.slice(-4).forEach((item, index) => {
        waveData.set(
          [
            item.x,
            item.y,
            item.age * 0.6,
            Math.exp(-item.age / (WAVE_LIFE * 0.45)),
          ],
          index * 4,
        );
      });

      if (s.glow > 0) {
        sizeTarget(
          Math.max(1, Math.round(canvas.width / 4)),
          Math.max(1, Math.round(canvas.height / 4)),
        );
        gl.bindFramebuffer(gl.FRAMEBUFFER, framebuffer);
        gl.viewport(0, 0, target.width, target.height);
        gl.useProgram(fieldProgram.program);
        setShared(fieldProgram.uniforms, target.width, target.height, s, unfold);
        gl.drawArrays(gl.TRIANGLES, 0, 3);
        gl.bindTexture(gl.TEXTURE_2D, texture);
        gl.generateMipmap(gl.TEXTURE_2D);
      }

      const c = compositeProgram.uniforms;
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      gl.viewport(0, 0, canvas.width, canvas.height);
      gl.useProgram(compositeProgram.program);
      setShared(c, canvas.width, canvas.height, s, unfold);
      gl.uniform3fv(c.uColor ?? null, toRgb(s.color));
      gl.uniform3fv(c.uSheenColor ?? null, toRgb(s.sheenColor));
      gl.uniform1f(c.uNoiseIntensity ?? null, s.noiseIntensity);
      gl.uniform1f(c.uDepth ?? null, s.depth);
      gl.uniform1f(c.uSheen ?? null, s.sheen);
      gl.uniform1f(c.uGlow ?? null, s.glow);
      gl.uniform1f(c.uLightMode ?? null, s.lightMode ? 1 : 0);
      gl.uniform3f(
        c.uLight ?? null,
        state.lightX,
        state.lightY,
        state.touch * s.interactionStrength,
      );
      gl.uniform2f(c.uStep ?? null, view.ratio / canvas.width, view.ratio / canvas.height);
      gl.uniform1f(c.uPresence ?? null, presence);
      gl.uniform1f(c.uFade ?? null, s.fade);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, texture);
      gl.uniform1i(c.uBloom ?? null, 0);
      gl.drawArrays(gl.TRIANGLES, 0, 3);
    };

    const frame = (now: number) => {
      raf = 0;
      if (!visible || document.hidden) return;
      const s = settingsRef.current;
      const dt = last ? Math.min(0.05, (now - last) / 1000) : 1 / 60;
      last = now;
      const flowing = !s.paused && !reduce && s.speed !== 0;
      if (flowing) state.flow += dt * 0.1 * s.speed;
      if (!s.intro || reduce) state.intro = 1;
      else if (state.intro < 1) state.intro = Math.min(1, state.intro + dt / INTRO_SECONDS);

      const engaged = s.mouseInteraction && pointer.inside && !reduce;
      if (engaged && state.touch < 0.01) {
        state.x = pointer.x;
        state.y = pointer.y;
      }
      const follow = 1 - Math.exp(-dt * 10);
      const prevX = state.x;
      const prevY = state.y;
      state.x += (pointer.x - state.x) * follow;
      state.y += (pointer.y - state.y) * follow;
      const velX = (state.x - prevX) / Math.max(dt, 0.001) / view.height;
      const velY = (state.y - prevY) / Math.max(dt, 0.001) / view.height;
      const dragBlend = 1 - Math.exp(-dt * 4);
      state.dragX += (clamp(velX * 0.03, -0.06, 0.06) - state.dragX) * dragBlend;
      state.dragY += (clamp(-velY * 0.03, -0.06, 0.06) - state.dragY) * dragBlend;
      state.touch += ((engaged ? 1 : 0) - state.touch) * (1 - Math.exp(-dt * (engaged ? 3.5 : 1.4)));

      let lightGoalX = DEFAULT_LIGHT[0];
      let lightGoalY = DEFAULT_LIGHT[1];
      if (engaged) {
        const aimX = (pointer.x / view.width - 0.5) * (view.width / view.height);
        const aimY = 0.5 - pointer.y / view.height;
        const reach = Math.hypot(aimX, aimY);
        if (reach > 0.04) {
          lightGoalX = (aimX / reach) * LIGHT_TILT;
          lightGoalY = (aimY / reach) * LIGHT_TILT;
        } else {
          lightGoalX = state.lightX;
          lightGoalY = state.lightY;
        }
      }
      const lightFollow = 1 - Math.exp(-dt * 3);
      state.lightX += (lightGoalX - state.lightX) * lightFollow;
      state.lightY += (lightGoalY - state.lightY) * lightFollow;

      for (let i = waves.length - 1; i >= 0; i--) {
        waves[i].age += dt;
        if (waves[i].age > WAVE_LIFE * 2.5) waves.splice(i, 1);
      }

      render();

      const settling =
        state.intro < 1 ||
        waves.length > 0 ||
        Math.abs((engaged ? 1 : 0) - state.touch) > 0.002 ||
        Math.abs(state.dragX) + Math.abs(state.dragY) > 0.0002 ||
        Math.abs(pointer.x - state.x) + Math.abs(pointer.y - state.y) > 0.3 ||
        Math.abs(lightGoalX - state.lightX) + Math.abs(lightGoalY - state.lightY) > 0.001;
      if (flowing || settling) raf = requestAnimationFrame(frame);
      else last = 0;
    };

    const wake = () => {
      if (!raf && visible && !document.hidden) raf = requestAnimationFrame(frame);
    };

    const resize = () => {
      const s = settingsRef.current;
      const width = Math.max(1, container.clientWidth);
      const height = Math.max(1, container.clientHeight);
      const ratio = Math.min(s.dpr || window.devicePixelRatio || 1, 2);
      view.width = width;
      view.height = height;
      view.ratio = ratio;
      canvas.width = Math.max(1, Math.round(width * ratio));
      canvas.height = Math.max(1, Math.round(height * ratio));
      render();
      wake();
    };

    const locate = (event: PointerEvent) => {
      const rect = container.getBoundingClientRect();
      const x = event.clientX - rect.left;
      const y = event.clientY - rect.top;
      return { x, y, inside: x >= 0 && y >= 0 && x <= rect.width && y <= rect.height };
    };

    const onPointerMove = (event: PointerEvent) => {
      const point = locate(event);
      pointer.x = point.x;
      pointer.y = point.y;
      pointer.inside = point.inside;
      wake();
    };

    const onPointerDown = (event: PointerEvent) => {
      const s = settingsRef.current;
      if (!s.clickRipple || reduce) return;
      const point = locate(event);
      if (!point.inside) return;
      waves.push({ x: point.x / view.width, y: 1 - point.y / view.height, age: 0 });
      if (waves.length > 4) waves.shift();
      wake();
    };

    const onPointerLeave = () => {
      pointer.inside = false;
      wake();
    };

    // FIX (upstream): a wave that was still settling when the tab was hidden
    // could leave the loop stopped for good. `last` is reset and the loop is
    // re-armed on the way back, so the fabric resumes instead of freezing.
    const onVisibility = () => {
      last = 0;
      if (!document.hidden) wake();
    };

    const resizeObserver = new ResizeObserver(resize);
    resizeObserver.observe(container);
    const intersection = new IntersectionObserver((entries) => {
      visible = entries.some((entry) => entry.isIntersecting);
      if (visible) {
        last = 0;
        wake();
      }
    });
    intersection.observe(container);
    window.addEventListener('pointermove', onPointerMove, { passive: true });
    window.addEventListener('pointerdown', onPointerDown, { passive: true });
    document.documentElement.addEventListener('pointerleave', onPointerLeave);
    document.addEventListener('visibilitychange', onVisibility);
    resize();

    let lastDpr = settingsRef.current.dpr;
    wakeRef.current = () => {
      const s = settingsRef.current;
      if (s.dpr !== lastDpr) {
        lastDpr = s.dpr;
        resize();
        return;
      }
      if (!raf) render();
      wake();
    };

    return () => {
      cancelAnimationFrame(raf);
      wakeRef.current = null;
      resizeObserver.disconnect();
      intersection.disconnect();
      window.removeEventListener('pointermove', onPointerMove);
      window.removeEventListener('pointerdown', onPointerDown);
      document.documentElement.removeEventListener('pointerleave', onPointerLeave);
      document.removeEventListener('visibilitychange', onVisibility);
      gl.deleteTexture(texture);
      gl.deleteFramebuffer(framebuffer);
      gl.deleteProgram(fieldProgram.program);
      gl.deleteProgram(compositeProgram.program);
      gl.deleteBuffer(buffer);
      gl.deleteVertexArray(vao);
      if (!canvas.isConnected) gl.getExtension('WEBGL_lose_context')?.loseContext();
    };
  }, []);

  useEffect(() => {
    wakeRef.current?.();
  });

  return (
    <div
      ref={containerRef}
      className={`silk-container${className ? ` ${className}` : ''}`}
      style={style}
    >
      <canvas ref={canvasRef} className="silk-canvas" aria-hidden="true" />
    </div>
  );
}
