import test from 'node:test';
import assert from 'node:assert/strict';
import { InviteState, INVITE_TTL_MS } from '../src/invite-core.js';

const pepper = 'test-pepper-not-a-real-secret';

test('generates 6 digit code valid exactly five minutes and burns on use', async () => {
  const s = new InviteState();
  const first = await s.ensureCurrent(1000, pepper, () => 12345);
  assert.equal(first.code, '012345');
  assert.equal(first.expiresAt, 1000 + INVITE_TTL_MS);
  assert.equal(JSON.stringify(s.toJSON()).includes('012345'), false);
  const redeemed = await s.redeem(2000, pepper, '012345', 'device-a');
  assert.equal(redeemed.ok, true);
  assert.equal(redeemed.status, 'success');
  assert.equal(s.status(2000).status, 'used');
  const reused = await s.redeem(2001, pepper, '012345', 'device-a');
  assert.equal(reused.ok, false);
  assert.equal(reused.status, 'used');
  const fresh = await s.ensureCurrent(2001, pepper, () => 654321);
  assert.equal(fresh.code, '654321');
});

test('expired code cannot redeem and owner current rotates it', async () => {
  const s = new InviteState();
  const first = await s.ensureCurrent(0, pepper, () => 111111);
  const result = await s.redeem(INVITE_TTL_MS, pepper, first.code, 'device-a');
  assert.equal(result.ok, false);
  assert.equal(result.status, 'expired');
  const fresh = await s.ensureCurrent(INVITE_TTL_MS, pepper, () => 222222);
  assert.equal(fresh.code, '222222');
});

test('five wrong attempts lock the device', async () => {
  const s = new InviteState();
  await s.ensureCurrent(0, pepper, () => 123456);
  let result;
  for (let i = 0; i < 5; i++) result = await s.redeem(1000 + i, pepper, '000000', 'device-a');
  assert.equal(result.status, 'locked');
  assert.equal(result.attemptsLeft, 0);
  const correctWhileLocked = await s.redeem(2000, pepper, '123456', 'device-a');
  assert.equal(correctWhileLocked.ok, false);
});

test('reset revokes old code', async () => {
  const s = new InviteState();
  const first = await s.ensureCurrent(0, pepper, () => 123456);
  const second = await s.reset(1000, pepper, () => 654321);
  assert.equal((await s.redeem(2000, pepper, first.code, 'device-a')).ok, false);
  assert.equal((await s.redeem(2000, pepper, second.code, 'device-a')).ok, true);
});

test('owner current re-displays same active code, stored encrypted only', async () => {
  const s = new InviteState();
  const first = await s.ensureCurrent(1000, pepper, () => 424242);
  const again = await s.ensureCurrent(2000, pepper, () => 999999);
  assert.equal(again.code, '424242');
  assert.equal(again.created, false);
  assert.equal(JSON.stringify(s.toJSON()).includes('424242'), false);
  const restored = new InviteState(JSON.parse(JSON.stringify(s.toJSON())));
  assert.equal((await restored.ensureCurrent(3000, pepper)).code, '424242');
  assert.equal(first.expiresAt, again.expiresAt);
});

test('one owner device enrolls by secret hash, second is refused', async () => {
  const s = new InviteState();
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode('device-secret-a'));
  const hash = [...new Uint8Array(digest)].map(b => b.toString(16).padStart(2, '0')).join('');
  assert.equal((await s.enrollOwner(1000, hash)).ok, true);
  assert.equal(await s.isOwnerDevice('device-secret-a'), true);
  assert.equal(await s.isOwnerDevice('device-secret-b'), false);
  assert.equal((await s.enrollOwner(2000, hash)).ok, false);
  s.resetOwnerDevice(3000);
  assert.equal(await s.isOwnerDevice('device-secret-a'), false);
});
