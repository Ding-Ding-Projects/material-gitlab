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
type View = 'connect' | 'plan' | 'activity';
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

function navItem(id: View, label: string, count?: number): string {
  const current = view === id;
  return `<button class="nav-item${current ? ' active' : ''}" type="button" data-view="${id}"${current ? ' aria-current="page"' : ''}><span>${label}</span>${count === undefined ? '' : `<span class="nav-count">${count}</span>`}</button>`;
}

function renderConnect(): string {
  const origin = escapeHtml(config?.origin ?? '');
  const ready = readiness?.state === 'ready' && !busy;
  const originInvalid = readiness?.state === 'invalid';
  const originError = originInvalid ? `<p id="origin-error" class="m3-field__support m3-field__support--error" role="alert">${escapeHtml(readiness?.reason ?? 'Enter a valid loopback HTTP(S) origin.')}</p>` : '';
  const openWhy = ready ? '' : `<p class="why" id="open-why">${busy ? 'Waiting for the current check to finish.' : 'Available once the readiness check in step 1 passes.'}</p>`;
  return `<header class="topbar"><div><p class="eyebrow">Opens a GitLab that is already running</p><h1>Open your local GitLab</h1><p class="subtitle">This window only reads readiness and opens an existing local instance. It never deploys, starts, or configures GitLab; the Material GitLab Host app does that.</p></div><div class="status status-${statusClass()}" role="status"><span aria-hidden="true">●</span> ${stateLabel()}</div></header><div class="grid"><section class="card onboarding"><p class="step">Step 1 · Address</p><h2>Where is your local GitLab?</h2><p class="hint">Use a loopback HTTP(S) origin you already control. Credentials, query strings, fragments, and non-loopback hosts are rejected by the local bridge.</p><div class="field m3-field"><label class="m3-field__label" for="origin">GitLab origin</label><input id="origin" type="url" value="${origin}" placeholder="http://127.0.0.1:8080" autocomplete="url" aria-describedby="origin-support${originInvalid ? ' origin-error' : ''}" aria-invalid="${originInvalid}" /><p id="origin-support" class="m3-field__support">Enter the loopback origin only, for example http://127.0.0.1:8080.</p>${originError}</div><div class="actions"><button id="save" class="button secondary" type="button">Save address</button><button id="verify" class="button" type="button" ${config && !busy ? '' : 'disabled'}>Check it is ready</button></div><p class="message ${readiness && readiness.state !== 'ready' ? 'error' : ''}">${escapeHtml(message)}</p></section><section class="card open-card"><p class="step">Step 2 · Open</p><h2>Open the verified instance</h2><p class="hint">Readiness is checked again right before opening. Opening navigates to the configured origin only.</p><button id="open" class="button main" type="button" ${ready ? '' : 'disabled aria-describedby="open-why"'}>Open GitLab</button>${openWhy}</section></div><p class="boundary"><strong>Honest boundary:</strong> a verified state means only that <code>/-/readiness</code> returned HTTP 200 or 204. It is not proof of deployment, credentials, permissions, backups, or production safety.</p>`;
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
    ? `<ul class="activity">${activity.map((entry) => `<li><span class="${entry.ok ? 'ok' : 'bad'}">${escapeHtml(entry.text)}</span><time datetime="${escapeHtml(entry.at)}">${escapeHtml(formatTime(entry.at))}</time></li>`).join('')}</ul>`
    : '<p class="empty">Nothing yet. Saving an address, checking readiness and opening GitLab show up here.</p>';
  const clear = activity.length ? '<div class="actions actions--after"><button id="clear-activity" class="button secondary" type="button">Clear activity</button></div>' : '';
  return `<header class="topbar"><div><p class="eyebrow">Kept on this computer, newest first</p><h1>Activity</h1><p class="subtitle">The last ${ACTIVITY_LIMIT} things this window did.</p></div></header>${items}${clear}`;
}

function render(): void {
  const body = view === 'plan' ? renderPlan() : view === 'activity' ? renderActivity() : renderConnect();
  root.innerHTML = `<div class="app-shell"><aside class="rail"><div class="logo">GitLab Instant</div><p class="eyebrow">Local instance access</p><nav aria-label="Primary">${navItem('connect', 'Connect')}${navItem('plan', 'Deployment plan')}${navItem('activity', 'Activity', activity.length)}</nav></aside><section class="content">${body}</section></div>`;
  appRoot.querySelectorAll<HTMLButtonElement>('[data-view]').forEach((button) => button.addEventListener('click', () => { view = button.dataset.view as View; render(); }));
  appRoot.querySelector<HTMLButtonElement>('#save')?.addEventListener('click', () => void saveConfig());
  appRoot.querySelector<HTMLButtonElement>('#verify')?.addEventListener('click', () => void verify());
  appRoot.querySelector<HTMLButtonElement>('#open')?.addEventListener('click', () => void openVerified());
  appRoot.querySelector<HTMLButtonElement>('#clear-activity')?.addEventListener('click', () => { activity = []; try { localStorage.removeItem(ACTIVITY_KEY); } catch { /* ignore */ } render(); });
}

render();
void loadConfig();
