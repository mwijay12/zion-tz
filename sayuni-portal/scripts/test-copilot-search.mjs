/**
 * Tests for the copilot's grounding classifier and cache key.
 *
 * Run: node scripts/test-copilot-search.mjs
 * (Part of `npm run test:copilot`.)
 *
 * The classifier is the safety-critical part of the web-search feature: it
 * decides whether a message goes to Tavily. Getting it wrong in one direction
 * wastes a cent; getting it wrong in the other direction means a prayer request
 * gets a network round trip and a delay before the pastoral answer. Both are
 * tested, plus the specific failure that started this work — "Waziri Mkuu ni
 * nani" must reach the web, and "maombi ya leo" must not.
 */
import { readFileSync, writeFileSync, mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const ts = require('typescript');

const root = new URL('..', import.meta.url).pathname;
const source = readFileSync(join(root, 'api/search.ts'), 'utf8');

// Strip the type-only import of Request, which some TS versions emit and which
// has no runtime meaning here.
const emitted = ts
  .transpileModule(source, {
    compilerOptions: {
      target: ts.ScriptTarget.ES2022,
      module: ts.ModuleKind.ESNext,
    },
  })
  .outputText;

const dir = mkdtempSync(join(tmpdir(), 'sayuni-copilot-'));
const modulePath = join(dir, 'search.mjs');
writeFileSync(modulePath, emitted);

const { needsWebSearch, cacheKey } = await import(modulePath);

let pass = 0;
let fail = 0;

function check(name, actual, expected) {
  if (actual === expected) {
    pass++;
    console.log(`  PASS  ${name}`);
  } else {
    fail++;
    console.error(`  FAIL  ${name}  (got ${actual}, expected ${expected})`);
  }
}

console.log('Classifier — must reach the web');
for (const q of [
  'Waziri Mkuu ni nani?',
  'nani ni waziri mkuu wa tanzania sasa',
  'ambaye ni rais wa Kenya',
  'bei ya mafuta leo',
  'habari za leo nchini',
  'who is the prime minister of tanzania',
  'tafuta habari za kanisa mtandaoni',
]) {
  check(q, needsWebSearch(q), true);
}

console.log('Classifier — must stay local (church action)');
for (const q of [
  'Nionbee kwa ajili ya mtoto wangu',
  'Nisaidie kuomba',
  'maombi ya leo',
  'Tenzi 24',
  'fungua redio',
  'nifungulie Biblia Yohana 3:16',
  'badilisha mandhari kuwa giza',
  'nataka kutoa sadaka',
  'nunua kitabu cha Askofu',
  'Nahitaji miadi na mchungaji',
]) {
  check(q, needsWebSearch(q), false);
}

console.log('Cache key — collapses paraphrases');
check(
  'question words removed so "nani ni waziri mkuu" and "waziri mkuu" share an entry',
  cacheKey('Nani ni Waziri Mkuu?'),
  'waziri mkuu',
);
check(
  'punctuation and case ignored',
  cacheKey('WAZIRI MKUU...'),
  'waziri mkuu',
);
check(
  'country qualifier is preserved (different question)',
  cacheKey('waziri mkuu') !== cacheKey('waziri mkuu wa tanzania'),
  true,
);
check(
  'empty-ish input yields empty key',
  cacheKey('   ??   '),
  '',
);

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail === 0 ? 0 : 1);
