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
