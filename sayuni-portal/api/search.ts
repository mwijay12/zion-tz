/**
 * Web search grounded by Tavily, with the answered questions cached in Firestore.
 *
 * WHY THIS IS A SEPARATE MODULE
 * -----------------------------
 * The copilot had no web access at all, so it answered questions about the
 * present ("Waziri Mkuu ni nani?") from whatever the model happened to know.
 * When leadership changed, the app confidently named the previous officeholder.
 * That is the worst failure mode for a church app: not a gap, but a confident
 * wrong answer presented with pastoral authority.
 *
 * There is no way to fix that with a better prompt. A language model's knowledge
 * ends on a date; governance does not. So factual questions that the church's own
 * library cannot answer get looked up, and the answer carries its source.
 *
 * DESIGN DECISIONS THAT MATTER
 * ----------------------------
 *  1. NOT every message searches. "Nisaidie kuomba" must not trigger a network
 *     call, cost, and latency. A cheap classifier decides first; only questions
 *     about the world outside the church go out.
 *
 *  2. The cache is keyed on the normalised QUESTION, not the topic. Different
 *     wordings of "waziri mkuu ni nani" collapse to one key, so the cost is paid
 *     once. Six-hour TTL: long enough to absorb a spike in the same question,
 *     short enough that a change in office is not served stale all day.
 *
 *  3. The answer is CITED. `sources` comes back to the client and is rendered as
 *     links. An answer without a source is exactly the thing that was broken
 *     before — it looks the same whether it is right or wrong.
 *
 *  4. If search is unavailable (no key, quota, timeout), the caller is told
 *     `available: false` and the system prompt switches to an instruction to
 *     admit uncertainty. Silence and guessing are both wrong; only an honest
 *     "sijui" is acceptable.
 */

// ── Configuration ────────────────────────────────────────────────────────────

const TAVILY_KEYS = [
  process.env.TAVILY_API_KEY_1,
  process.env.TAVILY_API_KEY_2,
  process.env.TAVILY_API_KEY,
].filter(Boolean) as string[];

export const searchIsConfigured = TAVILY_KEYS.length > 0;

const SEARCH_TIMEOUT_MS = 7000;

// ── Intent classification ────────────────────────────────────────────────────

/**
 * Words that place a question in the world *outside* the church's own corpus:
 * current affairs, office holders, public events, prices, dates.
 *
 * Deliberately keyword-based rather than a model call. A model call to decide
 * whether to make a model call doubles latency and cost for a decision that a
 * list handles well enough — and when it is wrong in the conservative
 * direction (it searches a church question) the answer is still correct, just
 * slower. Wrong in the other direction would be the harmful one, so the list is
 * broad on purpose.
 */
const EXTERNAL_INTENT_PATTERNS = [
  // Office holders and institutions
  /\b(waziri|rais|makamu wa rais|spika|mbunge|mkuu wa|balozi|gavana|meya|diwani)\b/i,
  /\b(prime minister|president|minister|mp|governor|mayor|ambassador|speaker)\b/i,
  /\b(current|sasa|nani ni|who is|ambaye ni|amefanya|ameteuliwa)\b/i,
  // Church-adjacent but external: other denominations' leadership
  /\b(askofu mkuu wa|papa|patriarch|catholic archbishop|kkkt|anglikana|kanisa katoliki)\b/i,
  // Time-sensitive facts
  /\b(bei|gharama|kiwango cha|shilingi ngapi|how much|price|cost|exchange rate)\b/i,
  /\b(leo|jana|kesho|mwaka huu|2025|2026|2027|habari|taarifa|matokeo|sakata)\b/i,
  /\b(today|yesterday|tomorrow|this year|news|results|latest)\b/i,
  // Explicit request for the internet
  /\b(tafuta|google|search|internet|mtandaoni|online|pitia)\b/i,
];

export function needsWebSearch(text: string): boolean {
  const t = text.trim();
  if (t.length < 6) return false;

  // A message that asks for prayer, a hymn, a verse, a book or to open a screen
  // is a church action, not a lookup. These win over any keyword match, because
  // "maombi ya leo" contains "leo" but is obviously not a news query.
  const CHURCH_ACTION_PATTERNS = [
    /\b(ombi|tuombee|nionbee|maombi|pray|prayer)\b/i,
    /\b(tenzi|wimbo|nyimbo|hymn|song)\b/i,
    /\b(mstari|andiko|zaburi|verse|scripture|biblia|bible)\b/i,
    /\b(kitabu|book|duka|order|nunua|bei ya kitabu)\b/i,
    /\b(redio|radio)\b/i,
    /\b(sadaka|zaka|toa|giving|tithe)\b/i,
    /\b(miadi|appointment|kuonana|ushauri)\b/i,
    /\b(mandhari|theme|dark mode|light mode|giza|mchana)\b/i,
  ];
  if (CHURCH_ACTION_PATTERNS.some(p => p.test(t))) {
    // Exception: a church word plus an explicit "tafuta mtandaoni" instruction
    // still means the user wants a lookup.
    if (!/\b(tafuta|search|google|mtandaoni|internet)\b/i.test(t)) return false;
  }

  return EXTERNAL_INTENT_PATTERNS.some(p => p.test(t));
}

// ── Cache ────────────────────────────────────────────────────────────────────

export interface SearchAnswer {
  available: boolean;
  answer: string;
  sources: { title: string; url: string }[];
  query: string;
  fromCache: boolean;
  /** Set when the answer could not be verified and must be presented as such. */
  caveat?: string;
}

/** Normalises a question so paraphrases share a cache entry. */
export function cacheKey(text: string): string {
  return text
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/[^\p{L}\p{N}\s]/gu, ' ')
    .replace(/\b(ni|nani|the|is|a|an|who|what|je|kwa|ya|wa|la|za|ni\s+nani)\b/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, 200);
}

/**
 * In-memory cache, scoped to the edge instance.
 *
 * WHY NOT FIRESTORE
 * -----------------
 * This function runs on the Edge runtime (`export const config = { runtime:
 * 'edge' }` in copilot.ts), where firebase-admin cannot load. Its alternative is
 * the Firestore REST API, which needs an OAuth token minted from a service
 * account — doable, but it puts a private key in an edge bundle to save a
 * search call that costs a fraction of a cent.
 *
 * So: a small map, evicted oldest-first. It does not survive a cold start, and
 * two edge instances do not share it. That is stated here rather than
 * discovered later. It still does the job it was added for — a burst of people
 * asking the same question about a news event resolves to one upstream call
 * per instance instead of one per user.
 *
 * If the cache ever needs to be global, the right move is Upstash Redis (one
 * HTTP client, edge-compatible, and already the natural home for the rate
 * limiter this endpoint needs), not Firestore.
 */
const CACHE_TTL_MS = 6 * 60 * 60 * 1000;
const CACHE_MAX_ENTRIES = 120;

interface CacheEntry {
  value: SearchAnswer;
  storedAt: number;
}

const memoryCache = new Map<string, CacheEntry>();

function readCache(key: string): SearchAnswer | null {
  const entry = memoryCache.get(key);
  if (!entry) return null;
  if (Date.now() - entry.storedAt > CACHE_TTL_MS) {
    memoryCache.delete(key);
    return null;
  }
  return { ...entry.value, fromCache: true };
}

function writeCache(key: string, value: SearchAnswer): void {
  if (memoryCache.size >= CACHE_MAX_ENTRIES) {
    // Map preserves insertion order, so the first key is the oldest.
    const oldest = memoryCache.keys().next().value;
    if (oldest !== undefined) memoryCache.delete(oldest);
  }
  memoryCache.set(key, { value, storedAt: Date.now() });
}

// ── Tavily ───────────────────────────────────────────────────────────────────

interface TavilyResult {
  title?: string;
  url?: string;
  content?: string;
  score?: number;
}

async function callTavily(
  query: string,
  key: string,
): Promise<{ answer: string; sources: { title: string; url: string }[] } | null> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), SEARCH_TIMEOUT_MS);

  try {
    const res = await fetch('https://api.tavily.com/search', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        api_key: key,
        query,
        // "advanced" costs more but returns a synthesised answer alongside
        // results, which is what we need — we are not showing a link list.
        search_depth: 'advanced',
        include_answer: true,
        max_results: 5,
        // Government and news sites are what these questions are about.
        include_domains: [],
      }),
      signal: controller.signal,
    });

    clearTimeout(timer);
    if (!res.ok) return null;

    const data: any = await res.json();
    const results: TavilyResult[] = Array.isArray(data.results) ? data.results : [];

    const sources = results
      .filter((r): r is TavilyResult & { url: string } => !!r.url)
      .slice(0, 4)
      .map(r => ({
        title: (r.title || r.url).toString().slice(0, 200),
        url: r.url.toString(),
      }));

    // Prefer Tavily's own synthesised answer; fall back to the top snippet so we
    // are never left with sources but no statement.
    const answer =
      (typeof data.answer === 'string' && data.answer.trim()) ||
      (results[0]?.content ?? '').trim();

    if (!answer) return null;
    return { answer, sources };
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

// ── Public entry point ───────────────────────────────────────────────────────

/**
 * Answers a factual question from the web, with sources.
 *
 * Returns `available: false` when search could not be performed — the caller
 * MUST then instruct the model to admit it does not know, rather than letting
 * it answer from memory.
 */
export async function searchForAnswer(question: string): Promise<SearchAnswer> {
  const uncached: SearchAnswer = {
    available: false,
    answer: '',
    sources: [],
    query: question,
    fromCache: false,
  };

  if (!searchIsConfigured) {
    return {
      ...uncached,
      caveat: 'Utafutaji wa mtandaoni haujasanidiwa kwenye seva hii.',
    };
  }

  const key = cacheKey(question);
  if (!key) return uncached;

  const cached = readCache(key);
  if (cached) return cached;

  // Rotate keys so one account's monthly quota is not the ceiling.
  const startIndex = Math.floor(Math.random() * TAVILY_KEYS.length);
  for (let i = 0; i < TAVILY_KEYS.length; i++) {
    const k = TAVILY_KEYS[(startIndex + i) % TAVILY_KEYS.length];
    const result = await callTavily(question, k);
    if (result) {
      const answer: SearchAnswer = {
        available: true,
        answer: result.answer,
        sources: result.sources,
        query: question,
        fromCache: false,
      };
      writeCache(key, answer);
      return answer;
    }
  }

  return {
    ...uncached,
    caveat:
      'Utafutaji wa mtandaoni haukupatikana kwa sasa. Usikisia — sema hujui na ' +
      'pendekeza mtumiaji aangalie chanzo rasmi.',
  };
}

/**
 * Builds the extra system-prompt fragment that tells the model what it has.
 *
 * Kept here rather than in the prompt string so the two can never disagree: if
 * search returned nothing, the prompt says so, and the model is told to admit
 * it. That single coupling is what stops the previous behaviour — a confident
 * answer about a person who no longer holds the office.
 */
export function searchContextForPrompt(result: SearchAnswer): string {
  if (!result.available) {
    return `
MAELEZO MUHIMU KUHUSU UKWELI WA HABARI:
Hujapata taarifa yoyote ya mtandaoni kwa swali hili. Kwa hiyo, kwa maswali
kuhusu viongozi wa sasa, ofisi za umma, habari, bei au matukio ya leo:
USIKISIE na USITOE JINA LA MTU YEYOTE kana kwamba ni jibu la uhakika.
Sema wazi kuwa huna taarifa ya sasa, na mwalike mtumiaji kuangalia chanzo
rasmi (mfano tovuti ya Ofisi ya Waziri Mkuu, au habari za kuaminika).
Ni afadhali kusema "sina uhakika" kuliko kutoa jina lisilo sahihi.
`;
  }

  const sourceList = result.sources
    .map((s, i) => `[${i + 1}] ${s.title} — ${s.url}`)
    .join('\n');

  return `
TAARIFA YA MTANDAONI (imeshakaguliwa leo):
${result.answer}

VYANZO:
${sourceList}

Tumia taarifa hii kujibu swali. Jibu kwa ufupi na kwa lugha ya mtumiaji.
Taja chanzo kwa namba, mfano "(chanzo 1)". USIONGEZE ukweli wowote usio
kwenye taarifa hii — kama taarifa haitoshi, sema inavyokosekana.
`;
}
