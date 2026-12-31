'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');

const { createFakeDb } = require('./fake-db');
const { restaurant, menuItems, tables } = require('../scripts/sample-data');
const { placeOrder } = require('../src/placeOrder');
const orders = require('../src/orders');
const menu = require('../src/menu');
const requests = require('../src/requests');

const RID = 'chai-junction';
const OWNER = 'owner-uid';
const useEmulator = Boolean(process.env.FIRESTORE_EMULATOR_HOST);
let app;

async function freshDb() {
  if (!useEmulator) return createFakeDb();
  const { initializeApp } = require('firebase-admin/app');
  const { getFirestore } = require('firebase-admin/firestore');
  app = app || initializeApp({ projectId: 'demo-qart' });
  const url = `http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-qart/databases/(default)/documents`;
  await fetch(url, { method: 'DELETE' });
  return getFirestore(app);
}

async function setup({ settings = {}, restaurantPatch = {} } = {}) {
  const db = await freshDb();
  const root = db.collection('restaurants').doc(RID);
  await root.set({ ...restaurant, settings: { ...restaurant.settings, ...settings }, ...restaurantPatch });
  await root.collection('private').doc('config').set({ ownerUid: OWNER, tablePin: '4321', fcmTokens: [] });
  for (const [id, item] of menuItems) await root.collection('menuItems').doc(id).set(item);
  for (const t of tables) await root.collection('tables').doc(t.tableNo).set(t);

  const pushed = [];
  let ip = '10.0.0.1';
  const ctx = (uid = null) => ({
    db, uid, ip, now: () => new Date(), notify: async (_rid, msg) => pushed.push(msg),
  });
  const read = async (ref) => (await ref.get()).data();
  return {
    db,
    pushed,
    guest: ctx(),
    owner: ctx(OWNER),
    stranger: ctx('someone-else'),
    item: (id) => read(root.collection('menuItems').doc(id)),
    table: (no) => read(root.collection('tables').doc(no)),
    order: (id) => read(db.collection('orders').doc(id)),
    session: (id) => read(db.collection('tableSessions').doc(id)),
  };
}

const cart = (items, extra = {}) => ({
  restaurantSlug: RID, orderType: 'dine_in', tableNo: '01', idempotencyKey: randomUUID(), items, ...extra,
});
const line = (itemId, qty = 1, extra = {}) => ({ itemId, qty, ...extra });
const biryani = (qty = 1) => line('chicken-biryani', qty, { portionId: 'half' });
const rejects = (promise, code) => assert.rejects(promise, (e) => {
  assert.equal(e.code, code, e.message);
  return true;
});

test('prices come from the server, with portion, add-ons and tax', async () => {
  const t = await setup();
  const res = await placeOrder(t.guest, cart([
    line('chicken-biryani', 2, { portionId: 'full', addonIds: ['raita'], unitPrice: 1, lineTotal: 1 }),
  ]));
  const order = await t.order(res.orderId);
  assert.equal(order.items[0].unitPrice, 265);
  assert.equal(order.subtotal, 530);
  assert.equal(order.taxAmount, 26.5);
  assert.equal(order.total, 556.5);
  assert.equal(order.tokenNumber, '#1');
  assert.equal(order.status, 'new');
  assert.equal(t.pushed.length, 1);
});

test('the same idempotency key places one order only', async () => {
  const t = await setup();
  const payload = cart([biryani(2)]);
  const [a, b] = await Promise.all([placeOrder(t.guest, payload), placeOrder(t.guest, payload)]);
  assert.equal(a.orderId, b.orderId);
  assert.equal((await placeOrder(t.guest, payload)).duplicate, true);
  assert.equal((await t.item('chicken-biryani')).remainingQty, 4);
});

test('batch stock is shared across lines, runs out, and comes back on rejection', async () => {
  const t = await setup();
  await assert.rejects(placeOrder(t.guest, cart([biryani(4), biryani(3)])), (e) => {
    assert.equal(e.details.reason, 'OUT_OF_STOCK');
    assert.equal(e.details.items[0].available, 6);
    return true;
  });
  const res = await placeOrder(t.guest, cart([biryani(6)]));
  let dish = await t.item('chicken-biryani');
  assert.deepEqual([dish.remainingQty, dish.isAvailable], [0, false]);
  await rejects(placeOrder(t.guest, cart([biryani(1)])), 'failed-precondition');

  await orders.updateOrderStatus(t.owner, { restaurantId: RID, orderId: res.orderId, status: 'rejected', reason: 'Closing' });
  dish = await t.item('chicken-biryani');
  assert.deepEqual([dish.remainingQty, dish.isAvailable], [6, true]);
  // The only order on the bill was rejected, so the table is free again.
  assert.equal((await t.table('01')).status, 'free');
});

test('sold-out, invalid portion and closed restaurant are refused', async () => {
  const t = await setup();
  await rejects(placeOrder(t.guest, cart([line('samosa')])), 'failed-precondition');
  await rejects(placeOrder(t.guest, cart([line('chicken-biryani')])), 'failed-precondition');
  await rejects(placeOrder(t.guest, cart([line('kulfi')], { orderType: 'takeaway' })), 'invalid-argument');
  await rejects(placeOrder(t.guest, cart([line('kulfi', 0)])), 'invalid-argument');
  await rejects(placeOrder(t.guest, cart([line('kulfi')], { tableNo: '99' })), 'failed-precondition');
  const closed = await setup({ restaurantPatch: { kitchenStatus: 'paused' } });
  await rejects(placeOrder(closed.guest, cart([line('kulfi')])), 'failed-precondition');
});

test('a second round joins the same bill and settling frees the table', async () => {
  const t = await setup();
  const one = await placeOrder(t.guest, cart([line('kulfi', 2)]));
  const two = await placeOrder(t.guest, cart([line('paneer-tikka')]));
  const second = await t.order(two.orderId);
  assert.equal(second.roundNumber, 2);
  assert.equal(second.tokenNumber, '#2');
  assert.equal(two.sessionCode, one.sessionCode);
  assert.equal(two.runningTotal, 315);

  await requests.createServiceRequest(t.guest, { restaurantSlug: RID, tableNo: '01', type: 'request_bill' });
  assert.equal((await t.table('01')).status, 'bill_requested');
  const again = await requests.createServiceRequest(t.guest, { restaurantSlug: RID, tableNo: '01', type: 'request_bill' });
  assert.equal(again.alreadyOpen, true);

  const view = await orders.getOrderByTrackingCode(t.guest, { trackingCode: one.trackingCode });
  assert.equal(view.session.rounds.length, 2);
  assert.equal(view.order.customerPhone, undefined);

  const sessionId = second.sessionId;
  await rejects(orders.settleTableSession(t.stranger, { restaurantId: RID, sessionId }), 'permission-denied');
  const paid = await orders.settleTableSession(t.owner, { restaurantId: RID, sessionId });
  assert.equal(paid.amount, 315);
  assert.equal((await t.table('01')).status, 'free');
  assert.equal((await t.order(one.orderId)).paymentStatus, 'paid');
  assert.equal((await t.session(sessionId)).status, 'paid_closed');

  const next = await placeOrder(t.guest, cart([line('kulfi')]));
  assert.equal((await t.order(next.orderId)).roundNumber, 1);
});

test('without a running tab each table order is settled by table number', async () => {
  const t = await setup({ settings: { enableTableTab: false, orderApprovalMode: 'auto' } });
  const res = await placeOrder(t.guest, cart([line('kulfi')]));
  const order = await t.order(res.orderId);
  assert.equal(order.sessionId, null);
  assert.equal(order.status, 'accepted');
  const paid = await orders.settleTableSession(t.owner, { restaurantId: RID, tableNo: '01' });
  assert.equal(paid.amount, 63);
  assert.equal((await t.table('01')).status, 'free');
});

test('removing a dish mid-order recalculates the total and marks it sold out', async () => {
  const t = await setup();
  const res = await placeOrder(t.guest, cart([biryani(2), line('kulfi')]));
  const out = await orders.markOrderItemUnavailable(t.owner, { restaurantId: RID, orderId: res.orderId, lineIndex: 0 });
  assert.equal(out.total, 63);
  const dish = await t.item('chicken-biryani');
  assert.deepEqual([dish.remainingQty, dish.isAvailable], [0, false]);
  const order = await t.order(res.orderId);
  assert.equal(order.items[0].itemStatus, 'unavailable_removed');
  assert.equal((await t.session(order.sessionId)).runningTotal, 63);

  const last = await orders.markOrderItemUnavailable(t.owner,
    { restaurantId: RID, orderId: res.orderId, lineIndex: 1, markDishSoldOut: false });
  assert.equal(last.status, 'cancelled');
  assert.equal((await t.table('01')).status, 'free');
});

test('status follows the allowed order and only for the owner', async () => {
  const t = await setup();
  const { orderId } = await placeOrder(t.guest, cart([line('kulfi')]));
  const move = (ctx, status, extra) => orders.updateOrderStatus(ctx, { restaurantId: RID, orderId, status, ...extra });
  await rejects(move(t.guest, 'accepted'), 'unauthenticated');
  await rejects(move(t.stranger, 'accepted'), 'permission-denied');
  await rejects(move(t.owner, 'served_completed'), 'failed-precondition');
  await rejects(move(t.owner, 'rejected'), 'invalid-argument');
  for (const status of ['accepted', 'preparing', 'ready', 'served_completed']) await move(t.owner, status);
  const order = await t.order(orderId);
  assert.equal(order.statusHistory.length, 5);
  assert.equal(order.acknowledged, true);
});

test('table PIN is checked and guessing is limited', async () => {
  const t = await setup({ settings: { requireTablePin: true } });
  await placeOrder(t.guest, cart([line('kulfi')], { tablePin: '4321' }));
  for (let i = 0; i < 8; i++) {
    await rejects(placeOrder(t.guest, cart([line('kulfi')], { tablePin: '0000' })), 'permission-denied');
  }
  await rejects(placeOrder(t.guest, cart([line('kulfi')], { tablePin: '4321' })), 'resource-exhausted');
});

test('owner stock controls and guest demand counter', async () => {
  const t = await setup();
  const base = { restaurantId: RID, itemId: 'gulab-jamun' };
  await menu.adjustBatchQty(t.owner, { ...base, setTo: 0 });
  assert.equal((await t.item('gulab-jamun')).isAvailable, false);
  await rejects(menu.toggleDishAvailability(t.owner, { ...base, isAvailable: true }), 'failed-precondition');
  await menu.adjustBatchQty(t.owner, { ...base, delta: 1 });
  assert.equal((await t.item('gulab-jamun')).isAvailable, true);
  await menu.toggleDishAvailability(t.owner, { ...base, isAvailable: false });
  await menu.adjustBatchQty(t.owner, { ...base, delta: 1 });
  assert.equal((await t.item('gulab-jamun')).isAvailable, false, 'a manual switch-off stays off');

  await requests.recordDishRequest(t.guest, { restaurantSlug: RID, itemId: 'samosa' });
  assert.equal((await t.item('samosa')).dishRequestCount, 1);
  await rejects(requests.recordDishRequest(t.guest, { restaurantSlug: RID, itemId: 'kulfi' }), 'failed-precondition');
  await rejects(menu.adjustBatchQty(t.stranger, { ...base, delta: 1 }), 'permission-denied');
});
