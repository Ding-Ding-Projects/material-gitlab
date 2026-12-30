import test from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readFile } from 'node:fs/promises';

const require = createRequire(import.meta.url);
const { HOST_ACTIONS, isHostAction, parseHealth, safeExternalUrl } = require('../dist/core/actions.js');
const { readSettings, validateSettings, writeSettings } = require('../dist/core/envFile.js');
const { parseReleases, versionOf, isNewer } = require('../dist/core/releases.js');

test('only the five host.ps1 commands are reachable', () => {
  assert.deepEqual(Object.values(HOST_ACTIONS).sort(), ['health', 'logs-tail', 'status', 'stop', 'up']);
  for (const bad of ['', 'up', 'down', 'reset', '__proto__', 'constructor', 'start; rm', null, 1]) {
    assert.equal(isHostAction(bad), false, String(bad));
  }
  for (const good of Object.keys(HOST_ACTIONS)) assert.equal(isHostAction(good), true);
});

test('every host action exists as a command in host.ps1', async () => {
  const script = await readFile(new URL('../../../deploy/windows/host.ps1', import.meta.url), 'utf8');
  for (const command of Object.values(HOST_ACTIONS)) {
    assert.match(script, new RegExp(`^\\s*'${command}'\\s*\\{`, 'm'), command);
  }
});

test('health output is parsed and the address is constrained', () => {
  const ok = parseHealth('  docker: running\r\n  container: running healthy\r\n  address: http://192.168.1.20:8929\r\n');
  assert.deepEqual(ok, { docker: 'running', container: 'running healthy', address: 'http://192.168.1.20:8929' });
  const odd = parseHealth('  docker: maybe\n  address: javascript:alert(1)\n');
  assert.deepEqual(odd, { docker: 'unknown', container: 'absent', address: null });
});

test('external URLs are limited to http and https', () => {
  assert.equal(safeExternalUrl('http://gitlab.local:8929'), 'http://gitlab.local:8929/');
  for (const bad of ['file:///C:/Windows', 'javascript:alert(1)', 'ms-settings:', 'not a url', 42]) {
    assert.equal(safeExternalUrl(bad), null, String(bad));
  }
});

test('.env settings round-trip and keep unrelated lines', () => {
  const before = '# comment\r\nGITLAB_HOSTNAME=192.168.1.20\r\nGITLAB_ROOT_PASSWORD=keep-me\r\nGITLAB_MEMORY_LIMIT=10g\r\n';
  const read = readSettings(before);
  assert.deepEqual(read, { hostname: '192.168.1.20', httpPort: 8929, sshPort: 2229, memoryGb: 10, cpus: 4 });
  const after = writeSettings(before, { ...read, httpPort: 9000, memoryGb: 12 });
  assert.match(after, /^# comment\r\n/);
  assert.match(after, /^GITLAB_ROOT_PASSWORD=keep-me\r$/m);
  assert.match(after, /^GITLAB_MEMORY_LIMIT=12g\r$/m);
  assert.match(after, /^GITLAB_HTTP_PORT=9000\r$/m);
  assert.deepEqual(readSettings(after), { ...read, httpPort: 9000, memoryGb: 12 });
});

test('settings validation rejects unsafe or impossible values', () => {
  const good = { hostname: 'gitlab.lan', httpPort: 8929, sshPort: 2229, memoryGb: 8, cpus: 4 };
  assert.equal(validateSettings(good).ok, true);
  const cases = [
    [{ hostname: 'evil\nGITLAB_X=1' }, 'hostname'],
    [{ hostname: '-bad' }, 'hostname'],
    [{ httpPort: 80 }, 'httpPort'],
    [{ sshPort: 70000 }, 'sshPort'],
    [{ sshPort: 8929 }, 'samePorts'],
    [{ memoryGb: 2 }, 'memoryGb'],
    [{ cpus: 0.5 }, 'cpus'],
  ];
  for (const [patch, error] of cases) {
    const result = validateSettings({ ...good, ...patch });
    assert.equal(result.ok, false, JSON.stringify(patch));
    assert.ok(result.errors.includes(error), `${JSON.stringify(patch)} -> ${result.errors}`);
  }
  assert.equal(validateSettings(null).ok, false);
});

test('Squirrel RELEASES index parsing and version comparison', () => {
  const sha = 'A'.repeat(40);
  const index = parseReleases(`\uFEFF${sha} material-gitlab-deployer-0.2.0-full.nupkg 123\r\nnot a line\r\n${'b'.repeat(40)} material-gitlab-deployer-0.2.0-delta.nupkg 9\r\n`);
  assert.equal(index.length, 2);
  assert.deepEqual(index[0], { sha1: sha, file: 'material-gitlab-deployer-0.2.0-full.nupkg', size: 123 });
  assert.equal(versionOf(index[0].file), '0.2.0');
  assert.equal(versionOf(index[1].file), null);
  assert.equal(isNewer('0.10.0', '0.9.9'), true);
  assert.equal(isNewer('0.2.0', '0.2.0'), false);
  assert.equal(isNewer('0.1.9', '0.2.0'), false);
});

test('update coming soon: picks the live run and summarizes jobs and steps safely', () => {
  const { pickBuilding, summarize, stepState, estimateMinutes } = require('../dist/core/building.js');
  const runs = [
    { id: 9, run_number: 140, status: 'in_progress', conclusion: null, head_sha: 'abcdef1234567890', created_at: '2026-12-22T20:00:00Z', run_started_at: '2026-12-22T20:00:00Z', updated_at: '2026-12-22T20:05:00Z', html_url: 'https://github.com/Ding-Ding-Projects/material-gitlab/actions/runs/9', display_title: 'Add FAQ' },
    { id: 8, run_number: 139, status: 'completed', conclusion: 'success', head_sha: '1', created_at: '2026-12-22T19:00:00Z', run_started_at: '2026-12-22T19:00:00Z', updated_at: '2026-12-22T19:20:00Z', html_url: 'x' },
    { id: 7, run_number: 138, status: 'completed', conclusion: 'success', head_sha: '2', created_at: '2026-12-22T18:00:00Z', run_started_at: '2026-12-22T18:00:00Z', updated_at: '2026-12-22T18:30:00Z', html_url: 'x' },
  ];
  assert.equal(pickBuilding(runs, '').id, 9);
  assert.equal(pickBuilding(runs.slice(1), ''), null);
  assert.equal(estimateMinutes(runs), 25);
  assert.equal(stepState('completed', 'failure'), 'failed');
  assert.equal(stepState('queued', null), 'waiting');
  const jobs = [{ name: 'Build', status: 'in_progress', conclusion: null, html_url: 'https://github.com/Ding-Ding-Projects/material-gitlab/actions/runs/9/job/1', steps: [
    { name: 'Checkout', status: 'completed', conclusion: 'success', number: 1 },
    { name: 'Package', status: 'completed', conclusion: 'failure', number: 2 },
    { name: 'Publish', status: 'queued', conclusion: null, number: 3 },
  ] }, { name: 'Evil', status: 'queued', conclusion: null, html_url: 'https://evil.example/', steps: [] }];
  const b = summarize(runs[0], jobs, runs);
  assert.equal(b.state, 'building');
  assert.equal(b.run, 140);
  assert.equal(b.done, 1);
  assert.equal(b.total, 3);
  assert.equal(b.failedAt, 'Build › Package');
  assert.equal(b.jobs[0].steps[1].url, 'https://github.com/Ding-Ding-Projects/material-gitlab/actions/runs/9/job/1#step:2:1');
  assert.equal(b.jobs[1].url, 'https://github.com/Ding-Ding-Projects/material-gitlab/actions');
});

test('command on PATH: added once, other entries untouched, removed cleanly', () => {
  const { addToPath, removeFromPath, launcherScript } = require('../dist/core/pathLauncher.js');
  const dir = 'C:\\Users\\a\\AppData\\Local\\MaterialGitLab\\bin';
  const before = '%USERPROFILE%\\bin;C:\\Tools';
  const added = addToPath(before, dir);
  assert.equal(added, `${before};${dir}`);
  assert.equal(addToPath(added, dir), added);
  assert.equal(addToPath(added, `${dir.toLowerCase()}\\`), added);
  assert.equal(removeFromPath(added, dir), before);
  assert.equal(removeFromPath(before, dir), before);
  assert.equal(addToPath('', dir), dir);
  assert.match(launcherScript('C:\\x\\Update.exe', 'Material GitLab Host.exe'), /^@echo off\r\n"C:\\x\\Update\.exe" --processStart "Material GitLab Host\.exe" --process-start-args %\*\r\n$/);
});

test('the Host and Instant copies of the PATH helper match', async () => {
  const a = await readFile(new URL('../src/core/pathLauncher.ts', import.meta.url), 'utf8');
  const b = await readFile(new URL('../../material-gitlab-instant/src/main/pathLauncher.ts', import.meta.url), 'utf8');
  const strip = (s) => s.split('\n').filter((l) => !l.includes('pathLauncher.ts')).join('\n');
  assert.equal(strip(a), strip(b));
  const main = await readFile(new URL('../src/main.ts', import.meta.url), 'utf8');
  assert.match(main, /syncCommandOnPath\(flag, 'material-gitlab-host'/);
  assert.match(main, /if \(before === null\) return;/);
});

test('personal vocabulary: validated in full, bounded, headline from the file', () => {
  const { validateVocabulary } = require('../dist/core/vocabulary.js');
  const good = validateVocabulary(JSON.stringify({ schemaVersion: 1, entries: { 'download machine': 'helper', 'private vocabulary': 'My words' } }));
  assert.equal(good.ok, true);
  assert.equal(good.headline, 'My words');
  assert.equal(validateVocabulary(JSON.stringify({ schemaVersion: 1, entries: { a: 'b' } })).headline, 'Personal wording applied');
  for (const bad of ['nope', '[]', JSON.stringify({ schemaVersion: 2, entries: {} }), JSON.stringify({ schemaVersion: 1, entries: { a: 1 } }),
    JSON.stringify({ schemaVersion: 1, entries: { ['x'.repeat(161)]: 'y' } }), JSON.stringify({ schemaVersion: 1, entries: { a: 'y'.repeat(1001) } }),
    '{"schemaVersion":1,"entries":{"__proto__":"x"}}', 'x'.repeat(256 * 1024 + 1)]) {
    assert.equal(validateVocabulary(bad).ok, false, bad.slice(0, 40));
  }
});

test('Base64 toolkit: every variant round trips, strict errors give the exact offset', async () => {
  const { readFile: rf } = await import('node:fs/promises');
  const src = await rf(new URL('../src/renderer/base64.js', import.meta.url), 'utf8');
  const sandbox = {};
  new Function('globalThis', 'window', 'TextEncoder', 'TextDecoder', 'crypto', src)(sandbox, sandbox, TextEncoder, TextDecoder, globalThis.crypto);
  const B = sandbox.MaterialBase64;
  const bytes = Uint8Array.from({ length: 1001 }, (_, i) => (i * 37) % 256);
  for (const variant of ['standard', 'url', 'mime']) for (const pad of [true, false]) {
    const text = B.encode(bytes, { variant, pad });
    const back = B.decode(text, { variant, strict: variant === 'url' || pad });
    assert.equal(back.ok, true, `${variant} ${pad}`);
    assert.deepEqual([...back.bytes], [...bytes]);
  }
  assert.equal(B.encode(bytes), Buffer.from(bytes).toString('base64'));
  assert.equal(B.encode(bytes, { variant: 'url', pad: false }), Buffer.from(bytes).toString('base64url'));
  assert.deepEqual(B.decode('Zm9v!'), { ok: false, offset: 4, error: '"!" is not a Base64 character' });
  assert.equal(B.decode('Zm8').ok, false);
  assert.equal(B.decode('Zm 8', { strict: false }).ok, true);
  assert.equal(B.parseDataUrl(B.buildDataUrl('text/plain', B.textToBytes('hi', 'utf-8'))).mime, 'text/plain');
  assert.equal(B.sniff(Uint8Array.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])), 'image/png');
  assert.equal(B.bytesToText(B.textToBytes('héllo', 'utf-16le'), 'utf-16le'), 'héllo');
  assert.equal((await B.sha256(B.textToBytes('abc', 'utf-8'))).slice(0, 8), 'ba7816bf');
});

test('Actions disabled: GitHub 422 says so, other errors stay ordinary', () => {
  const { classifyActionsError } = require('../dist/core/building.js');
  const org = classifyActionsError(422, JSON.stringify({ message: 'Actions has been disabled for this organization.' }), 'checking');
  assert.equal(org.state, 'disabled');
  assert.equal(org.scope, 'organization');
  assert.equal(org.account, 'Ding-Ding-Projects');
  assert.equal(org.message, 'Actions has been disabled for this organization.');
  assert.equal(classifyActionsError(422, JSON.stringify({ message: 'Actions is disabled for this repository.' }), 'x').scope, 'repository');
  assert.equal(classifyActionsError(422, JSON.stringify({ message: 'Validation Failed' }), 'x'), null);
  assert.equal(classifyActionsError(500, JSON.stringify({ message: 'Actions has been disabled' }), 'x'), null);
});

test('drawing board: pen widths, Shift lock, partial erase and SVG export', async () => {
  const { readFile: rf } = await import('node:fs/promises');
  const src = await rf(new URL('../src/renderer/draw.js', import.meta.url), 'utf8');
  const sandbox = {};
  new Function('globalThis', 'window', src)(sandbox, sandbox);
  const D = sandbox.MaterialDraw;
  assert.equal(D.PENS.length, 7);
  const by = (id) => D.PENS.find((p) => p.id === id);
  assert.ok(D.segmentWidth(by('pen'), 1, 0, 0) > D.segmentWidth(by('pen'), 1, 3, 0), 'pen thins with speed');
  assert.equal(D.segmentWidth(by('fineliner'), 1, 0, 0), D.segmentWidth(by('fineliner'), 1, 3, 0), 'fineliner is constant');
  assert.notEqual(D.segmentWidth(by('fountain'), 1, 1, 0), D.segmentWidth(by('fountain'), 1, 1, Math.PI / 4), 'fountain pen follows direction');
  const locked = D.lockPoint({ x: 0, y: 0 }, { x: 10, y: 1, t: 5 });
  assert.equal(Math.round(locked.y), 0);
  const stroke = { pen: 'pen', colour: '#000', size: 1, points: [0, 10, 20, 30, 40].map((x, i) => ({ x, y: 0, t: i })) };
  const cut = D.eraseAt([stroke], 20, 0, 2);
  assert.equal(cut.length, 2, 'erasing the middle splits the stroke');
  const svg = D.toSvg(cut, 100, 50, '#fff');
  assert.match(svg, /^<svg xmlns="http:\/\/www\.w3\.org\/2000\/svg" width="100" height="50"/);
  assert.equal((svg.match(/<line /g) || []).length, 2);
  // Presets for a blank board: "defaults" equals a fresh board, and a preset leaves strokes alone.
  const fresh = { strokes: [stroke], ...D.DEFAULTS };
  assert.deepEqual(JSON.parse(JSON.stringify(D.applyPreset({ ...fresh, paper: 'dots', pen: 'brush' }, 'defaults'))), JSON.parse(JSON.stringify(fresh)));
  assert.equal(D.applyPreset(fresh, 'squared').paper, 'squared');
  assert.equal(D.applyPreset(fresh, 'squared').strokes, fresh.strokes);
  assert.equal(D.applyPreset(fresh, 'nope'), fresh);
  assert.ok(D.PRESETS.every((p) => p.label && p.sets && p.sets.paper));
});

test('private problem log: redaction, grouping, stable batch ids, hourly limit and safety checks', () => {
  const P = require('../dist/core/problemLog.js');
  let q = [];
  q = P.addRecord(q, { category: 'host-action', code: 'start:1', at: '2026-12-22T10:00:00Z', version: '1.0.0' });
  q = P.addRecord(q, { category: 'host-action', code: 'start:1', at: '2026-12-22T11:00:00Z', version: '1.0.1' });
  q = P.addRecord(q, { category: 'Host Action C:\\Users\\tom secret=abc', code: 'x y', at: '2026-12-22T09:00:00Z', version: '1' });
  assert.equal(q[2].category, 'hostactionc:userstomsecretabc');
  assert.doesNotMatch(JSON.stringify(q), /[\\ =]/);
  const b1 = P.makeBatch(q, new Date('2026-12-22T12:00:00Z'));
  const b2 = P.makeBatch(q, new Date('2026-12-22T13:00:00Z'));
  assert.equal(b1.id, b2.id, 'same records, same batch id');
  assert.equal(b1.entries[0].count, 2);
  assert.deepEqual(b1.entries[0].versions, ['1.0.0', '1.0.1']);
  assert.equal(P.batchPath(b1), `problems/2026/12/22/${b1.id}.json`);
  assert.equal(P.nextAttempt(1000, 0), 1000 + P.HOUR);
  assert.equal(P.nextAttempt(1000, 3), 1000 + P.HOUR + 4 * P.HOUR);
  const saved = { login: 'me', id: 5, owner: 'me', name: 'log' };
  assert.deepEqual(P.sendBlockers(saved, { login: 'me', owner: 'me', name: 'log', id: 5, private: true, push: true }), []);
  assert.deepEqual(P.sendBlockers(saved, { login: 'other', owner: 'me', name: 'log2', id: 5, private: false, push: false }), ['account-changed', 'repo-renamed', 'repo-public', 'no-write-access']);
  assert.equal(P.makeBatch([], new Date()), null);
});

test('API runner: Postman variable precedence, prepared requests and collection round trip', () => {
  const A = require('../dist/core/apiRunner.js');
  const scopes = { local: [{ key: 'a', value: 'local' }], environment: [{ key: 'a', value: 'env' }, { key: 'host', value: 'https://example.test' }], collection: [{ key: 'b', value: 'col' }], global: [{ key: 'b', value: 'glob' }, { key: 'c', value: 'glob', enabled: false }] };
  assert.deepEqual(A.resolve('{{a}} {{b}} {{c}}', scopes), { text: 'local col {{c}}', missing: ['c'] });
  const req = { ...A.blankRequest(), method: 'POST', url: '{{host}}/v1/items', query: [{ key: 'q', value: '{{b}}' }], headers: [{ key: 'X-Off', value: '1', enabled: false }], auth: { type: 'bearer', token: 'tok' }, body: { mode: 'raw', raw: '{"a":"{{a}}"}', language: 'json' } };
  const p = A.prepare(req, scopes);
  assert.equal(p.ok, true);
  assert.equal(p.url, 'https://example.test/v1/items?q=col');
  assert.equal(p.headers.Authorization, 'Bearer tok');
  assert.equal(p.headers['Content-Type'], 'application/json');
  assert.equal(p.headers['X-Off'], undefined);
  assert.equal(p.body, '{"a":"local"}');
  assert.equal(A.prepare({ ...req, url: 'file:///etc/passwd' }, scopes).error, 'protocol');
  assert.equal(A.prepare({ ...req, method: 'GET' }, scopes).body, undefined);
  const basic = A.prepare({ ...req, auth: { type: 'basic', username: 'u', password: 'p' } }, scopes);
  assert.equal(basic.headers.Authorization, `Basic ${Buffer.from('u:p').toString('base64')}`);
  const col = { name: 'C', variables: [{ key: 'host', value: 'x' }], folders: [{ id: 'f', name: 'Users', items: [req] }], items: [A.blankRequest('Ping')] };
  const back = A.importPostman(JSON.parse(JSON.stringify(A.exportPostman(col))));
  assert.equal(back.name, 'C');
  assert.equal(back.folders[0].name, 'Users');
  assert.equal(back.folders[0].items[0].method, 'POST');
  assert.equal(back.folders[0].items[0].auth.token, 'tok');
  assert.equal(back.folders[0].items[0].body.raw, '{"a":"{{a}}"}');
  assert.equal(back.items[0].name, 'Ping');
  assert.throws(() => A.importPostman({ hello: 1 }));
});

test('Codex reset meter: checked fields, only announced resets count, one-minute limit, stale chance hidden', () => {
  const R = require('../dist/core/resetMeter.js');
  const now = Date.parse('2026-12-30T12:00:00Z');
  const f = R.parseForecast({ probabilities: { rounded_24h: 35, rounded_48h: 140 }, confidence: 'medium', last_reset_at: '2026-12-29T08:00:00Z', age_days: 1.2, updated_at: '2027-02-01T00:00:00Z' }, now);
  assert.equal(f.chance24, 35);
  assert.equal(f.chance48, null, 'a chance above 100 reads as unavailable');
  assert.equal(f.updatedAt, null, 'a time in the future reads as unavailable');
  assert.equal(R.parseForecast(null, now).chance24, null);
  const ev = R.parseTimeline({ events: [
    { id: 'a', announced_at: '2026-12-30T10:00:00Z', group: 'reset', announcement_state: 'announced', summary: 'Reset', url: 'https://x.test/1' },
    { id: 'b', announced_at: '2026-12-30T11:00:00Z', group: 'reset', announcement_state: 'rumoured', summary: 'Maybe', url: 'javascript:alert(1)' },
    { id: 'c', announced_at: '2026-12-30T09:00:00Z', group: 'reset', type: 'banked', announcement_state: 'announced', summary: 'Banked' },
    { id: 'd', announced_at: '2026-12-30T08:00:00Z', group: 'boost', summary: 'Boost' },
    { id: 'e', announced_at: 'not a date', group: 'reset' },
  ] }, now);
  assert.deepEqual(ev.map((e) => [e.id, e.kind]), [['b', 'note'], ['a', 'reset'], ['c', 'banked'], ['d', 'boost']]);
  assert.equal(ev[0].url, null, 'only https links survive');
  assert.equal(R.lastReset(f, ev), Date.parse('2026-12-30T10:00:00Z'), 'an announced reset newer than last_reset_at wins; banked never moves it');
  assert.deepEqual(R.newEvents(ev, ['a', 'b']).map((e) => e.id), ['c', 'd']);
  assert.ok(R.nextReadAt(0, 0, null, 1000) >= 60000, 'never faster than once a minute');
  assert.ok(R.nextReadAt(0, 3, null) > R.nextReadAt(0, 0, null), 'waits longer after failures');
  assert.equal(R.nextReadAt(0, 0, 10 * 60000, 60000), 10 * 60000, 'honours Retry-After');
  assert.equal(R.retryAfterMs('120'), 120000);
  assert.deepEqual(R.shownChance(f, now - 2 * 86400000, now), { c24: null, c48: null, stale: true });
  assert.equal(R.shownChance(f, now - 1000, now).c24, 35);
  assert.equal(R.windowState(now - 1, 5 * 3600000, now).passed, true);
  assert.equal(R.windowState(now + 2.5 * 3600000, 5 * 3600000, now).pct, 50);
});
