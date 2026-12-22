import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const app = () => readFile(new URL('../src/renderer/app.ts', import.meta.url), 'utf8');

test('Host settings, Preferences and Appearance live in one Settings tab', async () => {
  const source = await app();
  const tabs = source.slice(source.indexOf('const TABS: TabDef[] = ['), source.indexOf('const ALL_IDS'));
  assert.doesNotMatch(tabs, /id: 'preferences'|id: 'appearance'/);
  assert.match(tabs, /id: 'settings', group: 'app'[^\n]*render: renderSettingsArea/);
  for (const page of ['renderHostSettings', 'renderPreferences', 'renderAppearance']) {
    assert.match(source.slice(source.indexOf('function renderSettingsArea')), new RegExp(page), `${page} must stay reachable`);
  }
});

test('a second action is queued instead of refused', async () => {
  const source = await app();
  const run = source.slice(source.indexOf('async function run('), source.indexOf('async function refreshInfo'));
  assert.match(run, /state\.queue\.push\(\{ action, consent \}\)/);
  assert.doesNotMatch(run, /if \(state\.running\) \{\s*toast\(t\('run\.busy'\)/);
  assert.match(run, /drainQueue\(\);\n  return result;/);
});

test('the status tab is labelled only with its emoji and lists running, queued and failed jobs', async () => {
  const source = await app();
  assert.match(source, /'tab\.confusion': \['🐤', '🐤', '🐤', '🐤'\]/);
  const page = source.slice(source.indexOf('function renderConfusion'), source.indexOf('function render(): void'));
  for (const key of ['cf.running', 'cf.queue', 'cf.problems']) assert.match(page, new RegExp(key.replace('.', '\\.')));
});

test('the classic look swaps every Material style for plain system controls and keeps every feature', async () => {
  const classic = await readFile(new URL('../src/renderer/classic.css', import.meta.url), 'utf8');
  const copy = await readFile(new URL('../scripts/copy-assets.mjs', import.meta.url), 'utf8');
  const html = await readFile(new URL('../src/renderer/index.html', import.meta.url), 'utf8');
  const source = await app();
  assert.match(copy, /'classic\.css'/, 'classic.css must ship with the window');
  assert.match(classic, /animation: none !important; transition: none !important;/);
  assert.doesNotMatch(classic, /var\(--|@keyframes|backdrop-filter|url\(/, 'no theme tokens, motion or loaded assets');
  assert.match(html, /<link rel="stylesheet" href="styles\.css" id="look-css" \/>/);
  assert.match(source, /const sheet = prefs\.classic \? 'classic\.css' : 'styles\.css';/);
  assert.match(source, /switchRow\(t\('ap\.classic'\)/);
  // Layout classes the Material sheet relies on must exist in the classic sheet too, so nothing disappears.
  for (const cls of ['.titlebar', '.strip', '.main', '.page', '.palette', '.toasts', '.update', '.timer', '.cf-grid', '.log']) assert.ok(classic.includes(cls), `${cls} missing from classic.css`);
});

test('icons are Material Symbols drawn as filled paths', async () => {
  const source = await app();
  const html = await readFile(new URL('../src/renderer/index.html', import.meta.url), 'utf8');
  assert.match(source, /viewBox="0 -960 960 960"/);
  const tabs = source.slice(source.indexOf('const TABS: TabDef[] = ['), source.indexOf('const ALL_IDS'));
  assert.equal((tabs.match(/icon: ICONS\.\w+/g) || []).length, (tabs.match(/\{ id: '/g) || []).length);
  assert.doesNotMatch(html, /viewBox="0 0 10 10"|viewBox="0 0 24 24"/);
});

test('the setup wizard offers the appliance image beside Docker', async () => {
  const source = await app();
  const setup = source.slice(source.indexOf('function renderSetup'), source.indexOf('// ---- Logs'));
  assert.match(setup, /\(\['docker', 'appliance'\] as const\)/);
  assert.match(setup, /host\.openExternal\(APPLIANCE_RELEASES\)/);
  assert.match(source, /const APPLIANCE_RELEASES = 'https:\/\/github\.com\/Ding-Ding-Projects\/material-gitlab\/releases\?q=appliance&expanded=true';/);
  const classic = await readFile(new URL('../src/renderer/classic.css', import.meta.url), 'utf8');
  assert.ok(classic.includes('.targets'));
});

test('first account owner is said in setup, appliance guide, console and README', async () => {
  const src = await app();
  assert.match(src, /'setup\.owner':/);
  assert.match(src, /id: 'setup-owner'/);
  assert.match(src, /id: 'appliance-owner'/);
  const boot = await readFile(new URL('../../../deploy/appliance/material-gitlab-firstboot.sh', import.meta.url), 'utf8');
  assert.match(boot, /root is the first account and owns this GitLab/);
  const readme = await readFile(new URL('../../../README.md', import.meta.url), 'utf8');
  assert.match(readme, /first account owns GitLab/);
});

test('Host has a FAQ tab that reads the shared faq.json', async () => {
  const src = await app();
  assert.match(src, /\{ id: 'faq', group: 'app', icon: ICONS\.help, render: renderFaq \}/);
  assert.match(src, /MATERIAL_FAQ/);
  const copy = await readFile(new URL('../scripts/copy-assets.mjs', import.meta.url), 'utf8');
  assert.match(copy, /site\/data\/faq\.json/);
  const built = await readFile(new URL('../dist/renderer/faq.js', import.meta.url), 'utf8');
  assert.match(built, /^window\.MATERIAL_FAQ = \[/);
  const html = await readFile(new URL('../src/renderer/index.html', import.meta.url), 'utf8');
  assert.ok(html.indexOf('faq.js') < html.indexOf('app.js'));
});

test('clean-up reminder: once per 3 hours, both sentences, quiet hours, can be put off or turned off', async () => {
  const src = await app();
  assert.match(src, /const MESS_EVERY = 3 \* 60 \* 60 \* 1000;/);
  assert.match(src, /'mess\.ask': \['Did you clean the mess yet\?'/);
  assert.match(src, /Your brother's expectations are sky high\. Even an atom growing wrong will start a war!/);
  assert.match(src, /function inQuietHours/);
  assert.match(src, /setInterval\(checkMess, 60 \* 1000\)/);
  for (const k of ['mess.done', 'mess.later', 'mess.off']) assert.ok(src.includes(`'${k}'`), k);
  const html = await readFile(new URL('../src/renderer/index.html', import.meta.url), 'utf8');
  assert.match(html, /id="mess-note" role="status" hidden/);
  // Quiet-hours logic, copied from the source and run here.
  const body = src.match(/function inQuietHours\(hour: number, from: number, to: number\): boolean \{\n  (return [^\n]+)\n\}/)[1];
  const quiet = new Function('hour', 'from', 'to', body);
  assert.equal(quiet(23, 22, 8), true);
  assert.equal(quiet(7, 22, 8), true);
  assert.equal(quiet(12, 22, 8), false);
  assert.equal(quiet(12, 9, 17), true);
  assert.equal(quiet(5, 5, 5), false);
});

test('tab right-click menu shows each working shortcut from the same table the keys use', async () => {
  const src = await app();
  assert.match(src, /openTabMenu\(id, e\.clientX, e\.clientY\)/);
  assert.doesNotMatch(src, /oncontextmenu: \(e: MouseEvent\) => \{\s*e\.preventDefault\(\);\s*togglePin\(id\);/);
  assert.match(src, /const cmd = TAB_COMMANDS\.find\(\(c\) => c\.shortcut && keyMatches\(e, c\.shortcut\)/);
  assert.match(src, /'aria-keyshortcuts': c\.shortcut \? shortcutAria\(c\.shortcut\) : undefined/);
  const body = (name) => src.match(new RegExp(`function ${name}\\(s: Shortcut\\): string \\{\\n  (return [^\\n]+)\\n\\}`))[1];
  const KEY_NAMES = { ArrowUp: '↑', ArrowDown: '↓', Delete: 'Del', Enter: 'Enter' };
  const text = new Function('KEY_NAMES', 's', body('shortcutText')).bind(null, KEY_NAMES);
  const aria = new Function('s', body('shortcutAria'));
  assert.equal(text({ key: 'p', ctrl: true }), 'Ctrl+P');
  assert.equal(text({ key: 'ArrowUp', alt: true }), 'Alt+↑');
  assert.equal(aria({ key: 'p', ctrl: true }), 'Control+P');
  assert.equal(aria({ key: 'Delete' }), 'Delete');
});

test('personal vocabulary reaches every t() string, takes a drop anywhere, and celebrates', async () => {
  const src = await app();
  assert.match(src, /function t\(key: string, vars: Record<string, string \| number> = \{\}\): string \{\n  return applyWording\(tRaw\(key, vars\)\);/);
  assert.match(src, /document\.addEventListener\('drop'/);
  assert.match(src, /renderVocabularyBlock\(\),/);
  assert.match(src, /'vocab-party'/);
  const main = await readFile(new URL('../src/main.ts', import.meta.url), 'utf8');
  assert.match(main, /ipcMain\.handle\('vocab:apply'/);
});

test('action sounds: one cue table, a Settings switch and volume, quiet hours respected', async () => {
  const src = await app();
  assert.match(src, /const CUES: Record<Cue, Array<\[number, number, number\]>> = \{/);
  for (const cue of ['tada', 'invalid', 'queued']) assert.ok(src.includes(`playCue('${cue}')`), cue);
  assert.ok(src.includes("playCue(result.ok ? 'ok' : 'fail')"));
  assert.match(src, /'pref-sound-on'/);
  assert.match(src, /function soundAllowed\(now = Date\.now\(\)\): boolean \{\n  return prefs\.sound\.on && prefs\.sound\.volume > 0 && !inQuietHours/);
});

test('quick add: the missing address can be saved right on Overview, same value as Settings', async () => {
  const src = await app();
  assert.match(src, /renderQuickAddress\(\),/);
  assert.match(src, /host\.writeSettings\(\{ \.\.\.current, hostname: quickHost\.trim\(\) \}\)/);
});

test('offline docs: every site article is bundled with the shared renderer, searchable by pattern', async () => {
  const built = await readFile(new URL('../dist/renderer/docs.js', import.meta.url), 'utf8');
  const { readdir } = await import('node:fs/promises');
  const articles = (await readdir(new URL('../../../site/docs/', import.meta.url))).filter((f) => f.endsWith('.md'));
  assert.ok(articles.length > 20);
  for (const f of articles) assert.ok(built.includes(`"file":"${f}"`), f);
  assert.match(built, /window\.MaterialMarkdown = \{ markdownToHtml, articleHasOwnTitle, escapeHtml \};/);
  const src = await app();
  assert.match(src, /\{ id: 'docs', group: 'app', icon: ICONS\.menu_book, render: renderDocs \}/);
  assert.match(src, /new RegExp\(docQuery, 'i'\)/);
  const html = await readFile(new URL('../src/renderer/index.html', import.meta.url), 'utf8');
  assert.ok(html.indexOf('docs.js') < html.indexOf('app.js'));
});

test('Tools tab carries the Base64 toolkit with text, file and data: URL modes', async () => {
  const src = await app();
  assert.match(src, /\{ id: 'tools', group: 'app', icon: ICONS\.handyman, render: renderTools \}/);
  assert.match(src, /\[\['text', t\('b64\.text'\)\], \['file', t\('b64\.file'\)\], \['data', t\('b64\.data'\)\]\]/);
  const html = await readFile(new URL('../src/renderer/index.html', import.meta.url), 'utf8');
  assert.ok(html.indexOf('base64.js') < html.indexOf('app.js'));
  await readFile(new URL('../dist/renderer/base64.js', import.meta.url), 'utf8');
});

test('save folder can be chosen, copied with a check, reset, and GitLab volumes stay put', async () => {
  const src = await app();
  assert.match(src, /page\.append\(renderFolderBlock\(\)\);/);
  const main = await readFile(new URL('../src/main.ts', import.meta.url), 'utf8');
  assert.match(main, /ipcMain\.handle\('folder:move'/);
  assert.match(main, /return \{ ok: false, error: 'verify' \}/);
  assert.match(main, /MATERIAL_GITLAB_PROJECT: 'materialgitlabhost'/);
  const ps = await readFile(new URL('../../../deploy/windows/host.ps1', import.meta.url), 'utf8');
  assert.match(ps, /'--project-name', \$Project/);
});

test('the built window script never redeclares a name the preload exposes (that blanked the window)', async () => {
  const preload = await readFile(new URL('../src/preload.ts', import.meta.url), 'utf8');
  const exposed = [...preload.matchAll(/exposeInMainWorld\('([^']+)'/g)].map((m) => m[1]);
  assert.ok(exposed.includes('host'));
  for (const file of ['app.js', 'faq.js', 'docs.js', 'base64.js']) {
    const js = await readFile(new URL(`../dist/renderer/${file}`, import.meta.url), 'utf8');
    for (const name of exposed) assert.doesNotMatch(js, new RegExp(`^(?:const|let|class)\\s+${name}\\b`, 'm'), `${file} declares ${name}`);
  }
});

test('style attributes go through the style object, which the page CSP allows', async () => {
  const src = await app();
  assert.match(src, /else if \(key === 'style'\) el\.style\.cssText = String\(value\);/);
});
