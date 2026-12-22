// Personal vocabulary: a local JSON file that swaps the app's wording for the person's own words.
// Validated in full before anything is applied or saved; a rejected file changes nothing.
// Nothing from the file is logged, exported or sent anywhere.

export const VOCAB_SCHEMA_VERSION = 1;
export const VOCAB_MAX_BYTES = 256 * 1024;
export const VOCAB_MAX_ENTRIES = 5000;
export const VOCAB_MAX_KEY = 160;
export const VOCAB_MAX_VALUE = 1000;
const UNSAFE = new Set(['__proto__', 'prototype', 'constructor']);

export type Vocabulary = { schemaVersion: 1; entries: Record<string, string> };
export type VocabResult = { ok: true; vocabulary: Vocabulary; headline: string } | { ok: false; error: string };

const codePoints = (s: string) => [...s].length;

function depth(value: unknown, level = 0): number {
  if (!value || typeof value !== 'object') return level;
  return Math.max(level + 1, ...Object.values(value as Record<string, unknown>).map((v) => depth(v, level + 1)));
}

export function validateVocabulary(text: string): VocabResult {
  if (Buffer.byteLength(text, 'utf8') > VOCAB_MAX_BYTES) return { ok: false, error: 'The file is larger than 256 KB.' };
  let parsed: unknown;
  try { parsed = JSON.parse(text); } catch { return { ok: false, error: 'The file is not valid JSON.' }; }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return { ok: false, error: 'The file must be a JSON object.' };
  if (depth(parsed) > 8) return { ok: false, error: 'The file is nested too deeply.' };
  const obj = parsed as { schemaVersion?: unknown; entries?: unknown };
  if (obj.schemaVersion !== VOCAB_SCHEMA_VERSION) return { ok: false, error: 'Unsupported schemaVersion; expected 1.' };
  if (!obj.entries || typeof obj.entries !== 'object' || Array.isArray(obj.entries)) return { ok: false, error: '"entries" must be an object.' };
  const keys = Object.keys(obj.entries);
  if (keys.length > VOCAB_MAX_ENTRIES) return { ok: false, error: 'The file has too many entries.' };
  const entries: Record<string, string> = Object.create(null);
  for (const key of keys) {
    const value = (obj.entries as Record<string, unknown>)[key];
    if (!key.trim() || codePoints(key) > VOCAB_MAX_KEY || UNSAFE.has(key)) return { ok: false, error: 'An entry has an empty, unsafe or too long key.' };
    if (typeof value !== 'string' || codePoints(value) > VOCAB_MAX_VALUE) return { ok: false, error: 'Every replacement must be text of at most 1000 characters.' };
    entries[key] = value;
  }
  const headline = (entries['private vocabulary'] ?? '').trim() || 'Personal wording applied';
  return { ok: true, vocabulary: { schemaVersion: 1, entries: { ...entries } }, headline };
}
