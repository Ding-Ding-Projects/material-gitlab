import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const faq = JSON.parse(await readFile(new URL('../data/faq.json', import.meta.url), 'utf8'));

test('the shared FAQ has unique ids and both languages for every item', () => {
  assert.ok(faq.items.length >= 6);
  const ids = new Set();
  for (const item of faq.items) {
    assert.ok(!ids.has(item.id), item.id);
    ids.add(item.id);
    for (const part of ['q', 'a']) for (const lang of ['en', 'yue']) assert.ok(item[part][lang]?.trim(), `${item.id}.${part}.${lang}`);
  }
  assert.ok(ids.has('owner'));
});

test('the site has a FAQ section that the script fills', async () => {
  const html = await readFile(new URL('../index.html', import.meta.url), 'utf8');
  assert.match(html, /<section id="faq"[^>]*>[\s\S]*data-faq-list/);
  const main = await readFile(new URL('../src/main.js', import.meta.url), 'utf8');
  assert.match(main, /renderFaq\(document\)/);
});
