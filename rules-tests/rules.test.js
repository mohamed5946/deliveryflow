// Behavioural Firestore rules tests (emulator, demo project only).
// Run: cd rules-tests && npm install && npm test
// firebase.json at the repo root points the emulator at
// ../firestore.rules; emulators:exec is invoked from this folder,
// so the config path is passed explicitly in package.json's script
// via the repo-root firebase.json discovered upward.
const fs = require('fs');
const path = require('path');
const assert = require('assert');
const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require('@firebase/rules-unit-testing');
const {
  doc, getDoc, setDoc, updateDoc, deleteDoc, collection, getDocs,
  Timestamp,
} = require('firebase/firestore');

const rules = fs.readFileSync(
  path.join(__dirname, '..', 'firestore.rules'), 'utf8');

let env;
let passed = 0;
async function check(name, promise, shouldSucceed) {
  try {
    if (shouldSucceed) await assertSucceeds(promise);
    else await assertFails(promise);
    passed++;
    console.log(`ok - ${name}`);
  } catch (e) {
    console.error(`FAIL - ${name}: ${e.message}`);
    process.exitCode = 1;
  }
}

const profile = (over = {}) => ({
  email: 'driver@example.com', username: 'driver', role: 'driver',
  phone: '1012345678', mustChangePassword: false, blocked: false,
  blockedAt: 0, blockedBy: '', payoutMethod: 'none',
  payoutNumber: '', payoutName: '', officeId: '', ...over,
});
const summary = (over = {}) => ({
  dateKey: '2027-01-04', ordersCount: 10, totalKm: 50,
  salaryTotal: 10 * 20 + 100 + 30, // orders*price+fixed+distance
  updatedAtMillis: 1, orderPrice: 20, dailyFixedPay: 100,
  distanceBonus: 30, manualBonus: 0, flatBonus: 0, orderEarnings: 0,
  editedByManagerUid: '', editedByManagerAtMillis: 0,
  expireAt: Timestamp.fromDate(new Date('2027-01-25')), ...over,
});
const rollup = (over = {}) => ({
  weekKey: '2027-01-03', ordersCount: 60, totalKm: 300,
  ordersAmount: 1200, fixedPayAmount: 600, distanceBonus: 180,
  manualBonus: 0, flatBonus: 0, salaryBase: 1980,
  adjustmentsTotal: 50, salaryTotal: 2030, adjustmentCount: 1,
  updatedAtMillis: 1, ...over,
});

async function main() {
  env = await initializeTestEnvironment({
    projectId: 'demo-deliveryflow',
    firestore: { rules, host: '127.0.0.1', port: 8080 },
  });
  await env.clearFirestore();

  const driver = env.authenticatedContext('driver1').firestore();
  const other = env.authenticatedContext('driver2').firestore();
  const manager = env.authenticatedContext('mgr1').firestore();
  const anon = env.unauthenticatedContext().firestore();

  // Seed: manager (office A), driver1 (office A), driver2 (office B).
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users/mgr1'),
      profile({ email: 'm@example.com', username: 'mgr',
        role: 'manager', officeId: 'A' }));
    await setDoc(doc(db, 'users/driver1'), profile({ officeId: 'A' }));
    await setDoc(doc(db, 'users/driver2'),
      profile({ email: 'd2@example.com', username: 'driver2',
        officeId: 'B' }));
    await setDoc(doc(db, 'users/driver1/weekRollups/2027-01-03'),
      rollup());
    await setDoc(doc(db, 'users/driver2/weekRollups/2027-01-03'),
      rollup());
    await setDoc(doc(db, 'usernames/driver'),
      { email: 'driver@example.com', uid: 'driver1' });
  });

  // P0: nobody deletes a weekRollup — not owner, not manager.
  await check('owner cannot delete own weekRollup',
    deleteDoc(doc(driver, 'users/driver1/weekRollups/2027-01-03')), false);
  await check('manager cannot delete weekRollup',
    deleteDoc(doc(manager, 'users/driver1/weekRollups/2027-01-03')), false);

  // Salary arithmetic validation.
  await check('owner writes consistent summary',
    setDoc(doc(driver, 'users/driver1/summaries/2027-01-04'), summary()),
    true);
  await check('owner summary with inflated total rejected',
    setDoc(doc(driver, 'users/driver1/summaries/2027-01-05'),
      summary({ dateKey: '2027-01-05', salaryTotal: 99999 })), false);
  await check('owner per-order summary accepted',
    setDoc(doc(driver, 'users/driver1/summaries/2027-01-06'),
      summary({ dateKey: '2027-01-06', orderPrice: 0, dailyFixedPay: 0,
        distanceBonus: 0, orderEarnings: 450, salaryTotal: 450 })), true);
  await check('owner cannot forge manager stamp',
    setDoc(doc(driver, 'users/driver1/summaries/2027-01-07'),
      summary({ dateKey: '2027-01-07', editedByManagerUid: 'mgr1' })),
    false);
  await check('rollup with expireAt rejected',
    setDoc(doc(driver, 'users/driver1/weekRollups/2027-01-10'),
      rollup({ weekKey: '2027-01-10',
        expireAt: Timestamp.fromDate(new Date()) })), false);
  await check('rollup total != base+adjustments rejected',
    setDoc(doc(driver, 'users/driver1/weekRollups/2027-01-10'),
      rollup({ weekKey: '2027-01-10', salaryTotal: 5000 })), false);

  // Locked gate: manager locks, owner frozen, manager can unlock.
  await check('manager locks summary',
    updateDoc(doc(manager, 'users/driver1/summaries/2027-01-04'),
      { locked: true }), true);
  await check('owner cannot update locked summary',
    setDoc(doc(driver, 'users/driver1/summaries/2027-01-04'),
      summary({ locked: true })), false);
  await check('owner cannot delete locked summary',
    deleteDoc(doc(driver, 'users/driver1/summaries/2027-01-04')), false);
  await check('owner cannot self-lock a new summary',
    setDoc(doc(driver, 'users/driver1/summaries/2027-01-08'),
      summary({ dateKey: '2027-01-08', locked: true })), false);
  await check('manager unlocks summary',
    updateDoc(doc(manager, 'users/driver1/summaries/2027-01-04'),
      { locked: false }), true);

  // Tenancy: manager (A) vs driver2 (B).
  await check('cross-office manager cannot read salary subcollection',
    getDoc(doc(manager, 'users/driver2/weekRollups/2027-01-03')), false);
  await check('cross-office manager cannot edit profile',
    updateDoc(doc(manager, 'users/driver2'), { username: 'hacked' }),
    false);
  await check('same-office manager reads rollup',
    getDoc(doc(manager, 'users/driver1/weekRollups/2027-01-03')), true);
  await check('other driver cannot read summaries',
    getDocs(collection(other, 'users/driver1/summaries')), false);

  // Profile self-edit hardening.
  await check('owner cannot change own officeId',
    updateDoc(doc(driver, 'users/driver1'), { officeId: 'B' }), false);
  await check('owner cannot change own email',
    updateDoc(doc(driver, 'users/driver1'),
      { email: 'new@example.com' }), false);
  await check('owner cannot self-block/unblock fields',
    updateDoc(doc(driver, 'users/driver1'), { blockedBy: 'x' }), false);
  await check('owner writes live location with expiry',
    updateDoc(doc(driver, 'users/driver1'), {
      lastLat: 30.04, lastLng: 31.23, lastLocationAtMillis: 1000,
      lastLocationExpiresAtMillis: 1000 + 7200000 }), true);
  await check('out-of-range latitude rejected',
    updateDoc(doc(driver, 'users/driver1'), { lastLat: 999 }), false);

  // Login lookups: pre-auth get works, list denied, shape locked.
  await check('anon resolves username lookup',
    getDoc(doc(anon, 'usernames/driver')), true);
  await check('anon cannot list lookups',
    getDocs(collection(anon, 'usernames')), false);
  await check('lookup create with extra PII rejected',
    setDoc(doc(other, 'usernames/driver2'),
      { email: 'd2@example.com', uid: 'driver2', phone: '01012345678' }),
    false);
  await check('lookup create exact shape accepted',
    setDoc(doc(other, 'usernames/driver2'),
      { email: 'd2@example.com', uid: 'driver2' }), true);

  // Adjustments stay manager-only, never self.
  await check('driver cannot create own adjustment',
    setDoc(doc(driver, 'users/driver1/adjustments/a1'), {
      type: 'bonus', amount: 100, reason: 'x', weekKey: '2027-01-03',
      createdBy: 'driver1', createdAtMillis: 1 }), false);
  await check('manager creates adjustment for same-office driver',
    setDoc(doc(manager, 'users/driver1/adjustments/a1'), {
      type: 'bonus', amount: 100, reason: 'good week',
      weekKey: '2027-01-03', createdBy: 'mgr1', createdAtMillis: 1 }),
    true);

  await env.cleanup();
  console.log(`\n${passed} checks passed`);
  assert.strictEqual(process.exitCode ?? 0, 0);
}

main().catch((e) => { console.error(e); process.exit(1); });
