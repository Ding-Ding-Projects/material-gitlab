import test from 'node:test';
import assert from 'node:assert/strict';
import { nextMessState, inQuietHours, MESS_EVERY, MESS_ASK, MESS_ATOM } from '../src/clean-mess.js';

test('first visit starts the clock without a reminder', () => {
  const r = nextMessState({}, 1_000);
  assert.equal(r.show, false);
  assert.equal(r.state.lastAt, 1_000);
});

test('one reminder per 3 hours, never inside quiet hours, never when turned off', () => {
  const noon = new Date(2026, 11, 22, 12).getTime();
  assert.equal(nextMessState({ lastAt: noon - MESS_EVERY + 1 }, noon).show, false);
  const due = nextMessState({ lastAt: noon - MESS_EVERY }, noon);
  assert.equal(due.show, true);
  assert.equal(nextMessState(due.state, noon + 60_000).show, false);
  const night = new Date(2026, 11, 22, 23).getTime();
  assert.equal(nextMessState({ lastAt: 1 }, night).show, false);
  assert.equal(nextMessState({ lastAt: 1, on: false }, noon).show, false);
  assert.equal(inQuietHours(7, 22, 8), true);
});

test('both sentences are said outright', () => {
  assert.equal(MESS_ASK, 'Did you clean the mess yet?');
  assert.equal(MESS_ATOM, "Your brother's expectations are sky high. Even an atom growing wrong will start a war!");
});
