import test from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, readdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';

test('the phone PDF book holds every article, a tappable contents list and in-book links', () => {
  const dir = mkdtempSync(path.join(tmpdir(), 'docs-pdf-'));
  const out = path.join(dir, 'book.html');
  execFileSync(process.execPath, [new URL('../scripts/build-docs-pdf-html.mjs', import.meta.url).pathname, out]);
  const html = readFileSync(out, 'utf8');
  assert.match(html, /@page \{ size: 90mm 160mm;/);
  const articles = readdirSync(new URL('../docs/', import.meta.url)).filter((f) => f.endsWith('.md'));
  const sections = [...html.matchAll(/<section class="article" id="doc-([a-z0-9-]+)"/g)].map((m) => m[1]);
  assert.equal(sections.length, articles.length);
  for (const id of sections) assert.ok(html.includes(`href="#doc-${id}"`), `contents links to ${id}`);
  for (const m of html.matchAll(/href="#([a-z0-9-]+)"/g)) assert.ok(html.includes(`id="${m[1]}"`), `link target ${m[1]} exists`);
  assert.match(html, /id="faq"/);
});
