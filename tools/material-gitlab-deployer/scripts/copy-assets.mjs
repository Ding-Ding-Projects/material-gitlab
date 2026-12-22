import { cp, mkdir, readFile, writeFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

// The renderer's static files. app.ts is compiled by tsc into dist/renderer/app.js.
const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
await mkdir(resolve(root, 'dist/renderer'), { recursive: true });
await Promise.all(
  ['index.html', 'styles.css', 'classic.css', 'icon.png', 'dimsum.json', 'base64.js', 'draw.js'].map((file) =>
    cp(resolve(root, 'src/renderer', file), resolve(root, 'dist/renderer', file)),
  ),
);
// The frequently asked questions come from the site, so every surface shows the same answers.
// Written as a script (allowed by the page's script-src 'self') because file:// fetches are unreliable.
const faq = await readFile(resolve(root, '../../site/data/faq.json'), 'utf8');
await writeFile(resolve(root, 'dist/renderer/faq.js'), `window.MATERIAL_FAQ = ${JSON.stringify(JSON.parse(faq).items)};\n`);

// Offline documentation: every article in site/docs, bundled at build time with the site's one
// shared Markdown renderer. The build fails when an article file is missing from the bundle.
const siteRoot = resolve(root, '../../site');
const manifest = JSON.parse(await readFile(resolve(siteRoot, 'data/docs-manifest.json'), 'utf8'));
const { readdir } = await import('node:fs/promises');
const onDisk = (await readdir(resolve(siteRoot, 'docs'))).filter((f) => f.endsWith('.md')).sort();
const listed = new Set(manifest.documents.map((d) => d.path.replace(/^docs\//, '')));
const missing = onDisk.filter((f) => !listed.has(f));
if (missing.length) throw new Error(`Offline docs: these articles are not in site/data/docs-manifest.json: ${missing.join(', ')}`);
const docs = [];
for (const d of manifest.documents.filter((x) => x.path.endsWith('.md'))) {
  docs.push({ id: d.id, title: d.title, file: d.path.replace(/^docs\//, ''), body: await readFile(resolve(siteRoot, d.path), 'utf8') });
}
const renderer = (await readFile(resolve(siteRoot, 'src/markdown.js'), 'utf8')).replace(/^export /gm, '');
await writeFile(resolve(root, 'dist/renderer/docs.js'),
  `window.MATERIAL_DOCS = ${JSON.stringify(docs)};\n(() => {\n${renderer}\nwindow.MaterialMarkdown = { markdownToHtml, articleHasOwnTitle, escapeHtml };\n})();\n`);
