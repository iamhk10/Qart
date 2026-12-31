'use strict';
const { fail, bad, str, PATTERNS, rateLimit, refs } = require('./lib');

const SERVICE_LABELS = { call_waiter: 'called a waiter', request_bill: 'requested the bill', water: 'asked for water' };

async function recordDishRequest(ctx, data) {
  const rid = str(data?.restaurantSlug, 'restaurant', { required: true, pattern: PATTERNS.slug });
  const itemId = str(data.itemId, 'itemId', { required: true, pattern: PATTERNS.id });
  const note = str(data.note, 'Note', { max: 200 });
  const phone = str(data.phone, 'Phone number', { max: 10, pattern: PATTERNS.phone });
  await rateLimit(ctx, `dish:${rid}:${ctx.ip}`, 30);
  await rateLimit(ctx, `dish:${rid}:${itemId}:${ctx.ip}`, 3);
  const r = refs(ctx.db);
  const requestRef = ctx.db.collection('dishRequests').doc();

  await ctx.db.runTransaction(async (tx) => {
    const restaurant = await tx.get(r.restaurant(rid));
    const snap = await tx.get(r.item(rid, itemId));
    if (!restaurant.exists || !snap.exists || !snap.data().isVisible) fail('not-found', 'Dish not found.');
    const item = snap.data();
    if (item.isAvailable) fail('failed-precondition', 'Good news: this dish is available now.');
    tx.update(r.item(rid, itemId), { dishRequestCount: Number(item.dishRequestCount || 0) + 1 });
    tx.set(requestRef, { restaurantId: rid, itemId, itemName: item.name, note, phone, createdAt: ctx.now() });
  });
  return { ok: true };
}

async function createServiceRequest(ctx, data) {
  const rid = str(data?.restaurantSlug, 'restaurant', { required: true, pattern: PATTERNS.slug });
  const tableNo = str(data.tableNo, 'Table', { required: true, pattern: PATTERNS.tableNo });
  const type = str(data.type, 'type', { required: true });
  if (!SERVICE_LABELS[type]) bad('Unknown request.');
  await rateLimit(ctx, `service:${rid}:${ctx.ip}`, 30);
  const r = refs(ctx.db);
  const requestRef = ctx.db.collection('serviceRequests').doc();
  const open = ctx.db.collection('serviceRequests').where('restaurantId', '==', rid)
    .where('tableNo', '==', tableNo).where('type', '==', type).where('status', '==', 'open').limit(1);

  const created = await ctx.db.runTransaction(async (tx) => {
    const restaurant = await tx.get(r.restaurant(rid));
    if (!restaurant.exists) fail('not-found', 'Restaurant not found.');
    if (!restaurant.data().isOpen) fail('failed-precondition', 'The restaurant is closed.');
    if (!restaurant.data().settings?.enableCallWaiter) fail('failed-precondition', 'Please call the staff directly.');
    const table = await tx.get(r.table(rid, tableNo));
    if (!table.exists || !table.data().isActive) fail('failed-precondition', 'Unknown table.');
    const existing = await tx.get(open);
    let session = null;
    const sessionId = table.data().currentSessionId;
    if (type === 'request_bill' && sessionId) session = await tx.get(r.session(sessionId));

    if (type === 'request_bill' && table.data().status !== 'free') {
      tx.update(r.table(rid, tableNo), { status: 'bill_requested' });
      if (session?.exists && session.data().status === 'open') {
        tx.update(r.session(sessionId), { status: 'bill_requested' });
      }
    }
    if (!existing.empty) return false; // already waiting for the staff
    tx.set(requestRef, { restaurantId: rid, tableNo, type, status: 'open', createdAt: ctx.now() });
    return true;
  });

  if (created) {
    await ctx.notify(rid, {
      title: `Table ${tableNo} ${SERVICE_LABELS[type]}`,
      body: 'Open Qart to mark it done.',
      data: { type: 'service_request', requestId: requestRef.id },
    });
  }
  return { ok: true, alreadyOpen: !created };
}

module.exports = { recordDishRequest, createServiceRequest };
