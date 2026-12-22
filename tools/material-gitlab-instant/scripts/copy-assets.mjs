import { access, cp, mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const source = join(root, 'src', 'renderer');
const destination = join(root, 'app-dist', 'renderer');
await rm(destination, { recursive: true, force: true });
await mkdir(destination, { recursive: true });
await cp(join(root, 'package.json'), join(root, 'dist', 'package.json'));
await cp(join(source, 'index.html'), join(destination, 'index.html'));
await cp(join(source, 'styles.css'), join(destination, 'styles.css'));
await cp(join(source, 'classic.css'), join(destination, 'classic.css'));
// The frequently asked questions come from the site, so every surface shows the same answers.
const faq = await readFile(join(root, '..', '..', 'site', 'data', 'faq.json'), 'utf8');
await writeFile(join(destination, 'faq.js'), `window.MATERIAL_FAQ = ${JSON.stringify(JSON.parse(faq).items)};\n`);
try {
  await access(join(source, 'assets'));
  await cp(join(source, 'assets'), join(destination, 'assets'), { recursive: true });
} catch (error) {
  if (error?.code !== 'ENOENT') throw error;
}

// Offline documentation: every article in site/docs, bundled with the site's one shared Markdown
// renderer. The build fails when an article file is missing from the manifest.
const siteRoot = join(root, '..', '..', 'site');
const { readdir } = await import('node:fs/promises');
const manifest = JSON.parse(await readFile(join(siteRoot, 'data', 'docs-manifest.json'), 'utf8'));
const onDisk = (await readdir(join(siteRoot, 'docs'))).filter((f) => f.endsWith('.md'));
const listed = new Set(manifest.documents.map((d) => d.path.replace(/^docs\//, '')));
const missing = onDisk.filter((f) => !listed.has(f));
if (missing.length) throw new Error(`Offline docs: these articles are not in site/data/docs-manifest.json: ${missing.join(', ')}`);
const docs = [];
for (const d of manifest.documents.filter((x) => x.path.endsWith('.md'))) docs.push({ id: d.id, title: d.title, file: d.path.replace(/^docs\//, ''), body: await readFile(join(siteRoot, d.path), 'utf8') });
const renderer = (await readFile(join(siteRoot, 'src', 'markdown.js'), 'utf8')).replace(/^export /gm, '');
await writeFile(join(destination, 'docs.js'), `window.MATERIAL_DOCS = ${JSON.stringify(docs)};\n(() => {\n${renderer}\nwindow.MaterialMarkdown = { markdownToHtml, articleHasOwnTitle, escapeHtml };\n})();\n`);
