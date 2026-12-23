import test from 'node:test';
import assert from 'node:assert/strict';
import { readClassic, writeClassic, CLASSIC_KEY, CLASSIC_CSS } from '../src/classic-look.js';

const mem = () => { const m = new Map(); return { getItem: (k) => (m.has(k) ? m.get(k) : null), setItem: (k, v) => m.set(k, String(v)) }; };

test('the Material look is the default and the choice is remembered', () => {
  const s = mem();
  assert.equal(readClassic(s), false);
  writeClassic(s, true);
  assert.equal(s.getItem(CLASSIC_KEY), '1');
  assert.equal(readClassic(s), true);
  writeClassic(s, false);
  assert.equal(readClassic(s), false);
});

test('blocked storage falls back to the Material look', () => {
  const blocked = { getItem() { throw new Error('blocked'); }, setItem() { throw new Error('blocked'); } };
  assert.equal(readClassic(blocked), false);
  assert.doesNotThrow(() => writeClassic(blocked, true));
});

test('the plain stylesheet stops every animation and uses system colours', () => {
  assert.match(CLASSIC_CSS, /animation:none!important/);
  assert.match(CLASSIC_CSS, /transition:none!important/);
  assert.match(CLASSIC_CSS, /Canvas/);
});
