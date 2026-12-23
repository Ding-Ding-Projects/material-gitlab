// API runner: the pure parts of the Tools > API page. Variables resolve with Postman's
// precedence (request locals, then the active environment, then collection, then globals),
// requests are checked before they leave, and Postman v2.1 collections import and export
// without losing what this runner understands. main.ts does the network call.

export const METHODS = ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'HEAD', 'OPTIONS'] as const;
export type Method = (typeof METHODS)[number];
export type KV = { key: string; value: string; enabled?: boolean };
export type Auth =
  | { type: 'none' }
  | { type: 'bearer'; token: string }
  | { type: 'basic'; username: string; password: string }
  | { type: 'apikey'; key: string; value: string; in: 'header' | 'query' };
export type Body = { mode: 'none' } | { mode: 'raw'; raw: string; language: 'json' | 'text' | 'xml' } | { mode: 'urlencoded'; urlencoded: KV[] };
export type ApiRequest = { id: string; name: string; method: Method; url: string; headers: KV[]; query: KV[]; auth: Auth; body: Body };
export type Folder = { id: string; name: string; items: ApiRequest[] };
export type Collection = { name: string; variables: KV[]; folders: Folder[]; items: ApiRequest[] };
export type Scopes = { local?: KV[]; environment?: KV[]; collection?: KV[]; global?: KV[] };

const on = (list: KV[] | undefined) => (list ?? []).filter((v) => v.enabled !== false && v.key);

/** Replaces {{name}} using Postman's order; unknown names stay as written and are reported. */
export function resolve(text: string, scopes: Scopes): { text: string; missing: string[] } {
  const order = [scopes.local, scopes.environment, scopes.collection, scopes.global];
  const missing: string[] = [];
  const out = String(text).replace(/\{\{\s*([A-Za-z0-9_.$-]+)\s*\}\}/g, (whole, name: string) => {
    for (const list of order) {
      const hit = on(list).find((v) => v.key === name);
      if (hit) return hit.value;
    }
    if (!missing.includes(name)) missing.push(name);
    return whole;
  });
  return { text: out, missing };
}

export type Prepared = { ok: true; method: Method; url: string; headers: Record<string, string>; body?: string; missing: string[] } | { ok: false; error: string; missing: string[] };

/** Builds the exact request that will be sent, or says why it can't be sent. */
export function prepare(req: ApiRequest, scopes: Scopes): Prepared {
  const missing: string[] = [];
  const r = (s: string) => { const x = resolve(s, scopes); for (const m of x.missing) if (!missing.includes(m)) missing.push(m); return x.text; };
  if (!METHODS.includes(req.method)) return { ok: false, error: 'method', missing };
  let url: URL;
  try { url = new URL(r(req.url)); } catch { return { ok: false, error: 'url', missing }; }
  if (url.protocol !== 'http:' && url.protocol !== 'https:') return { ok: false, error: 'protocol', missing };
  for (const q of on(req.query)) url.searchParams.append(r(q.key), r(q.value));
  const headers: Record<string, string> = {};
  for (const hd of on(req.headers)) headers[r(hd.key)] = r(hd.value);
  const a = req.auth;
  if (a.type === 'bearer') headers.Authorization = `Bearer ${r(a.token)}`;
  else if (a.type === 'basic') headers.Authorization = `Basic ${Buffer.from(`${r(a.username)}:${r(a.password)}`).toString('base64')}`;
  else if (a.type === 'apikey') { if (a.in === 'header') headers[r(a.key)] = r(a.value); else url.searchParams.append(r(a.key), r(a.value)); }
  let body: string | undefined;
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    if (req.body.mode === 'raw') {
      body = r(req.body.raw);
      const types = { json: 'application/json', text: 'text/plain', xml: 'application/xml' };
      if (!Object.keys(headers).some((k) => k.toLowerCase() === 'content-type')) headers['Content-Type'] = types[req.body.language];
    } else if (req.body.mode === 'urlencoded') {
      body = new URLSearchParams(on(req.body.urlencoded).map((p) => [r(p.key), r(p.value)])).toString();
      headers['Content-Type'] = 'application/x-www-form-urlencoded';
    }
  }
  return { ok: true, method: req.method, url: url.toString(), headers, body, missing };
}

let counter = 0;
export const newId = () => `r${Date.now().toString(36)}${(counter++).toString(36)}`;
export function blankRequest(name = 'New request'): ApiRequest {
  return { id: newId(), name, method: 'GET', url: '', headers: [], query: [], auth: { type: 'none' }, body: { mode: 'none' } };
}

type PmKV = { key?: string; value?: unknown; disabled?: boolean };
type PmItem = { name?: string; item?: PmItem[]; request?: { method?: string; url?: string | { raw?: string; query?: PmKV[] }; header?: PmKV[]; body?: { mode?: string; raw?: string; urlencoded?: PmKV[]; options?: { raw?: { language?: string } } }; auth?: { type?: string; bearer?: PmKV[]; basic?: PmKV[]; apikey?: PmKV[] } } };
const kv = (list?: PmKV[]): KV[] => (list ?? []).map((x) => ({ key: String(x.key ?? ''), value: String(x.value ?? ''), enabled: !x.disabled }));
const pick = (list: PmKV[] | undefined, key: string) => String((list ?? []).find((x) => x.key === key)?.value ?? '');

function fromPmRequest(item: PmItem): ApiRequest {
  const q = item.request ?? {};
  const method = String(q.method ?? 'GET').toUpperCase() as Method;
  const rawUrl = typeof q.url === 'string' ? q.url : q.url?.raw ?? '';
  const [base] = rawUrl.split('?');
  const query = typeof q.url === 'object' && q.url.query ? kv(q.url.query) : [];
  const a = q.auth;
  const auth: Auth = a?.type === 'bearer' ? { type: 'bearer', token: pick(a.bearer, 'token') }
    : a?.type === 'basic' ? { type: 'basic', username: pick(a.basic, 'username'), password: pick(a.basic, 'password') }
      : a?.type === 'apikey' ? { type: 'apikey', key: pick(a.apikey, 'key'), value: pick(a.apikey, 'value'), in: pick(a.apikey, 'in') === 'query' ? 'query' : 'header' }
        : { type: 'none' };
  const b = q.body;
  const lang = b?.options?.raw?.language;
  const body: Body = b?.mode === 'raw' ? { mode: 'raw', raw: String(b.raw ?? ''), language: lang === 'json' || lang === 'xml' ? lang : 'text' }
    : b?.mode === 'urlencoded' ? { mode: 'urlencoded', urlencoded: kv(b.urlencoded) } : { mode: 'none' };
  return { id: newId(), name: String(item.name ?? 'Request'), method: METHODS.includes(method) ? method : 'GET', url: query.length ? base : rawUrl, headers: kv(q.header), query, auth, body };
}

/** Imports a Postman v2.0 or v2.1 collection. Nested folders flatten to one level, named by path. */
export function importPostman(json: unknown): Collection {
  const c = json as { info?: { name?: string }; item?: PmItem[]; variable?: PmKV[] };
  if (!c || !Array.isArray(c.item)) throw new Error('This is not a Postman collection.');
  const out: Collection = { name: String(c.info?.name ?? 'Imported'), variables: kv(c.variable), folders: [], items: [] };
  const walk = (items: PmItem[], path: string[]) => {
    for (const it of items) {
      if (Array.isArray(it.item)) {
        const name = [...path, String(it.name ?? 'Folder')].join(' / ');
        const folder: Folder = { id: newId(), name, items: it.item.filter((x) => !Array.isArray(x.item)).map(fromPmRequest) };
        out.folders.push(folder);
        walk(it.item.filter((x) => Array.isArray(x.item)), [...path, String(it.name ?? 'Folder')]);
      } else if (!path.length) out.items.push(fromPmRequest(it));
    }
  };
  walk(c.item, []);
  return out;
}

function toPmRequest(r: ApiRequest): PmItem & Record<string, unknown> {
  const kvOut = (list: KV[]) => list.map((x) => ({ key: x.key, value: x.value, ...(x.enabled === false ? { disabled: true } : {}) }));
  const a = r.auth;
  const auth = a.type === 'bearer' ? { type: 'bearer', bearer: [{ key: 'token', value: a.token }] }
    : a.type === 'basic' ? { type: 'basic', basic: [{ key: 'username', value: a.username }, { key: 'password', value: a.password }] }
      : a.type === 'apikey' ? { type: 'apikey', apikey: [{ key: 'key', value: a.key }, { key: 'value', value: a.value }, { key: 'in', value: a.in }] }
        : { type: 'noauth' };
  const body = r.body.mode === 'raw' ? { mode: 'raw', raw: r.body.raw, options: { raw: { language: r.body.language } } }
    : r.body.mode === 'urlencoded' ? { mode: 'urlencoded', urlencoded: kvOut(r.body.urlencoded) } : undefined;
  const qs = r.query.filter((x) => x.enabled !== false).map((x) => `${x.key}=${x.value}`).join('&');
  return { name: r.name, request: { method: r.method, header: kvOut(r.headers), url: { raw: qs ? `${r.url}?${qs}` : r.url, query: kvOut(r.query) }, auth, ...(body ? { body } : {}) } } as PmItem & Record<string, unknown>;
}

/** Exports a Postman v2.1 collection that Postman and Newman open as-is. */
export function exportPostman(c: Collection): unknown {
  return {
    info: { name: c.name, schema: 'https://schema.getpostman.com/json/collection/v2.1.0/collection.json' },
    variable: c.variables.map((v) => ({ key: v.key, value: v.value, ...(v.enabled === false ? { disabled: true } : {}) })),
    item: [...c.folders.map((f) => ({ name: f.name, item: f.items.map(toPmRequest) })), ...c.items.map(toPmRequest)],
  };
}
