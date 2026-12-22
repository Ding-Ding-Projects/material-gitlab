// Builds one phone-sized HTML book of every documentation article, with a tappable table of
// contents and working links between articles, for printing to PDF in the release workflow.
// Usage: node site/scripts/build-docs-pdf-html.mjs <out.html>
import { readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import { markdownToHtml, articleHasOwnTitle, escapeHtml } from '../src/markdown.js';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const out = path.resolve(process.argv[2] || path.join(root, 'dist-pdf', 'material-gitlab-docs.html'));
const manifest = JSON.parse(await readFile(path.join(root, 'data', 'docs-manifest.json'), 'utf8'));
const faq = JSON.parse(await readFile(path.join(root, 'data', 'faq.json'), 'utf8'));
const docs = manifest.documents.filter((d) => d.path.endsWith('.md'));
const byFile = new Map(docs.map((d) => [path.basename(d.path), d.id]));

const articles = [];
for (const d of docs) {
  const md = await readFile(path.join(root, d.path), 'utf8');
  let html = (articleHasOwnTitle(md) ? '' : `<h2>${escapeHtml(d.title)}</h2>`) + markdownToHtml(md);
  // Links to other articles jump inside the PDF; web links stay web links.
  html = html.replace(/href="(?:\.\/|docs\/)?([a-z0-9-]+\.md)(?:#[^"]*)?"/g, (m, file) => (byFile.has(file) ? `href="#doc-${byFile.get(file)}"` : m));
  articles.push(`<section class="article" id="doc-${escapeHtml(d.id)}">${html}<p class="back"><a href="#contents">Back to contents</a></p></section>`);
}
const toc = docs.map((d, i) => `<li><a href="#doc-${escapeHtml(d.id)}">${i + 1}. ${escapeHtml(d.title)}</a></li>`).join('');
const faqHtml = faq.items.map((x) => `<h3>${escapeHtml(x.q.en)}</h3><p>${escapeHtml(x.a.en)}</p>`).join('');

await writeFile(out, `<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Material GitLab documentation</title><style>
@page { size: 90mm 160mm; margin: 9mm 7mm; }
body { font: 10.5pt/1.5 "Segoe UI", Roboto, system-ui, sans-serif; color: #231917; }
h1 { font-size: 22pt; line-height: 1.1; margin: 0 0 6mm; color: #8f4c38; }
h2 { font-size: 15pt; line-height: 1.2; color: #8f4c38; margin: 0 0 3mm; }
h3 { font-size: 12pt; margin: 4mm 0 1mm; } h4 { font-size: 10.5pt; margin: 3mm 0 1mm; }
a { color: #8f4c38; } code { font-family: Consolas, ui-monospace, monospace; font-size: 9pt; background: #f5ded8; padding: 0 2px; border-radius: 3px; overflow-wrap: anywhere; }
ul { padding-left: 5mm; } p, li { overflow-wrap: anywhere; }
.cover { page-break-after: always; } .cover p { color: #53433f; }
#contents { page-break-after: always; } #contents ol { list-style: none; padding: 0; } #contents li { margin: 0 0 2.2mm; }
.article { page-break-before: always; } .back { font-size: 9pt; margin-top: 6mm; }
</style></head><body>
<section class="cover"><h1>Material GitLab documentation</h1><p>Every feature article and the frequently asked questions, sized for a phone screen. Tap a title in the contents to jump to it.</p></section>
<nav id="contents"><h2>Contents</h2><ol>${toc}<li><a href="#faq">${docs.length + 1}. Frequently asked questions</a></li></ol></nav>
${articles.join('\n')}
<section class="article" id="faq"><h2>Frequently asked questions</h2>${faqHtml}<p class="back"><a href="#contents">Back to contents</a></p></section>
</body></html>`);
console.log(`Wrote ${out} with ${docs.length} articles.`);
