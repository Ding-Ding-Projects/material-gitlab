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
