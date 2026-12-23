import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

// GitLab 19.8 builds with Rspack. The Sass rule for stylesheets imported from JavaScript and Vue
// must keep the stylesheet root and node_modules as load paths, which Material surfaces rely on.
const source = readFileSync(new URL('../../config/rspack/loader_rules.js', import.meta.url), 'utf8');

function validateScssRules(candidate) {
  assert.equal((candidate.match(/test: \/\\\.scss\$\//g) || []).length, 1);
  assert.match(candidate, /loader: 'sass-loader'/);
  assert.match(candidate, /app\/assets\/stylesheets'\)/);
  assert.match(candidate, /path\.join\(ROOT_PATH, 'node_modules'\)/);
}

test('the Sass rule keeps the Material load paths', () => {
  validateScssRules(source);
});

test('turns red when the load paths disappear', () => {
  const broken = source.replace("'app/assets/stylesheets'", "'nowhere'");
  assert.throws(() => validateScssRules(broken));
});
