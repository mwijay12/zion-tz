#!/usr/bin/env node
/**
 * Silk ⇄ fragment-program contract test.
 *
 * WHY THIS EXISTS
 * ---------------
 * The Flutter `SilkBackdrop` writes shader uniforms **by index**, in declaration
 * order, because Impeller binds them positionally. Nothing in Dart, the GLSL
 * compiler, or the build checks that the order on the two sides matches. Insert
 * one uniform in the middle of `shaders/silk.frag` and the app still builds,
 * still runs, and silently draws the wrong colours with the wrong depth — the
 * kind of bug that gets shipped because it is only "a bit off".
 *
 * This test reads both real files and asserts:
 *   1. every uniform declared in the .frag has exactly one writer, in order;
 *   2. the total float count matches (a vec3 is three `setFloat` calls);
 *   3. the shader declares no array uniforms (not dependably supported);
 *   4. `uTime` is frozen under reduced motion and `uFold` forced to 1.
 *
 * Run: node scripts/silk-contract-test.mjs
 */
import fs from 'node:fs';
import path from 'node:path';

const ROOT = path.resolve(import.meta.dirname, '..', '..');
const FRAG = path.join(ROOT, 'sayuni', 'shaders', 'silk.frag');
const DART = path.join(ROOT, 'sayuni', 'lib', 'core', 'widgets', 'silk', 'silk_backdrop.dart');

const checks = [];
const check = (name, fn) => {
  try {
    checks.push({ ok: true, name, detail: fn() ?? '' });
  } catch (error) {
    checks.push({ ok: false, name, detail: error.message });
  }
};
const assert = (condition, message) => {
  if (!condition) throw new Error(message);
};

const read = (file) => {
  if (!fs.existsSync(file)) throw new Error(`Missing file: ${file}`);
  return fs.readFileSync(file, 'utf8');
};

/** Source with comments removed — doc comments mention things the code forbids. */
const readCode = (file) =>
  read(file)
    .replace(/\/\*[\s\S]*?\*\//g, '')
    .replace(/^\s*\/\/#[^\n]*/gm, '')
    .replace(/\/\/[^\n]*/g, '');

const SIZE = { float: 1, vec2: 2, vec3: 3, vec4: 4 };

const declaredUniforms = (source) => {
  const head = source.split('out vec4 fragColor;')[0];
  const out = [];
  const pattern = /uniform\s+(float|vec2|vec3|vec4)\s+(\w+)\s*;/g;
  let match;
  while ((match = pattern.exec(head)) !== null) {
    out.push({ type: match[1], name: match[2], floats: SIZE[match[1]] });
  }
  return out;
};

/** Writers the painter actually performs, in source order. */
const paintedWriters = (source) => {
  const start = source.indexOf('setVec2(size.width, size.height)');
  const end = source.indexOf('canvas.drawRect(rect');
  assert(start > 0 && end > start, 'could not locate the uniform-writing block in SilkBackdrop');
  const block = source.slice(start, end);
  const out = [];
  const pattern = /set(Float|Vec2|Vec3)\(([^;]*?)\);\s*\/\/\s*(u\w+)/g;
  let match;
  while ((match = pattern.exec(block)) !== null) {
    out.push({ kind: match[1], arg: match[2], name: match[3] });
  }
  return out;
};

check('silk: shader and painter agree on every uniform, in order', () => {
  const uniforms = declaredUniforms(read(FRAG));
  const writers = paintedWriters(read(DART));
  assert(uniforms.length > 0, 'no uniforms found in silk.frag');
  assert(writers.length > 0, 'no uniform writers found in SilkBackdrop');

  const expected = [];
  for (const uniform of uniforms) {
    for (let i = 0; i < uniform.floats; i++) expected.push(uniform.name);
  }
  const actual = [];
  for (const writer of writers) {
    const count = writer.kind === 'Float' ? 1 : writer.kind === 'Vec2' ? 2 : 3;
    for (let i = 0; i < count; i++) actual.push(writer.name);
  }
  assert(
    expected.length === actual.length,
    `float count mismatch: shader declares ${expected.length}, painter writes ${actual.length}`
  );
  for (let i = 0; i < expected.length; i++) {
    assert(
      expected[i] === actual[i],
      `uniform slot ${i} is ${expected[i]} in silk.frag but ${actual[i]} in SilkBackdrop — Impeller binds by index, so this draws the wrong thing`
    );
  }
  return `${expected.length} float slots match in order`;
});

check('silk: no array uniforms', () => {
  const source = readCode(FRAG);
  assert(
    !/uniform\s+\w+\s+\w+\s*\[\s*\d+\s*\]/.test(source),
    'silk.frag declares an array uniform; Flutter shader compilation does not support these dependably'
  );
  return 'flat uniform block only';
});

check('silk: reduced motion freezes the clock and unfolds the fabric', () => {
  const dart = read(DART);
  assertIncludes(dart, 'reduceMotion ? 0 : time', 'uTime must be 0 when motion is disabled');
  assertIncludes(dart, 'reduceMotion ? 1 : 0.25 + 0.75 * unfold', 'uFold must be 1 when motion is disabled');
  assertIncludes(dart, 'maybeDisableAnimationsOf', 'accessibility setting must be read from MediaQuery');
  return 'still sheet, not a blank one';
});

check('silk: a failed shader falls back to a drawn gradient', () => {
  const dart = read(DART);
  assertIncludes(dart, '_paintFallback', 'a missing fragment program must not leave the surface empty');
  assertIncludes(dart, 'Gradient.linear', 'fallback must actually paint something');
  return 'degraded, never broken';
});

check('silk: declared in pubspec so the build compiles it', () => {
  const pubspec = read(path.join(ROOT, 'sayuni', 'pubspec.yaml'));
  assertIncludes(pubspec, 'shaders/silk.frag', 'pubspec must list the shader or it is never compiled');
  return 'compiled at build time';
});

function assertIncludes(haystack, needle, message) {
  assert(haystack.includes(needle), message);
}

const pad = Math.max(...checks.map((c) => c.name.length));
console.log('\nSilk shader contract\n');
for (const c of checks) {
  console.log(`  ${c.ok ? 'PASS' : 'FAIL'}  ${c.name.padEnd(pad)}  ${c.detail}`);
}
const failures = checks.filter((c) => !c.ok);
console.log(`\n${checks.length - failures.length}/${checks.length} checks passed\n`);
if (failures.length) process.exit(1);
