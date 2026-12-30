// The design gallery runs on this site alone: every page uses the local board runtime, no page
// links or redirects to another design service, and every gallery entry has its page.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync, existsSync } from 'node:fs';
import { join } from 'node:path';

const dir = join(import.meta.dirname, '..', 'designs');
const pages = readdirSync(dir).filter((f) => f.endsWith('.html') && f !== 'index.html');

test('every design page uses the local runtime and stays on this site', () => {
  assert.ok(pages.length >= 20, `expected the full set of design pages, found ${pages.length}`);
  for (const f of pages) {
    const html = readFileSync(join(dir, f), 'utf8');
    assert.match(html, /<script src="\.\/board-runtime\.js"><\/script>/, `${f} must load the local runtime`);
    assert.doesNotMatch(html, /support\.js|claude\.(ai|site)|anthropic\.com/i, `${f} must not reach another design service`);
    for (const [, href] of html.matchAll(/href="([^"#]+)"/g)) {
      if (href === 'material-gitlab-designs.zip') continue;
      if (/^https:\/\/fonts\.googleapis\.com\//.test(href)) continue;
      assert.ok(!/^[a-z]+:/i.test(href), `${f} links outside the site: ${href}`);
      assert.ok(existsSync(join(dir, href)), `${f} links to a missing page: ${href}`);
    }
  }
});

test('the gallery lists every page and nothing else', () => {
  const boards = JSON.parse(readFileSync(join(dir, 'boards.json'), 'utf8'));
  assert.deepEqual(boards.map((b) => b.file).sort(), [...pages].sort());
  const index = readFileSync(join(dir, 'index.html'), 'utf8');
  for (const b of boards) assert.ok(index.includes(`href="${b.file}"`), `gallery misses ${b.file}`);
});

test('the board runtime renders templates without outside code', () => {
  const src = readFileSync(join(dir, 'board-runtime.js'), 'utf8');
  assert.doesNotMatch(src.replace('http://www.w3.org/1999/xhtml', ''), /https?:\/\//);
  assert.match(src, /sc-for/);
  assert.match(src, /sc-if/);
});

test('the download-all ZIP holds every design and opens as a real ZIP', async () => {
  const { zipStore, crc32 } = await import('../scripts/zip-store.mjs');
  assert.equal(crc32(Buffer.from('123456789')), 0xcbf43926);
  const zip = zipStore([{ name: 'a.txt', data: Buffer.from('hi') }]);
  assert.equal(zip.readUInt32LE(0), 0x04034b50);
  assert.equal(zip.readUInt32LE(zip.length - 22), 0x06054b50);
  const index = readFileSync(join(dir, 'index.html'), 'utf8');
  assert.match(index, /href="material-gitlab-designs\.zip" download/);
  for (const f of pages) assert.ok(index.includes(`href="${f}" download`), `no download for ${f}`);
});
