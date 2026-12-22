type LocalGitLabConfig = { readonly schemaVersion: 1; readonly origin: string; readonly readinessPath: string };
type ReadinessResult = {
  readonly state: 'ready' | 'not-ready' | 'unreachable' | 'invalid';
  readonly origin: string;
  readonly checkedAt: string;
  readonly status?: number;
  readonly reason?: 'http-error' | 'timeout' | 'network-error' | 'not-ready' | 'invalid-config';
};

type InstantBridge = {
  getConfig(): Promise<LocalGitLabConfig>;
  setConfig(config: unknown): Promise<LocalGitLabConfig>;
  checkReadiness(): Promise<ReadinessResult>;
  openVerifiedInstance(): Promise<{ opened: boolean; origin: string; readiness: ReadinessResult }>;
};

const instantBridge = (window as typeof window & { gitlabInstant?: InstantBridge }).gitlabInstant;

const root = document.querySelector<HTMLDivElement>('#app')!;
if (!root) throw new Error('Renderer root is missing.');
const appRoot: HTMLDivElement = root;

let config: LocalGitLabConfig | undefined;
let readiness: ReadinessResult | undefined;
let busy = false;
let message = 'Load the local configuration, then verify the existing instance.';
// Material Symbols Rounded, filled, 24 px (Apache License 2.0, google/material-design-icons).
const ICONS: Record<string, string> = {
  link: 'M280-280q-83 0-141.5-58.5T80-480q0-83 58.5-141.5T280-680h120q17 0 28.5 11.5T440-640q0 17-11.5 28.5T400-600H280q-50 0-85 35t-35 85q0 50 35 85t85 35h120q17 0 28.5 11.5T440-320q0 17-11.5 28.5T400-280H280Zm80-160q-17 0-28.5-11.5T320-480q0-17 11.5-28.5T360-520h240q17 0 28.5 11.5T640-480q0 17-11.5 28.5T600-440H360Zm200 160q-17 0-28.5-11.5T520-320q0-17 11.5-28.5T560-360h120q50 0 85-35t35-85q0-50-35-85t-85-35H560q-17 0-28.5-11.5T520-640q0-17 11.5-28.5T560-680h120q83 0 141.5 58.5T880-480q0 83-58.5 141.5T680-280H560Z',
  map: 'm574-129-214-75-186 72q-10 4-19.5 2.5T137-136q-8-5-12.5-13.5T120-169v-561q0-13 7.5-23t20.5-15l186-63q6-2 12.5-3t13.5-1q7 0 13.5 1t12.5 3l214 75 186-72q10-4 19.5-2.5T823-824q8 5 12.5 13.5T840-791v561q0 13-7.5 23T812-192l-186 63q-6 2-12.5 3t-13.5 1q-7 0-13.5-1t-12.5-3Zm-14-89v-468l-160-56v468l160 56Z',
  help: 'M478-240q21 0 35.5-14.5T528-290q0-21-14.5-35.5T478-340q-21 0-35.5 14.5T428-290q0 21 14.5 35.5T478-240Zm2 160q-83 0-156-31.5T197-197q-54-54-85.5-127T80-480q0-83 31.5-156T197-763q54-54 127-85.5T480-880q83 0 156 31.5T763-763q54 54 85.5 127T880-480q0 83-31.5 156T763-197q-54 54-127 85.5T480-80Zm4-572q25 0 43.5 16t18.5 40q0 22-13.5 39T502-525q-23 20-40.5 44T444-427q0 14 10.5 23.5T479-394q15 0 25.5-10t13.5-25q4-21 18-37.5t30-31.5q23-22 39.5-48t16.5-58q0-51-41.5-83.5T484-720q-38 0-72.5 16T359-655q-7 12-4.5 25.5T368-609q14 8 29 5t25-17q11-15 27.5-23t34.5-8Z',
  history: 'M480-120q-126 0-223-76.5T131-392q-4-15 6-27.5t27-14.5q16-2 29 6t18 24q24 90 99 147t170 57q117 0 198.5-81.5T760-480q0-117-81.5-198.5T480-760q-69 0-129 32t-101 88h70q17 0 28.5 11.5T360-600q0 17-11.5 28.5T320-560H160q-17 0-28.5-11.5T120-600v-160q0-17 11.5-28.5T160-800q17 0 28.5 11.5T200-760v54q51-64 124.5-99T480-840q75 0 140.5 28.5t114 77q48.5 48.5 77 114T840-480q0 75-28.5 140.5t-77 114q-48.5 48.5-114 77T480-120Zm40-376 100 100q11 11 11 28t-11 28q-11 11-28 11t-28-11L452-452q-6-6-9-13.5t-3-15.5v-159q0-17 11.5-28.5T480-680q17 0 28.5 11.5T520-640v144Z',
  open_in_new: 'M200-120q-33 0-56.5-23.5T120-200v-560q0-33 23.5-56.5T200-840h240q17 0 28.5 11.5T480-800q0 17-11.5 28.5T440-760H200v560h560v-240q0-17 11.5-28.5T800-480q17 0 28.5 11.5T840-440v240q0 33-23.5 56.5T760-120H200Zm560-584L416-360q-11 11-28 11t-28-11q-11-11-11-28t11-28l344-344H600q-17 0-28.5-11.5T560-800q0-17 11.5-28.5T600-840h200q17 0 28.5 11.5T840-800v200q0 17-11.5 28.5T800-560q-17 0-28.5-11.5T760-600v-104Z',
  fact_check: 'M160-120q-33 0-56.5-23.5T80-200v-560q0-33 23.5-56.5T160-840h640q33 0 56.5 23.5T880-760v560q0 33-23.5 56.5T800-120H160Zm200-160q17 0 28.5-11.5T400-320q0-17-11.5-28.5T360-360H240q-17 0-28.5 11.5T200-320q0 17 11.5 28.5T240-280h120Zm222-193-29-29q-12-12-28-11.5T497-501q-11 12-11.5 28t11.5 28l57 57q12 12 28 12t28-12l142-142q12-12 12-28t-12-28q-12-12-28.5-12T695-586L582-473Zm-222 33q17 0 28.5-11.5T400-480q0-17-11.5-28.5T360-520H240q-17 0-28.5 11.5T200-480q0 17 11.5 28.5T240-440h120Zm0-160q17 0 28.5-11.5T400-640q0-17-11.5-28.5T360-680H240q-17 0-28.5 11.5T200-640q0 17 11.5 28.5T240-600h120Z',
  save: 'M200-120q-33 0-56.5-23.5T120-200v-560q0-33 23.5-56.5T200-840h447q16 0 30.5 6t25.5 17l114 114q11 11 17 25.5t6 30.5v447q0 33-23.5 56.5T760-120H200Zm280-120q50 0 85-35t35-85q0-50-35-85t-85-35q-50 0-85 35t-35 85q0 50 35 85t85 35ZM280-560h280q17 0 28.5-11.5T600-600v-80q0-17-11.5-28.5T560-720H280q-17 0-28.5 11.5T240-680v80q0 17 11.5 28.5T280-560Z',
  check_circle: 'm424-408-86-86q-11-11-28-11t-28 11q-11 11-11 28t11 28l114 114q12 12 28 12t28-12l226-226q11-11 11-28t-11-28q-11-11-28-11t-28 11L424-408Zm56 328q-83 0-156-31.5T197-197q-54-54-85.5-127T80-480q0-83 31.5-156T197-763q54-54 127-85.5T480-880q83 0 156 31.5T763-763q54 54 85.5 127T880-480q0 83-31.5 156T763-197q-54 54-127 85.5T480-80Z',
  error: 'M480-280q17 0 28.5-11.5T520-320q0-17-11.5-28.5T480-360q-17 0-28.5 11.5T440-320q0 17 11.5 28.5T480-280Zm0-160q17 0 28.5-11.5T520-480v-160q0-17-11.5-28.5T480-680q-17 0-28.5 11.5T440-640v160q0 17 11.5 28.5T480-440Zm0 360q-83 0-156-31.5T197-197q-54-54-85.5-127T80-480q0-83 31.5-156T197-763q54-54 127-85.5T480-880q83 0 156 31.5T763-763q54 54 85.5 127T880-480q0 83-31.5 156T763-197q-54 54-127 85.5T480-80Z',
  delete_sweep: 'M200-200q-33 0-56.5-23.5T120-280v-360q-17 0-28.5-11.5T80-680q0-17 11.5-28.5T120-720h120v-20q0-17 11.5-28.5T280-780h80q17 0 28.5 11.5T400-740v20h120q17 0 28.5 11.5T560-680q0 17-11.5 28.5T520-640v360q0 33-23.5 56.5T440-200H200Zm440-40q-17 0-28.5-11.5T600-280q0-17 11.5-28.5T640-320h80q17 0 28.5 11.5T760-280q0 17-11.5 28.5T720-240h-80Zm0-160q-17 0-28.5-11.5T600-440q0-17 11.5-28.5T640-480h160q17 0 28.5 11.5T840-440q0 17-11.5 28.5T800-400H640Zm0-160q-17 0-28.5-11.5T600-600q0-17 11.5-28.5T640-640h200q17 0 28.5 11.5T880-600q0 17-11.5 28.5T840-560H640Z',
  style: 'm159-168-34-14q-31-13-41.5-45t3.5-63l72-156v278Zm160 88q-33 0-56.5-23.5T239-160v-240l106 294q3 7 6 13.5t8 12.5h-40Zm206-4q-32 12-62-3t-42-47L243-622q-12-32 2-62.5t46-41.5l302-110q32-12 62 3t42 47l178 488q12 32-2 62.5T827-194L525-84Zm-86-476q17 0 28.5-11.5T479-600q0-17-11.5-28.5T439-640q-17 0-28.5 11.5T399-600q0 17 11.5 28.5T439-560Z',
};
const icon = (name: string): string => `<svg class="icon" viewBox="0 -960 960 960" aria-hidden="true"><path d="${ICONS[name]}" /></svg>`;

// Classic look: swaps the Material stylesheet for plain system controls with no animation.
const LOOK_KEY = 'material-gitlab-instant.classic-look.v1';
let classic = (() => { try { return localStorage.getItem(LOOK_KEY) === '1'; } catch { return false; } })();
function applyLook(): void {
  const link = document.getElementById('look-css');
  const sheet = classic ? './classic.css' : './styles.css';
  if (link && link.getAttribute('href') !== sheet) link.setAttribute('href', sheet);
  document.documentElement.dataset.look = classic ? 'classic' : 'material';
}
applyLook();

type View = 'connect' | 'plan' | 'activity' | 'faq';
type FaqItem = { id: string; q: { en: string; yue: string }; a: { en: string; yue: string } };
const FAQ: FaqItem[] = (window as unknown as { MATERIAL_FAQ?: FaqItem[] }).MATERIAL_FAQ ?? [];
let view: View = 'connect';

type ActivityEntry = { readonly at: string; readonly text: string; readonly ok: boolean };
const ACTIVITY_KEY = 'material-gitlab-instant.activity.v1';
const ACTIVITY_LIMIT = 50;

function loadActivity(): ActivityEntry[] {
  try {
    const parsed: unknown = JSON.parse(localStorage.getItem(ACTIVITY_KEY) ?? '[]');
    if (!Array.isArray(parsed)) return [];
    return parsed.filter((entry): entry is ActivityEntry => typeof entry === 'object' && entry !== null && typeof entry.at === 'string' && typeof entry.text === 'string' && typeof entry.ok === 'boolean').slice(0, ACTIVITY_LIMIT);
  } catch { return []; }
}

let activity: ActivityEntry[] = loadActivity();

function record(text: string, ok: boolean): void {
  activity = [{ at: new Date().toISOString(), text, ok }, ...activity].slice(0, ACTIVITY_LIMIT);
  try { localStorage.setItem(ACTIVITY_KEY, JSON.stringify(activity)); } catch { /* storage full or blocked: keep the in-memory list */ }
}

function formatTime(iso: string): string {
  const date = new Date(iso);
  return Number.isNaN(date.getTime()) ? iso : date.toLocaleString(undefined, { dateStyle: 'medium', timeStyle: 'short' });
}

function escapeHtml(value: string): string {
  return value.replace(/[&<>'"]/g, (character) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', "'": '&#39;', '"': '&quot;' })[character] ?? character);
}

function stateLabel(): string {
  if (!config) return 'Configuration missing';
  if (busy) return 'Checking instance';
  if (!readiness) return 'Not verified';
  return { ready: 'Instance verified', 'not-ready': 'Instance not ready', unreachable: 'Instance unreachable', invalid: 'Configuration invalid' }[readiness.state];
}

function statusClass(): string {
  if (busy) return 'checking';
  return readiness?.state ?? 'missing';
}

async function loadConfig(): Promise<void> {
  if (!instantBridge) { message = 'The local bridge is unavailable; this window cannot open an instance.'; render(); return; }
  try { config = await instantBridge.getConfig(); message = 'Configuration loaded. Verification is still required.'; } catch { message = 'Configuration could not be loaded from the local bridge.'; }
  render();
}

async function saveConfig(): Promise<void> {
  const input = document.querySelector<HTMLInputElement>('#origin');
  if (!input || !instantBridge) return;
  try { config = await instantBridge.setConfig({ schemaVersion: 1, origin: input.value.trim(), readinessPath: '/-/readiness' }); readiness = undefined; message = 'Configuration saved locally. Verify the existing instance before opening it.'; record(`Address saved: ${config.origin}`, true); } catch (error) { message = error instanceof Error ? error.message : 'Configuration was rejected.'; }
  render();
}

async function verify(): Promise<void> {
  if (!instantBridge) return;
  busy = true; message = 'Reading the configured readiness endpoint. No deployment or mutation is performed.'; render();
  try { readiness = await instantBridge.checkReadiness(); message = readiness.state === 'ready' ? 'The existing instance answered successfully. This does not prove deployment or production safety.' : `Verification did not pass (${readiness.reason ?? readiness.state}).`; record(readiness.state === 'ready' ? 'Readiness check passed' : `Readiness check did not pass: ${readiness.reason ?? readiness.state}`, readiness.state === 'ready'); } catch { readiness = undefined; message = 'The readiness check failed before returning a result.'; }
  busy = false; render();
}

async function openVerified(): Promise<void> {
  if (!instantBridge || readiness?.state !== 'ready') return;
  busy = true; message = 'Rechecking readiness immediately before opening the existing instance.'; render();
  try { const result = await instantBridge.openVerifiedInstance(); readiness = result.readiness; message = result.opened ? 'Opened the verified existing instance. No deployment was performed.' : 'Opening was refused because the instance was no longer ready.'; record(result.opened ? `Opened ${result.origin}` : 'Opening refused: instance no longer ready', result.opened); } catch { message = 'Opening was refused because verification could not be completed.'; }
  busy = false; render();
}

function navItem(id: View, label: string, iconName: string, count?: number): string {
  const current = view === id;
  return `<button class="nav-item${current ? ' active' : ''}" type="button" data-view="${id}"${current ? ' aria-current="page"' : ''}>${icon(iconName)}<span>${label}</span>${count === undefined ? '' : `<span class="nav-count">${count}</span>`}</button>`;
}

function renderConnect(): string {
  const origin = escapeHtml(config?.origin ?? '');
  const ready = readiness?.state === 'ready' && !busy;
  const originInvalid = readiness?.state === 'invalid';
  const originError = originInvalid ? `<p id="origin-error" class="m3-field__support m3-field__support--error" role="alert">${escapeHtml(readiness?.reason ?? 'Enter a valid loopback HTTP(S) origin.')}</p>` : '';
  const openWhy = ready ? '' : `<p class="why" id="open-why">${busy ? 'Waiting for the current check to finish.' : 'Available once the readiness check in step 1 passes.'}</p>`;
  return `<header class="topbar"><div><p class="eyebrow">Opens a GitLab that is already running</p><h1>Open your local GitLab</h1><p class="subtitle">This window only reads readiness and opens an existing local instance. It never deploys, starts, or configures GitLab; the Material GitLab Host app does that.</p></div><div class="status status-${statusClass()}" role="status"><span aria-hidden="true">●</span> ${stateLabel()}</div></header><div class="grid"><section class="card onboarding"><p class="step">Step 1 · Address</p><h2>Where is your local GitLab?</h2><p class="hint">Use a loopback HTTP(S) origin you already control. Credentials, query strings, fragments, and non-loopback hosts are rejected by the local bridge.</p><div class="field m3-field"><label class="m3-field__label" for="origin">GitLab origin</label><input id="origin" type="url" value="${origin}" placeholder="http://127.0.0.1:8080" autocomplete="url" aria-describedby="origin-support${originInvalid ? ' origin-error' : ''}" aria-invalid="${originInvalid}" /><p id="origin-support" class="m3-field__support">Enter the loopback origin only, for example http://127.0.0.1:8080.</p>${originError}</div><div class="actions"><button id="save" class="button secondary" type="button">${icon('save')}Save address</button><button id="verify" class="button" type="button" ${config && !busy ? '' : 'disabled'}>${icon('fact_check')}Check it is ready</button></div><p class="message ${readiness && readiness.state !== 'ready' ? 'error' : ''}">${escapeHtml(message)}</p></section><section class="card open-card"><p class="step">Step 2 · Open</p><h2>Open the verified instance</h2><p class="hint">Readiness is checked again right before opening. Opening navigates to the configured origin only.</p><button id="open" class="button main" type="button" ${ready ? '' : 'disabled aria-describedby="open-why"'}>${icon('open_in_new')}Open GitLab</button>${openWhy}</section></div><p class="boundary"><strong>Honest boundary:</strong> a verified state means only that <code>/-/readiness</code> returned HTTP 200 or 204. It is not proof of deployment, credentials, permissions, backups, or production safety.</p>`;
}

function renderPlan(): string {
  const rows: Array<[string, string]> = [
    ['Address', config?.origin ?? 'Not set yet'],
    ['Readiness page', config?.readinessPath ?? '/-/readiness'],
    ['Last check', readiness ? `${stateLabel()} · ${formatTime(readiness.checkedAt)}` : 'Not checked yet'],
    ['Who starts GitLab', 'The Material GitLab Host app, or you. This window never starts it.'],
    ['What opening does', 'Checks readiness again, then opens the address in your browser.']
  ];
  return `<header class="topbar"><div><p class="eyebrow">Read only</p><h1>Deployment plan</h1><p class="subtitle">What this window knows about your local GitLab and what each button will do.</p></div></header><dl class="plan">${rows.map(([key, value]) => `<div><dt>${escapeHtml(key)}</dt><dd>${escapeHtml(value)}</dd></div>`).join('')}</dl>`;
}

function renderActivity(): string {
  const items = activity.length
    ? `<ul class="activity">${activity.map((entry) => `<li><span class="${entry.ok ? 'ok' : 'bad'}">${icon(entry.ok ? 'check_circle' : 'error')} ${escapeHtml(entry.text)}</span><time datetime="${escapeHtml(entry.at)}">${escapeHtml(formatTime(entry.at))}</time></li>`).join('')}</ul>`
    : '<p class="empty">Nothing yet. Saving an address, checking readiness and opening GitLab show up here.</p>';
  const clear = activity.length ? `<div class="actions actions--after"><button id="clear-activity" class="button secondary" type="button">${icon('delete_sweep')}Clear activity</button></div>` : '';
  return `<header class="topbar"><div><p class="eyebrow">Kept on this computer, newest first</p><h1>Activity</h1><p class="subtitle">The last ${ACTIVITY_LIMIT} things this window did.</p></div></header>${items}${clear}`;
}

function renderFaq(): string {
  const items = FAQ.length
    ? `<div class="faq-list">${FAQ.map((item, i) => `<details class="card faq-item" id="faq-${escapeHtml(item.id)}" style="--i:${i}"><summary>${escapeHtml(item.q.en)}</summary><p>${escapeHtml(item.a.en)}</p></details>`).join('')}</div>`
    : '<p class="empty">The questions were not included in this build.</p>';
  return `<header class="topbar"><div><p class="eyebrow">Same answers as the site and the Host app</p><h1>Frequently asked questions</h1></div></header>${items}`;
}

function render(): void {
  const body = view === 'plan' ? renderPlan() : view === 'activity' ? renderActivity() : view === 'faq' ? renderFaq() : renderConnect();
  root.innerHTML = `<div class="app-shell"><aside class="rail"><div class="logo">GitLab Instant</div><p class="eyebrow">Local instance access</p><nav aria-label="Primary">${navItem('connect', 'Connect', 'link')}${navItem('plan', 'Deployment plan', 'map')}${navItem('activity', 'Activity', 'history', activity.length)}${navItem('faq', 'Questions', 'help')}</nav><div class="look"><button class="nav-item" type="button" id="classic-look" role="switch" aria-checked="${classic}">${icon('style')}<span>Classic look</span><span class="nav-count">${classic ? 'On' : 'Off'}</span></button></div></aside><section class="content">${body}</section></div>`;
  appRoot.querySelectorAll<HTMLButtonElement>('[data-view]').forEach((button) => button.addEventListener('click', () => { view = button.dataset.view as View; render(); }));
  appRoot.querySelector<HTMLButtonElement>('#save')?.addEventListener('click', () => void saveConfig());
  appRoot.querySelector<HTMLButtonElement>('#verify')?.addEventListener('click', () => void verify());
  appRoot.querySelector<HTMLButtonElement>('#open')?.addEventListener('click', () => void openVerified());
  appRoot.querySelector<HTMLButtonElement>('#classic-look')?.addEventListener('click', () => { classic = !classic; try { localStorage.setItem(LOOK_KEY, classic ? '1' : '0'); } catch { /* storage blocked */ } applyLook(); render(); });
  appRoot.querySelector<HTMLButtonElement>('#clear-activity')?.addEventListener('click', () => { activity = []; try { localStorage.removeItem(ACTIVITY_KEY); } catch { /* ignore */ } render(); });
}

// "Did you clean the mess yet?": a small note at most once every 3 hours, shared across windows
// and restarts through localStorage. It never takes focus and can be put off or turned off.
const MESS_KEY = 'material-gitlab-instant.clean-mess.v1';
const MESS_EVERY = 3 * 60 * 60 * 1000;
type MessState = { on: boolean; lastAt: number; quietFrom: number; quietTo: number };
function readMess(): MessState {
  const base: MessState = { on: true, lastAt: 0, quietFrom: 22, quietTo: 8 };
  try { return { ...base, ...JSON.parse(localStorage.getItem(MESS_KEY) ?? '{}') }; } catch { return base; }
}
function writeMess(m: MessState): void { try { localStorage.setItem(MESS_KEY, JSON.stringify(m)); } catch { /* storage blocked */ } }
function inQuietHours(hour: number, from: number, to: number): boolean {
  return from === to ? false : from < to ? hour >= from && hour < to : hour >= from || hour < to;
}
function showMess(): void {
  let note = document.getElementById('mess-note');
  if (!note) { note = document.createElement('div'); note.id = 'mess-note'; note.className = 'mess-note'; note.setAttribute('role', 'status'); document.body.append(note); }
  note.innerHTML = `<span><strong>Did you clean the mess yet?</strong> Your brother's expectations are sky high. Even an atom growing wrong will start a war!</span><button type="button" class="button secondary" data-mess="done">Done</button><button type="button" class="button secondary" data-mess="later">In an hour</button><button type="button" class="button secondary" data-mess="off">Turn off</button>`;
  note.querySelectorAll<HTMLButtonElement>('[data-mess]').forEach((b) => b.addEventListener('click', () => {
    const m = readMess();
    if (b.dataset.mess === 'later') m.lastAt = Date.now() - MESS_EVERY + 60 * 60 * 1000;
    if (b.dataset.mess === 'off') m.on = false;
    writeMess(m); note?.remove();
  }));
}
function checkMess(): void {
  const m = readMess(); const now = Date.now();
  if (!m.lastAt) { m.lastAt = now; writeMess(m); return; }
  if (!m.on || now - m.lastAt < MESS_EVERY || inQuietHours(new Date(now).getHours(), m.quietFrom, m.quietTo)) return;
  m.lastAt = now; writeMess(m); showMess();
}

render();
setTimeout(checkMess, 5000);
setInterval(checkMess, 60 * 1000);
void loadConfig();
