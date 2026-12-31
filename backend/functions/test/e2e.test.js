'use strict';
// Full round trip through the emulators: seed, order as a guest, serve and settle as the owner.
//   firebase emulators:exec --project demo-qart --only auth,firestore,functions \
//     "npm --prefix backend/functions run test:e2e"
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const path = require('node:path');
const { initializeApp } = require('firebase/app');
const { getAuth, connectAuthEmulator, signInWithEmailAndPassword } = require('firebase/auth');
const { getFunctions, connectFunctionsEmulator, httpsCallable } = require('firebase/functions');
const { getFirestore, connectFirestoreEmulator, doc, getDoc } = require('firebase/firestore');

const email = 'owner@example.com';
const password = 'secret123';

function client(name) {
  const app = initializeApp({ apiKey: 'demo', projectId: 'demo-qart', appId: 'demo' }, name);
  const functions = getFunctions(app, 'asia-south1');
  connectFunctionsEmulator(functions, '127.0.0.1', 5001);
  const auth = getAuth(app);
  connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
  const db = getFirestore(app);
  connectFirestoreEmulator(db, '127.0.0.1', 8080);
  const call = async (fn, data) => (await httpsCallable(functions, fn)(data)).data;
  return { auth, db, call };
}

test('guest order to paid bill', { timeout: 120000 }, async () => {
  execFileSync('node', [path.join(__dirname, '../scripts/seed.js'), '--project', 'demo-qart',
    '--email', email, '--password', password], { stdio: 'inherit' });
  const guest = client('guest');
  const owner = client('owner');
  await signInWithEmailAndPassword(owner.auth, email, password);

  const placed = await guest.call('placeOrder', {
    restaurantSlug: 'chai-junction', orderType: 'dine_in', tableNo: '02',
    idempotencyKey: '0123456789abcdef0123', items: [{ itemId: 'kulfi', qty: 2 }],
  });
  assert.equal(placed.total, 126);
  const base = { restaurantId: 'chai-junction', orderId: placed.orderId };
  await assert.rejects(guest.call('updateOrderStatus', { ...base, status: 'accepted' }));
  for (const status of ['accepted', 'preparing', 'ready']) await owner.call('updateOrderStatus', { ...base, status });
  const view = await guest.call('getOrderByTrackingCode', { trackingCode: placed.trackingCode });
  assert.equal(view.order.status, 'ready');
  const { sessionId } = (await getDoc(doc(owner.db, 'orders', placed.orderId))).data();
  const paid = await owner.call('settleTableSession', { restaurantId: 'chai-junction', sessionId });
  assert.equal(paid.amount, 126);
});
