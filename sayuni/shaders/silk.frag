#version 460 core
#include <flutter/runtime_effect.glsl>

// ─────────────────────────────────────────────────────────────────────────────
//  SILK — flowing silk fabric for the sign-in surface.
//
//  A Dart port of the React Bits <Silk /> canvas shader (GLSL ES 3.00 →
//  Flutter fragment program, GLSL 460). Same fold maths, so the portal and the
//  app show the same cloth: the portal draws it for a signed-out leader, the
//  app draws it behind onboarding, and the two read as one product.
//
//  WHAT WAS DELIBERATELY DROPPED FROM THE WEB VERSION
//  --------------------------------------------------
//  The canvas component carries a cursor-following light, a fabric drag and a
//  four-slot click-ripple buffer (`uniform vec4 uWaves[4]`). None of that
//  survives contact with a phone:
//
//    * there is no hover cursor on touch, so the light would sit still;
//    * array uniforms are not dependably supported by Flutter's shader
//      compiler across backends, and a shader that fails to compile fails the
//      whole build — not a trade worth making for an effect nobody can trigger.
//
//  So this version keeps the part that reads as silk (folds, relief, sheen,
//  grain) and drops the input-driven part. That is a smaller surface with the
//  same look at rest, which is all a splash and a login screen ever show.
//
//  REDUCED MOTION
//  --------------
//  The Dart side stops advancing `uTime` and forces `uFold` to 1 when
//  `MediaQuery.disableAnimationsOf(context)` is true. The fabric renders as a
//  still, fully unfolded sheet rather than vanishing: motion is what the user
//  asked to avoid, not decoration.
//
//  UNIFORM ORDER IS LOAD-BEARING. Impeller binds by index in declaration order,
//  so `_SilkPainter` must write them in exactly this sequence.
// ─────────────────────────────────────────────────────────────────────────────

uniform vec2 uSize;       // 1  drawing surface in pixels
uniform vec2 uScaleRot;   // 2  x = fold scale, y = rotation (radians)
uniform float uTime;      // 4  flow clock, already frozen by the caller
uniform float uFold;      // 5  0 during intro → 1 settled
uniform vec2 uShift;      // 6  variation offset
uniform vec3 uColor;      // 8  silk colour
uniform vec3 uSheenColor; // 11 highlight tint
uniform vec3 uLight;      // 14 xy = direction, z = engagement
uniform float uNoise;     // 17 grain strength
uniform float uDepth;     // 18 fold depth 0..1
uniform float uSheen;     // 19 glint strength
uniform float uGlow;      // 20 crest bloom
uniform float uPresence;  // 21 intro alpha
uniform float uLightMode; // 22 1 = pale silk for light backgrounds

out vec4 fragColor;

const float e = 2.71828182845904523536;

float noise(vec2 texCoord) {
  float G = e;
  vec2 r = (G * sin(G * texCoord));
  return fract(r.x * r.y * (1.0 + texCoord.x));
}

vec2 rotateUvs(vec2 uv, float angle) {
  float c = cos(angle);
  float s = sin(angle);
  mat2 rot = mat2(c, -s, s, c);
  return rot * uv;
}

float silk(vec2 vUv) {
  vec2 uv = rotateUvs(vUv * uScaleRot.x, uScaleRot.y);
  vec2 tex = uv * uScaleRot.x + uShift;
  float tOffset = uTime;
  tex.y += 0.03 * sin(8.0 * tex.x - tOffset);
  return 0.6 + 0.4 * uFold * sin(
    5.0 * (tex.x + tex.y + cos(3.0 * tex.x + 5.0 * tex.y) + 0.02 * tOffset)
    + sin(20.0 * (tex.x + tex.y - 0.1 * tOffset))
  );
}

vec3 softClip(vec3 c) {
  vec3 over = max(c - 0.75, 0.0);
  return min(c, 0.75) + 0.25 * (1.0 - exp(-over * 4.0));
}

void main() {
  vec2 fragCoord = FlutterFragCoord().xy;
  vec2 vUv = fragCoord / uSize;

  float pattern = silk(vUv);
  float rnd = noise(fragCoord);
  float n = clamp((pattern - 0.2) / 0.8, 0.0, 1.0);

  // Relief from two neighbouring samples: the fold gradient becomes a surface
  // normal, which is what makes cloth read as cloth instead of as stripes.
  float gx = silk(vUv + vec2(1.0 / uSize.x, 0.0)) - pattern;
  float gy = silk(vUv + vec2(0.0, 1.0 / uSize.y)) - pattern;
  vec3 normal = normalize(vec3(-gx * 26.0, -gy * 26.0, 1.0));
  vec3 toLight = normalize(vec3(uLight.xy, 0.85));
  float relief = 1.0 + (dot(normal, toLight) - toLight.z) * 1.8 * uDepth;
  vec3 halfway = normalize(toLight + vec3(0.0, 0.0, 1.0));
  float gloss = pow(max(dot(normal, halfway), 0.0), 48.0) * smoothstep(0.25, 0.85, n);
  float crest = pow(n, 5.0);
  float shine = (gloss * 0.85 + crest * 0.4) * uSheen * (1.0 + uLight.z * 0.6);
  shine += crest * uGlow * 0.6;

  vec3 result;
  if (uLightMode > 0.5) {
    float fold = smoothstep(0.28, 0.9, pattern);
    float specular = smoothstep(0.72, 0.98, pattern);
    vec3 shadowColor = uColor * (0.72 - 0.12 * uDepth);
    vec3 bodyColor = min(uColor * 1.18, vec3(1.0));
    vec3 lightBase = mix(shadowColor, bodyColor, fold) * mix(1.0, relief, 0.6);
    lightBase = mix(lightBase, vec3(1.0), clamp(specular * 0.92 + shine * 0.22, 0.0, 1.0));
    float fineNoise = noise(fragCoord * 0.63 + vec2(17.0, 41.0));
    float grainSignal = rnd + fineNoise - 1.0;
    float grainStrength = clamp(uNoise * 0.038, 0.0, 0.16);
    result = clamp(lightBase + grainSignal * grainStrength, 0.0, 1.0);
  } else {
    float grain = rnd / 15.0 * uNoise;
    float floorValue = mix(0.2, 0.03, uDepth);
    float curve = pow(n, 1.0 + 1.4 * uDepth);
    float shade = floorValue + (1.0 - floorValue) * curve;
    vec3 tone = mix(uColor, pow(uColor, vec3(1.45)), (1.0 - n) * uDepth);
    vec3 lit = tone * shade * relief - vec3(grain);
    vec3 tint = mix(uColor, uSheenColor, 0.8);
    vec3 extra = tint * shine;
    float blend = clamp((uSheen + uGlow) * 4.0, 0.0, 1.0);
    result = mix(clamp(lit, 0.0, 1.0), clamp(softClip(lit + extra), 0.0, 1.0), blend);
  }

  fragColor = vec4(result * uPresence, uPresence);
}
