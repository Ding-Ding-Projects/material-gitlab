// Codex reset meter: pure parts. Data comes from codex-reset.com, an independent community
// tracker with no tie to OpenAI. Every field is checked before use, a rising chance is never a
// reset, and the person's own typed reset times never leave this computer (they are not inputs
// to anything here that touches the network).

export const SOURCE = 'https://codex-reset.com/';
export const FORECAST_URL = 'https://codex-reset.com/api/forecast';
export const TIMELINE_URL = 'https://codex-reset.com/api/timeline';
export const MIN_INTERVAL = 60_000; // the source's own limit: once a minute per address
export const DEFAULT_INTERVAL = 5 * 60_000;
export const STALE_CHANCE_AFTER = 24 * 60 * 60_000;

export type Forecast = { chance24: number | null; chance48: number | null; confidence: string | null; lastResetAt: number | null; ageDays: number | null; officialSignal: string | null; updatedAt: number | null };
export type Kind = 'reset' | 'banked' | 'boost' | 'unlock' | 'credits' | 'note';
export type Event = { id: string; at: number; kind: Kind; state: string; summary: string; url: string | null };

const time = (v: unknown, now: number): number | null => {
  if (typeof v !== 'string' && typeof v !== 'number') return null;
  const t = new Date(v).getTime();
  return Number.isFinite(t) && t <= now + 5 * 60_000 ? t : null; // a past time far in the future reads as unavailable
};
const pct = (v: unknown): number | null => (typeof v === 'number' && Number.isFinite(v) && v >= 0 && v <= 100 ? v : null);
const word = (v: unknown, max = 40): string | null => (typeof v === 'string' && v.trim() ? v.trim().slice(0, max) : null);

export function parseForecast(json: unknown, now = Date.now()): Forecast {
  const j = (json && typeof json === 'object' ? json : {}) as Record<string, unknown>;
  const p = (j.probabilities && typeof j.probabilities === 'object' ? j.probabilities : {}) as Record<string, unknown>;
  const age = typeof j.age_days === 'number' && Number.isFinite(j.age_days) && j.age_days >= 0 ? j.age_days : null;
  return { chance24: pct(p.rounded_24h), chance48: pct(p.rounded_48h), confidence: word(j.confidence), lastResetAt: time(j.last_reset_at, now), ageDays: age, officialSignal: word(j.official_signal, 80), updatedAt: time(j.updated_at, now) };
}

/** The kind of an event: only an announced event in the reset group is a reset. */
export function kindOf(group: unknown, type: unknown, state: unknown): Kind {
  const g = String(group ?? '').toLowerCase();
  const t = String(type ?? '').toLowerCase();
  const s = String(state ?? '').toLowerCase();
  if (g === 'reset' && (t.includes('bank') || s.includes('bank'))) return 'banked';
  if (g === 'reset') return s === 'announced' ? 'reset' : 'note';
  if (g === 'boost' || g === 'unlock' || g === 'credits') return g;
  return 'note';
}

export function parseTimeline(json: unknown, now = Date.now(), limit = 50): Event[] {
  const events = (json && typeof json === 'object' && Array.isArray((json as { events?: unknown }).events) ? (json as { events: unknown[] }).events : []);
  const out: Event[] = [];
  for (const raw of events.slice(0, 200)) {
    if (!raw || typeof raw !== 'object') continue;
    const e = raw as Record<string, unknown>;
    const id = word(e.id, 120); const at = time(e.announced_at, now);
    if (!id || at == null) continue;
    let url: string | null = null;
    if (typeof e.url === 'string') { try { const u = new URL(e.url); if (u.protocol === 'https:') url = u.toString(); } catch { /* not a link */ } }
    out.push({ id, at, kind: kindOf(e.group, e.type, e.announcement_state), state: word(e.announcement_state) ?? '', summary: word(e.summary, 280) ?? '', url });
  }
  return out.sort((a, b) => b.at - a.at).slice(0, limit);
}

/** The newest confirmed global reset: an announced reset event or last_reset_at, whichever is later. */
export function lastReset(f: Forecast | null, events: Event[]): number | null {
  const fromEvents = events.filter((e) => e.kind === 'reset').reduce<number | null>((m, e) => (m == null || e.at > m ? e.at : m), null);
  const a = f?.lastResetAt ?? null;
  return a == null ? fromEvents : fromEvents == null ? a : Math.max(a, fromEvents);
}

/** Events that have not been celebrated yet; `seen` survives restarts. */
export function newEvents(events: Event[], seen: string[]): Event[] {
  const s = new Set(seen);
  return events.filter((e) => !s.has(e.id));
}

/** The chance is hidden once the reading is more than a day old; the last reset stays. */
export function shownChance(f: Forecast | null, readAt: number | null, now = Date.now()): { c24: number | null; c48: number | null; stale: boolean } {
  if (!f || readAt == null) return { c24: null, c48: null, stale: false };
  const stale = now - readAt > STALE_CHANCE_AFTER;
  return stale ? { c24: null, c48: null, stale } : { c24: f.chance24, c48: f.chance48, stale };
}

/** When the next read may happen: never sooner than a minute, longer after each failure and after Retry-After. */
export function nextReadAt(lastAt: number, failures: number, retryAfterMs: number | null, interval = DEFAULT_INTERVAL): number {
  const base = Math.max(MIN_INTERVAL, interval);
  const backoff = failures ? Math.min(60 * 60_000, base * 2 ** Math.min(failures, 6)) : base;
  return lastAt + Math.max(backoff, retryAfterMs ?? 0, MIN_INTERVAL);
}

export function retryAfterMs(header: string | null, now = Date.now()): number | null {
  if (!header) return null;
  const secs = Number(header);
  if (Number.isFinite(secs) && secs >= 0) return Math.min(secs, 86_400) * 1000;
  const at = new Date(header).getTime();
  return Number.isFinite(at) ? Math.max(0, Math.min(at - now, 86_400_000)) : null;
}

/** A personal window (5 hours or weekly): how full it is and whether it should have reset. */
export function windowState(resetAt: number | null, lengthMs: number, now = Date.now()): { pct: number; leftMs: number; passed: boolean } | null {
  if (resetAt == null || !Number.isFinite(resetAt)) return null;
  const leftMs = resetAt - now;
  if (leftMs <= 0) return { pct: 100, leftMs: 0, passed: true };
  const pctDone = Math.max(0, Math.min(100, 100 - (leftMs / lengthMs) * 100));
  return { pct: Math.round(pctDone), leftMs, passed: false };
}

export function since(ms: number): string {
  const m = Math.max(0, Math.floor(ms / 60_000));
  const d = Math.floor(m / 1440); const h = Math.floor((m % 1440) / 60); const mm = m % 60;
  return d ? `${d}d ${h}h` : h ? `${h}h ${mm}m` : `${mm}m`;
}
