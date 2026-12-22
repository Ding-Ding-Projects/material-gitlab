// Private problem log: groups this app's own failures into small, redacted batches that can be
// pushed, at most once an hour, to a private GitHub repository the person owns. Pure functions;
// main.ts does the gh CLI calls and keeps the queue on disk.
import { createHash } from 'node:crypto';

export type ProblemRecord = { category: string; code: string; at: string; version: string };
export type BatchEntry = { category: string; code: string; count: number; first: string; last: string; versions: string[] };
export type Batch = { id: string; createdAt: string; entries: BatchEntry[] };

export const HOUR = 60 * 60 * 1000;
export const MAX_RECORDS = 500;

/** Only short, fixed-shape text survives: no paths, names, arguments, tokens or free text. */
export function redact(value: string): string {
  return String(value).toLowerCase().replace(/[^a-z0-9:._-]/g, '').slice(0, 40) || 'unknown';
}

export function addRecord(queue: ProblemRecord[], record: ProblemRecord): ProblemRecord[] {
  const clean = { category: redact(record.category), code: redact(record.code), at: new Date(record.at).toISOString(), version: redact(record.version) };
  return [...queue, clean].slice(-MAX_RECORDS);
}

export function groupRecords(records: ProblemRecord[]): BatchEntry[] {
  const map = new Map<string, BatchEntry>();
  for (const r of records) {
    const k = `${r.category}|${r.code}`;
    const e = map.get(k) ?? { category: r.category, code: r.code, count: 0, first: r.at, last: r.at, versions: [] };
    e.count += 1;
    if (r.at < e.first) e.first = r.at;
    if (r.at > e.last) e.last = r.at;
    if (!e.versions.includes(r.version)) e.versions.push(r.version);
    map.set(k, e);
  }
  return [...map.values()].sort((a, b) => b.count - a.count || a.category.localeCompare(b.category));
}

/** A batch's id comes from its content, so a retry after a lost acknowledgement reuses it. */
export function makeBatch(records: ProblemRecord[], now: Date): Batch | null {
  if (!records.length) return null;
  const entries = groupRecords(records);
  const id = createHash('sha256').update(JSON.stringify(entries)).digest('hex').slice(0, 16);
  return { id, createdAt: now.toISOString(), entries };
}

export function batchPath(batch: Batch): string {
  const d = batch.createdAt.slice(0, 10).split('-');
  return `problems/${d[0]}/${d[1]}/${d[2]}/${batch.id}.json`;
}

/** When the next automatic send may happen: an hour after the last one, longer after failures. */
export function nextAttempt(lastSentAt: number, failures: number): number {
  const backoff = failures ? Math.min(24, 2 ** (failures - 1)) * HOUR : 0;
  return lastSentAt ? lastSentAt + HOUR + backoff : backoff ? Date.now() + backoff : 0;
}

export type RepoCheck = { login: string; owner: string; name: string; id: number; private: boolean; push: boolean };
/** Every reason a send must pause instead of writing. Empty means safe to send. */
export function sendBlockers(saved: { login: string; id: number; owner: string; name: string }, now: RepoCheck): string[] {
  const out: string[] = [];
  if (now.login !== saved.login) out.push('account-changed');
  if (now.id !== saved.id) out.push('repo-changed');
  if (now.owner !== saved.owner || now.name !== saved.name) out.push('repo-renamed');
  if (!now.private) out.push('repo-public');
  if (!now.push) out.push('no-write-access');
  return out;
}
