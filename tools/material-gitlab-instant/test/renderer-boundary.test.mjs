import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import test from 'node:test';

test('packages a browser-safe renderer behind the preload bridge', () => {
  const rendererUrl = new URL('../app-dist/renderer/app.js', import.meta.url);
  assert.equal(existsSync(rendererUrl), true, 'compiled renderer app.js must survive the asset copy');
  const renderer = readFileSync(rendererUrl, 'utf8');
  const preload = readFileSync(new URL('../app-dist/preload.js', import.meta.url), 'utf8');
  assert.doesNotMatch(renderer, /\brequire\s*\(|\bexports\b|Object\.defineProperty/);
  assert.match(renderer, /instantBridge/);
  assert.doesNotMatch(preload, /require\("\.\/shared\//);
  assert.match(preload, /gitlab-instant\/readiness/);
});

test('every navigation item opens a working page instead of a disabled placeholder', () => {
  const renderer = readFileSync(new URL('../app-dist/renderer/app.js', import.meta.url), 'utf8');
  assert.doesNotMatch(renderer, /nav-item"[^>]*disabled/);
  for (const view of ['connect', 'plan', 'activity']) assert.match(renderer, new RegExp(`navItem\\('${view}'`));
  assert.match(renderer, /function renderPlan\(/);
  assert.match(renderer, /function renderActivity\(/);
});

test('the window can switch to a classic look with plain system controls, and icons are Material Symbols', () => {
  const renderer = readFileSync(new URL('../app-dist/renderer/app.js', import.meta.url), 'utf8');
  const classic = readFileSync(new URL('../app-dist/renderer/classic.css', import.meta.url), 'utf8');
  const html = readFileSync(new URL('../app-dist/renderer/index.html', import.meta.url), 'utf8');
  assert.match(html, /id="look-css"/);
  assert.match(renderer, /classic \? '\.\/classic\.css' : '\.\/styles\.css'/);
  assert.match(renderer, /id="classic-look" role="switch"/);
  assert.match(classic, /animation: none !important; transition: none !important;/);
  assert.doesNotMatch(classic, /var\(--|@keyframes|url\(/);
  assert.match(renderer, /viewBox="0 -960 960 960"/);
});

test('has a Questions page built from the shared site FAQ', () => {
  const faq = readFileSync(new URL('../app-dist/renderer/faq.js', import.meta.url), 'utf8');
  assert.match(faq, /^window\.MATERIAL_FAQ = \[/);
  const html = readFileSync(new URL('../app-dist/renderer/index.html', import.meta.url), 'utf8');
  assert.ok(html.indexOf('faq.js') < html.indexOf('app.js'));
  const app = readFileSync(new URL('../src/renderer/app.ts', import.meta.url), 'utf8');
  assert.match(app, /navItem\('faq', 'Questions', 'help'\)/);
});

test('shows the clean-up reminder at most once every 3 hours with both sentences', () => {
  const app = readFileSync(new URL('../src/renderer/app.ts', import.meta.url), 'utf8');
  assert.match(app, /const MESS_EVERY = 3 \* 60 \* 60 \* 1000;/);
  assert.match(app, /Did you clean the mess yet\?/);
  assert.match(app, /Your brother's expectations are sky high\. Even an atom growing wrong will start a war!/);
  assert.match(app, /setInterval\(checkMess, 60 \* 1000\)/);
});

test('handles Squirrel events: shortcuts and the gitlab-instant command on PATH, no window', () => {
  const main = readFileSync(new URL('../src/main.ts', import.meta.url), 'utf8');
  assert.match(main, /syncCommandOnPath\(flag, 'gitlab-instant'/);
  assert.match(main, /if \(!squirrelEvent\) app\.whenReady\(\)/);
  assert.match(main, /--createShortcut/);
});

test('bundles every site article as an offline Documentation page with pattern search', () => {
  const built = readFileSync(new URL('../app-dist/renderer/docs.js', import.meta.url), 'utf8');
  assert.match(built, /^window\.MATERIAL_DOCS = \[/);
  assert.match(built, /window\.MaterialMarkdown = \{ markdownToHtml, articleHasOwnTitle, escapeHtml \};/);
  const app = readFileSync(new URL('../src/renderer/app.ts', import.meta.url), 'utf8');
  assert.match(app, /navItem\('docs', 'Documentation', 'menu_book'\)/);
  assert.match(app, /new RegExp\(docQuery, 'i'\)/);
});

test('action sounds follow readiness and opening, with a switch in the rail', () => {
  const app = readFileSync(new URL('../src/renderer/app.ts', import.meta.url), 'utf8');
  assert.match(app, /id="sound-switch" role="switch"/);
  assert.match(app, /playCue\(readiness\.state === 'ready' \? 'ok' : 'fail'\)/);
  assert.match(app, /playCue\(result\.opened \? 'ok' : 'fail'\)/);
});

test('personal vocabulary: drop anywhere or pick a file, validated first, applied to every text', () => {
  const app = readFileSync(new URL('../src/renderer/app.ts', import.meta.url), 'utf8');
  assert.match(app, /document\.addEventListener\('drop'/);
  assert.match(app, /function validateVocabulary\(text: string\)/);
  assert.match(app, /applyWordingToPage\(\);\n\}/);
  assert.match(app, /'vocab-party'/);
});
