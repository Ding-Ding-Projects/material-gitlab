import { cp, mkdir, readFile, writeFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

// The renderer's static files. app.ts is compiled by tsc into dist/renderer/app.js.
const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
await mkdir(resolve(root, 'dist/renderer'), { recursive: true });
await Promise.all(
  ['index.html', 'styles.css', 'classic.css', 'icon.png', 'dimsum.json'].map((file) =>
    cp(resolve(root, 'src/renderer', file), resolve(root, 'dist/renderer', file)),
  ),
);
// The frequently asked questions come from the site, so every surface shows the same answers.
// Written as a script (allowed by the page's script-src 'self') because file:// fetches are unreliable.
const faq = await readFile(resolve(root, '../../site/data/faq.json'), 'utf8');
await writeFile(resolve(root, 'dist/renderer/faq.js'), `window.MATERIAL_FAQ = ${JSON.stringify(JSON.parse(faq).items)};\n`);
