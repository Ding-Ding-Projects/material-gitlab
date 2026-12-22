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
  menu_book: 'M520-278q44-21 88.5-31.5T700-320q36 0 70.5 6t69.5 18v-396q-33-14-68.5-21t-71.5-7q-47 0-93 12t-87 36v394Zm-40 97q-14 0-26.5-3.5T430-194q-39-23-82-34.5T260-240q-42 0-82.5 11T100-198q-21 11-40.5-1T40-234v-482q0-11 5.5-21T62-752q47-23 96.5-35.5T260-800q58 0 113.5 15T480-740q51-30 106.5-45T700-800q52 0 101.5 12.5T898-752q11 5 16.5 15t5.5 21v482q0 23-19.5 35t-40.5 1q-37-20-77.5-31T700-240q-45 0-88 11.5T530-194q-11 6-23.5 9.5T480-181Zm80-428q0-9 6.5-18.5T581-640q29-10 58-15t61-5q20 0 39.5 2.5T778-651q9 2 15.5 10t6.5 18q0 17-11 25t-28 4q-14-3-29.5-4.5T700-600q-26 0-51 5t-48 13q-18 7-29.5-1T560-609Zm0 220q0-9 6.5-18.5T581-420q29-10 58-15t61-5q20 0 39.5 2.5T778-431q9 2 15.5 10t6.5 18q0 17-11 25t-28 4q-14-3-29.5-4.5T700-380q-26 0-51 4.5T601-363q-18 7-29.5-.5T560-389Zm0-110q0-9 6.5-18.5T581-530q29-10 58-15t61-5q20 0 39.5 2.5T778-541q9 2 15.5 10t6.5 18q0 17-11 25t-28 4q-14-3-29.5-4.5T700-490q-26 0-51 5t-48 13q-18 7-29.5-1T560-499Z',
  volume_up: 'M760-481q0-83-44-151.5T598-735q-15-7-22-21.5t-2-29.5q6-16 21.5-23t31.5 0q97 43 155 131.5T840-481q0 108-58 196.5T627-153q-16 7-31.5 0T574-176q-5-15 2-29.5t22-21.5q74-34 118-102.5T760-481ZM280-360H160q-17 0-28.5-11.5T120-400v-160q0-17 11.5-28.5T160-600h120l132-132q19-19 43.5-8.5T480-703v446q0 27-24.5 37.5T412-228L280-360Zm380-120q0 42-19 79.5T591-339q-10 6-20.5.5T560-356v-250q0-12 10.5-17.5t20.5.5q31 25 50 63t19 80Z',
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

type View = 'connect' | 'plan' | 'activity' | 'docs' | 'faq';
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
  try { readiness = await instantBridge.checkReadiness(); message = readiness.state === 'ready' ? 'The existing instance answered successfully. This does not prove deployment or production safety.' : `Verification did not pass (${readiness.reason ?? readiness.state}).`; record(readiness.state === 'ready' ? 'Readiness check passed' : `Readiness check did not pass: ${readiness.reason ?? readiness.state}`, readiness.state === 'ready'); playCue(readiness.state === 'ready' ? 'ok' : 'fail'); } catch { readiness = undefined; message = 'The readiness check failed before returning a result.'; }
  busy = false; render();
}

async function openVerified(): Promise<void> {
  if (!instantBridge || readiness?.state !== 'ready') return;
  busy = true; message = 'Rechecking readiness immediately before opening the existing instance.'; render();
  try { const result = await instantBridge.openVerifiedInstance(); readiness = result.readiness; message = result.opened ? 'Opened the verified existing instance. No deployment was performed.' : 'Opening was refused because the instance was no longer ready.'; record(result.opened ? `Opened ${result.origin}` : 'Opening refused: instance no longer ready', result.opened); playCue(result.opened ? 'ok' : 'fail'); } catch { message = 'Opening was refused because verification could not be completed.'; }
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

// Offline documentation, bundled from site/docs at build time with the site's shared renderer.
type Doc = { id: string; title: string; file: string; body: string };
const DOCS: Doc[] = (window as unknown as { MATERIAL_DOCS?: Doc[] }).MATERIAL_DOCS ?? [];
const MD = (window as unknown as { MaterialMarkdown?: { markdownToHtml: (m: string) => string; articleHasOwnTitle: (m: string) => boolean } }).MaterialMarkdown;
let docQuery = '';
let docOpen = DOCS[0]?.id ?? '';
function renderDocs(): string {
  let rx: RegExp | null = null;
  let bad = false;
  if (docQuery) { try { rx = new RegExp(docQuery, 'i'); } catch { bad = true; } }
  const shown = rx ? DOCS.filter((d) => rx!.test(d.title) || rx!.test(d.body)) : DOCS;
  const current = DOCS.find((d) => d.id === docOpen) ?? shown[0];
  const article = current && MD ? (MD.articleHasOwnTitle(current.body) ? '' : `<h2>${escapeHtml(current.title)}</h2>`) + MD.markdownToHtml(current.body) : '<p class="empty">The articles were not included in this build.</p>';
  const list = shown.length ? `<ul>${shown.map((d, i) => `<li style="--i:${i}"><button type="button" class="docs__item${current?.id === d.id ? ' docs__item--on' : ''}" data-doc="${escapeHtml(d.id)}"${current?.id === d.id ? ' aria-current="page"' : ''}>${escapeHtml(d.title)}</button></li>`).join('')}</ul>` : '<p class="empty">No article matches.</p>';
  const vocab = `<div class="card vocab"><h2>Personal vocabulary</h2><p class="hint">A local JSON file that swaps this window's wording for your own words. Drop it anywhere on the window or pick it here. It never leaves this computer.</p><p>${vocabRules.length ? `Loaded: ${vocabRules.length} words replaced.` : 'No file loaded. Original wording is shown.'}</p>${vocabNote ? `<p class="m3-field__support--error" role="alert">${escapeHtml(vocabNote)}</p>` : ''}<div class="actions"><label class="button secondary" for="vocab-file">Choose a JSON file</label><input type="file" id="vocab-file" accept=".json,application/json" hidden />${vocabRules.length ? '<button type="button" class="button secondary" id="vocab-clear">Clear and use original wording</button>' : ''}</div></div>`;
  return `<header class="topbar"><div><p class="eyebrow">Works with no internet</p><h1>Documentation</h1></div></header>${vocab}<div class="docs"><nav class="docs__list" aria-label="Articles"><input type="search" id="docs-search" aria-label="Search articles (pattern)" placeholder="Search articles (pattern)" value="${escapeHtml(docQuery)}" />${bad ? '<p class="m3-field__support--error" role="alert">That pattern is not valid; showing every article.</p>' : ''}<p class="eyebrow" role="status">${shown.length} of ${DOCS.length} articles</p>${list}</nav><article class="card doc-article" id="doc-article">${article}</article></div>`;
}
function wireDocs(): void {
  appRoot.querySelectorAll<HTMLButtonElement>('[data-doc]').forEach((b) => b.addEventListener('click', () => { docOpen = b.dataset.doc ?? ''; render(); }));
  const search = appRoot.querySelector<HTMLInputElement>('#docs-search');
  search?.addEventListener('input', () => { docQuery = search.value; render(); const el = appRoot.querySelector<HTMLInputElement>('#docs-search'); el?.focus(); el?.setSelectionRange(el.value.length, el.value.length); });
  appRoot.querySelectorAll<HTMLAnchorElement>('#doc-article a').forEach((a) => a.addEventListener('click', (e) => {
    e.preventDefault();
    const href = a.getAttribute('href') ?? '';
    const target = DOCS.find((d) => href.replace(/^(\.\/|docs\/)/, '').split('#')[0] === d.file);
    if (target) { docOpen = target.id; render(); }
  }));
}

// Action sounds: short cues made in code for a readiness check that passes or fails and for
// opening GitLab. One switch turns them off; the on-screen message always says the same thing.
const SOUND_KEY = 'material-gitlab-instant.sounds.v1';
let sounds = (() => { try { return localStorage.getItem(SOUND_KEY) !== '0'; } catch { return true; } })();
const CUES: Record<'ok' | 'fail', Array<[number, number, number]>> = { ok: [[660, 0, 0.12], [880, 0.1, 0.18]], fail: [[392, 0, 0.18], [294, 0.16, 0.26]] };
let audio: AudioContext | null = null;
function playCue(cue: 'ok' | 'fail'): void {
  if (!sounds) return;
  try {
    audio ??= new AudioContext();
    const t0 = audio.currentTime + 0.01;
    for (const [freq, start, len] of CUES[cue]) {
      const osc = audio.createOscillator(); const gain = audio.createGain();
      osc.type = cue === 'fail' ? 'triangle' : 'sine'; osc.frequency.value = freq;
      gain.gain.setValueAtTime(0.0001, t0 + start); gain.gain.exponentialRampToValueAtTime(0.12, t0 + start + 0.015); gain.gain.exponentialRampToValueAtTime(0.0001, t0 + start + len);
      osc.connect(gain).connect(audio.destination); osc.start(t0 + start); osc.stop(t0 + start + len + 0.02);
    }
  } catch { /* no audio device */ }
}

// Personal vocabulary: a local JSON file (schemaVersion 1, entries) dropped anywhere on the
// window or picked on the Documentation page swaps the wording everywhere it shows. Validated in
// full first; a bad file changes nothing. Kept only in this window's local storage.
const VOCAB_KEY = 'material-gitlab-instant.vocabulary.v1';
type VocabFile = { schemaVersion: 1; entries: Record<string, string> };
function validateVocabulary(text: string): { ok: true; file: VocabFile; headline: string } | { ok: false; error: string } {
  if (new TextEncoder().encode(text).byteLength > 256 * 1024) return { ok: false, error: 'The file is larger than 256 KB.' };
  let parsed: unknown;
  try { parsed = JSON.parse(text); } catch { return { ok: false, error: 'The file is not valid JSON.' }; }
  const obj = parsed as { schemaVersion?: unknown; entries?: unknown };
  if (!obj || typeof obj !== 'object' || Array.isArray(obj) || obj.schemaVersion !== 1 || !obj.entries || typeof obj.entries !== 'object' || Array.isArray(obj.entries)) return { ok: false, error: 'Expected an object with schemaVersion 1 and entries.' };
  const entries: Record<string, string> = {};
  for (const [k, v] of Object.entries(obj.entries as Record<string, unknown>)) {
    if (!k.trim() || [...k].length > 160 || k === '__proto__' || k === 'constructor' || k === 'prototype' || typeof v !== 'string' || [...v].length > 1000) return { ok: false, error: 'An entry has a bad key or value.' };
    entries[k] = v;
  }
  return { ok: true, file: { schemaVersion: 1, entries }, headline: (entries['private vocabulary'] ?? '').trim() || 'Personal wording applied' };
}
const escapeRx = (x: string) => x.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
let vocabRules: Array<[RegExp, string]> = [];
let vocabNote = '';
function setVocabulary(entries: Record<string, string> | null): void {
  vocabRules = entries ? Object.keys(entries).filter((k) => k !== 'private vocabulary').sort((a, b) => b.length - a.length)
    .map((k) => [new RegExp(`(?<![\\p{L}\\p{N}])${escapeRx(k)}(?![\\p{L}\\p{N}])`, 'giu'), entries[k]] as [RegExp, string]) : [];
}
function applyWording(text: string): string {
  let out = text;
  for (const [rx, to] of vocabRules) out = out.replace(rx, (m) => (/^\p{Lu}/u.test(m) && /^\p{Ll}/u.test(to) ? to[0].toUpperCase() + to.slice(1) : to));
  return out;
}
function applyWordingToPage(): void {
  if (!vocabRules.length) return;
  const walker = document.createTreeWalker(appRoot, NodeFilter.SHOW_TEXT);
  for (let n = walker.nextNode(); n; n = walker.nextNode()) if (n.nodeValue && n.parentElement?.tagName !== 'CODE') n.nodeValue = applyWording(n.nodeValue);
  appRoot.querySelectorAll<HTMLElement>('[aria-label],[placeholder],[title]').forEach((el) => {
    for (const attr of ['aria-label', 'placeholder', 'title']) { const v = el.getAttribute(attr); if (v) el.setAttribute(attr, applyWording(v)); }
  });
  document.title = applyWording('GitLab Instant');
}
try { const saved = localStorage.getItem(VOCAB_KEY); if (saved) { const r = validateVocabulary(saved); if (r.ok) setVocabulary(r.file.entries); } } catch { /* storage blocked */ }
function celebrate(headline: string): void {
  document.getElementById('vocab-party')?.remove();
  const party = document.createElement('div');
  party.id = 'vocab-party'; party.className = 'vocab-party'; party.setAttribute('aria-hidden', 'true');
  const span = document.createElement('span'); span.className = 'vocab-party__headline'; span.textContent = headline;
  party.append(span); document.body.append(party);
  const live = document.getElementById('vocab-live'); if (live) live.textContent = headline;
  setTimeout(() => party.classList.add('vocab-party--out'), 3400);
  setTimeout(() => party.remove(), 4000);
}
function applyVocabularyText(text: string): void {
  const r = validateVocabulary(text);
  if (!r.ok) { vocabNote = `That file was not applied: ${r.error} Nothing changed.`; view = 'docs'; playCue('fail'); render(); return; }
  vocabNote = '';
  try { localStorage.setItem(VOCAB_KEY, JSON.stringify(r.file)); } catch { /* storage blocked: applies for this session */ }
  setVocabulary(r.file.entries);
  playCue('ok');
  render();
  celebrate(r.headline);
}
document.addEventListener('dragover', (e) => { if (e.dataTransfer?.types.includes('Files')) e.preventDefault(); });
document.addEventListener('drop', (e) => {
  const file = e.dataTransfer?.files?.[0];
  if (!file) return;
  e.preventDefault();
  if (!/\.json$/i.test(file.name) && file.type !== 'application/json') { vocabNote = 'Only a .json personal vocabulary file can be dropped here.'; view = 'docs'; playCue('fail'); render(); return; }
  void file.text().then(applyVocabularyText);
});

function render(): void {
  const body = view === 'plan' ? renderPlan() : view === 'activity' ? renderActivity() : view === 'faq' ? renderFaq() : view === 'docs' ? renderDocs() : renderConnect();
  root.innerHTML = `<div class="app-shell"><aside class="rail"><div class="logo">GitLab Instant</div><p class="eyebrow">Local instance access</p><nav aria-label="Primary">${navItem('connect', 'Connect', 'link')}${navItem('plan', 'Deployment plan', 'map')}${navItem('activity', 'Activity', 'history', activity.length)}${navItem('docs', 'Documentation', 'menu_book')}${navItem('faq', 'Questions', 'help')}</nav><div class="look"><button class="nav-item" type="button" id="classic-look" role="switch" aria-checked="${classic}">${icon('style')}<span>Classic look</span><span class="nav-count">${classic ? 'On' : 'Off'}</span></button><button class="nav-item" type="button" id="sound-switch" role="switch" aria-checked="${sounds}">${icon('volume_up')}<span>Sounds</span><span class="nav-count">${sounds ? 'On' : 'Off'}</span></button></div></aside><section class="content">${body}</section></div>`;
  appRoot.querySelectorAll<HTMLButtonElement>('[data-view]').forEach((button) => button.addEventListener('click', () => { view = button.dataset.view as View; render(); }));
  appRoot.querySelector<HTMLButtonElement>('#save')?.addEventListener('click', () => void saveConfig());
  appRoot.querySelector<HTMLButtonElement>('#verify')?.addEventListener('click', () => void verify());
  appRoot.querySelector<HTMLButtonElement>('#open')?.addEventListener('click', () => void openVerified());
  appRoot.querySelector<HTMLButtonElement>('#classic-look')?.addEventListener('click', () => { classic = !classic; try { localStorage.setItem(LOOK_KEY, classic ? '1' : '0'); } catch { /* storage blocked */ } applyLook(); render(); });
  appRoot.querySelector<HTMLButtonElement>('#sound-switch')?.addEventListener('click', () => { sounds = !sounds; try { localStorage.setItem(SOUND_KEY, sounds ? '1' : '0'); } catch { /* storage blocked */ } render(); playCue('ok'); });
  if (view === 'docs') wireDocs();
  appRoot.querySelector<HTMLInputElement>('#vocab-file')?.addEventListener('change', async (e) => { const f = (e.target as HTMLInputElement).files?.[0]; if (f) applyVocabularyText(await f.text()); });
  appRoot.querySelector<HTMLButtonElement>('#vocab-clear')?.addEventListener('click', () => { try { localStorage.removeItem(VOCAB_KEY); } catch { /* ignore */ } setVocabulary(null); render(); });
  appRoot.querySelector<HTMLButtonElement>('#clear-activity')?.addEventListener('click', () => { activity = []; try { localStorage.removeItem(ACTIVITY_KEY); } catch { /* ignore */ } render(); });
  applyWordingToPage();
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
