#!/usr/bin/env node
// Vocabulary lock. Builds and pushes of this repository are held behind a lock derived at run
// time from the owner's private personal-vocabulary dictionary. This public repository carries
// only this method: never the terms and never the expected hash, which lives next to the private
// dictionary as PERSONAL_VOCABULARY.lock.
//
// - No private dictionary on this machine: skipped, with the reason printed (exit 0). Anyone can
//   still build a public repository.
// - Dictionary present but its lock missing or different: fails closed (exit 1), because the
//   dictionary changed since it was last read and locked.
// This proves possession and currency of the dictionary. It cannot prove the words were used.
//
// Usage: node scripts/check-vocabulary.mjs            check
//        node scripts/check-vocabulary.mjs --relock   after reading the dictionary, write its lock
//        node scripts/check-vocabulary.mjs --install-hook   run this check before every git push
// The dictionary is found at $PERSONAL_VOCABULARY_DIR, or in a sibling agent-global-memory clone.
import { createHash } from 'node:crypto';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const NAME = 'PERSONAL_VOCABULARY.json';
const candidates = [process.env.PERSONAL_VOCABULARY_DIR, path.resolve(repo, '..', 'agent-global-memory')].filter(Boolean);
const dir = candidates.find((d) => existsSync(path.join(d, NAME)));

if (process.argv.includes('--install-hook')) {
  execFileSync('git', ['-C', repo, 'config', 'core.hooksPath', '.githooks']);
  console.log('[vocabulary] pre-push hook enabled through core.hooksPath=.githooks');
  process.exit(0);
}
if (!dir) {
  console.log('[vocabulary] SKIPPED: no private personal-vocabulary dictionary on this machine. Public builds do not need it.');
  process.exit(0);
}

// Canonical form: entries sorted by key, so formatting changes do not move the lock.
const parsed = JSON.parse(readFileSync(path.join(dir, NAME), 'utf8'));
const entries = Object.entries(parsed.entries ?? {}).sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0));
const digest = createHash('sha256').update(JSON.stringify({ schemaVersion: parsed.schemaVersion, entries })).digest('hex');
const lockPath = path.join(dir, 'PERSONAL_VOCABULARY.lock');

if (process.argv.includes('--relock')) {
  writeFileSync(lockPath, `${digest}\n`);
  console.log(`[vocabulary] Locked ${entries.length} entries. Commit the lock in the private repository, never here.`);
  process.exit(0);
}
const expected = existsSync(lockPath) ? readFileSync(lockPath, 'utf8').trim() : '';
if (!expected) {
  console.error('[vocabulary] FAILED: the private dictionary has no lock yet. Read it, then run: node scripts/check-vocabulary.mjs --relock');
  process.exit(1);
}
if (expected !== digest) {
  console.error('[vocabulary] FAILED: the private dictionary changed since it was last locked. Read the new terms, then run: node scripts/check-vocabulary.mjs --relock');
  process.exit(1);
}
console.log(`[vocabulary] OK: the private dictionary (${entries.length} entries) matches its lock. This proves the dictionary is present and current, not that it was spoken.`);
