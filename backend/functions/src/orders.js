'use strict';
const {
  fail, bad, str, PATTERNS, businessDay, toMillis, rateLimit, refs, requireOwner,
} = require('./lib');
const { computeTotals, sessionTotal, BILLABLE_EXCLUDED } = require('./pricing');

const TRANSITIONS = {
  new: ['accepted', 'rejected', 'cancelled'],
  accepted: ['preparing', 'ready', 'rejected', 'cancelled'],
  preparing: ['ready', 'rejected', 'cancelled'],
  ready: ['served_completed', 'cancelled'],
  served_completed: [],
  rejected: [],
  cancelled: [],
};

/** Reads everything needed to restore batch stock for the given lines. */
async function readBatchItems(tx, r, rid, lines) {
  const ids = [...new Set(lines.map((l) => l.itemId))];
  if (!ids.length) return new Map();
  const snaps = await tx.getAll(...ids.map((id) => r.item(rid, id)));
  return new Map(snaps.map((s, i) => [ids[i], s.exists ? s.data() : null]));
}

function restoreStock(tx, r, rid, lines, menu) {
  const back = new Map();
  for (const line of lines) back.set(line.itemId, (back.get(line.itemId) || 0) + line.qty);
  for (const [itemId, qty] of back) {
    const item = menu.get(itemId);
    if (!item || item.availabilityMode !== 'daily_batch') continue;
    const patch = { remainingQty: Number(item.remainingQty || 0) + qty };
    if (item.autoSoldOut) Object.assign(patch, { isAvailable: true, autoSoldOut: false, unavailableReason: '' });
    tx.update(r.item(rid, itemId), patch);
  }
}

/** Session and table as they are now, plus the other orders on the bill. */
async function readSession(tx, r, order, orderId) {
  const out = { session: null, others: [], table: null };
  if (order.sessionId) {
    const snap = await tx.get(r.session(order.sessionId));
    if (snap.exists) {
      out.session = snap.data();
      const ids = out.session.orderIds.filter((id) => id !== orderId);
      if (ids.length) {
        out.others = (await tx.getAll(...ids.map((id) => r.order(id))))
          .filter((s) => s.exists).map((s) => s.data());
      }
    }
  }
  if (order.tableNo) {
    const snap = await tx.get(r.table(order.restaurantId, order.tableNo));
    if (snap.exists) out.table = snap.data();
  }
  return out;
}

/** Keeps the bill total right, and closes a bill on which nothing is chargeable. */
function writeSession(tx, r, order, ctxData, now) {
  const { session, others, table } = ctxData;
  if (!session || session.status === 'paid_closed') return;
  const all = [...others, order];
  const patch = { runningTotal: sessionTotal(all) };
  if (all.every((o) => BILLABLE_EXCLUDED.has(o.status))) {
    Object.assign(patch, { status: 'paid_closed', closedAt: now });
    if (table && table.currentSessionId === order.sessionId) {
      tx.update(r.table(order.restaurantId, order.tableNo), { status: 'free', currentSessionId: null });
    }
  }
  tx.update(r.session(order.sessionId), patch);
}

async function loadOwnedOrder(ctx, data) {
  const rid = await requireOwner(ctx, data?.restaurantId);
  const orderId = str(data.orderId, 'orderId', { required: true, pattern: PATTERNS.id });
  return { rid, orderId };
}

async function updateOrderStatus(ctx, data) {
  const { rid, orderId } = await loadOwnedOrder(ctx, data);
  const next = str(data.status, 'status', { required: true });
  const reason = str(data.reason, 'Reason', { max: 200, required: next === 'rejected' });
  const r = refs(ctx.db);

  await ctx.db.runTransaction(async (tx) => {
    const snap = await tx.get(r.order(orderId));
    if (!snap.exists || snap.data().restaurantId !== rid) fail('not-found', 'Order not found.');
    const order = snap.data();
    if (order.status === next) return;
    if (!TRANSITIONS[order.status]?.includes(next)) {
      fail('failed-precondition', `This order is already ${order.status.replace('_', ' ')}.`);
    }
    const now = ctx.now();
    const dropped = BILLABLE_EXCLUDED.has(next);
    const active = order.items.filter((i) => i.itemStatus === 'active');
    // Plates go back only if they were not cooked yet and the count is still today's.
    const restore = dropped && order.status !== 'ready'
      && businessDay(new Date(toMillis(order.createdAt))) === businessDay(now);
    const menu = restore ? await readBatchItems(tx, r, rid, active) : new Map();
    const sessionData = await readSession(tx, r, order, orderId);

    const patch = {
      status: next,
      acknowledged: true,
      updatedAt: now,
      statusHistory: [...order.statusHistory, { status: next, at: now, by: 'owner', note: reason }],
    };
    if (dropped) patch.rejectionReason = reason;
    if (restore) restoreStock(tx, r, rid, active, menu);
    tx.update(r.order(orderId), patch);
    writeSession(tx, r, { ...order, ...patch }, sessionData, now);
    // Without a running tab the table frees itself when a rejected order was all it had.
    if (dropped && !order.sessionId && sessionData.table?.status === 'occupied') {
      tx.update(r.table(rid, order.tableNo), { status: 'free' });
    }
  });
  return { ok: true };
}

async function markOrderItemUnavailable(ctx, data) {
  const { rid, orderId } = await loadOwnedOrder(ctx, data);
  const index = Number(data.lineIndex);
  if (!Number.isInteger(index) || index < 0) bad('Choose a dish to remove.');
  const soldOut = data.markDishSoldOut !== false;
  const r = refs(ctx.db);

  return ctx.db.runTransaction(async (tx) => {
    const snap = await tx.get(r.order(orderId));
    if (!snap.exists || snap.data().restaurantId !== rid) fail('not-found', 'Order not found.');
    const order = snap.data();
    if (!['new', 'accepted', 'preparing'].includes(order.status)) {
      fail('failed-precondition', 'Dishes can only be removed before the order is ready.');
    }
    const target = order.items[index];
    if (!target || target.itemStatus !== 'active') fail('failed-precondition', 'Dish already removed.');

    // Sold out means every line of that dish goes, not just the tapped one.
    const hit = (line, i) => line.itemStatus === 'active' && (soldOut ? line.itemId === target.itemId : i === index);
    const removed = order.items.filter(hit);
    const items = order.items.map((line, i) => (hit(line, i) ? { ...line, itemStatus: 'unavailable_removed' } : line));
    const now = ctx.now();
    const menu = await readBatchItems(tx, r, rid, removed);
    const sessionData = await readSession(tx, r, order, orderId);

    const empty = items.every((i) => i.itemStatus !== 'active');
    const status = empty ? 'cancelled' : order.status;
    const note = `${target.name} is unavailable and was removed`;
    const patch = {
      items,
      ...computeTotals(items, order.taxPercent, order.serviceChargePercent),
      status,
      updatedAt: now,
      statusHistory: [...order.statusHistory, { status, at: now, by: 'owner', note }],
    };
    if (empty) Object.assign(patch, { rejectionReason: note, acknowledged: true });

    const item = menu.get(target.itemId);
    if (soldOut && item) {
      const dish = { isAvailable: false, autoSoldOut: false, unavailableReason: 'Sold out today' };
      if (item.availabilityMode === 'daily_batch') dish.remainingQty = 0;
      tx.update(r.item(rid, target.itemId), dish);
    } else {
      restoreStock(tx, r, rid, removed, menu);
    }
    tx.update(r.order(orderId), patch);
    writeSession(tx, r, { ...order, ...patch }, sessionData, now);
    return { ok: true, total: patch.total, status };
  });
}

const publicOrder = (o) => ({
  tokenNumber: o.tokenNumber,
  roundNumber: o.roundNumber,
  orderType: o.orderType,
  tableNo: o.tableNo,
  customerName: o.customerName,
  items: o.items.map((i) => ({
    name: i.name, dietType: i.dietType, portionLabel: i.portionLabel, addonLabels: i.addonLabels,
    qty: i.qty, unitPrice: i.unitPrice, lineTotal: i.lineTotal, cookingNote: i.cookingNote,
    itemStatus: i.itemStatus,
  })),
  subtotal: o.subtotal,
  taxAmount: o.taxAmount,
  serviceChargeAmount: o.serviceChargeAmount,
  total: o.total,
  status: o.status,
  paymentStatus: o.paymentStatus,
  rejectionReason: o.rejectionReason,
  estimatedWaitMinutes: o.estimatedWaitMinutes,
  createdAt: toMillis(o.createdAt),
});

/** Narrow public read: one order by its unguessable code, plus its own table bill. */
async function getOrderByTrackingCode(ctx, data) {
  const code = str(data?.trackingCode, 'Tracking code', { required: true, pattern: PATTERNS.trackingCode });
  await rateLimit(ctx, `track:${ctx.ip}`, 2000);
  const found = await ctx.db.collection('orders').where('trackingCode', '==', code).limit(1).get();
  if (found.empty) fail('not-found', 'Order not found.');
  const order = found.docs[0].data();
  const r = refs(ctx.db);

  let session = null;
  if (order.sessionId) {
    const snap = await r.session(order.sessionId).get();
    if (snap.exists) {
      const s = snap.data();
      const orders = s.orderIds.length
        ? (await ctx.db.getAll(...s.orderIds.map((id) => r.order(id)))).filter((x) => x.exists).map((x) => x.data())
        : [];
      session = {
        status: s.status,
        sessionCode: s.sessionCode,
        runningTotal: s.runningTotal,
        rounds: orders.map((o) => publicOrder({ ...o, customerName: '' })),
      };
    }
  }
  return { restaurantSlug: order.restaurantSlug, order: publicOrder(order), session };
}

/**
 * Takes payment. Pass sessionId (running tab), tableNo (no tab) or orderId (one order).
 */
async function settleTableSession(ctx, data) {
  const rid = await requireOwner(ctx, data?.restaurantId);
  const sessionId = str(data.sessionId, 'sessionId', { pattern: PATTERNS.id });
  const orderId = str(data.orderId, 'orderId', { pattern: PATTERNS.id });
  let tableNo = str(data.tableNo, 'Table', { pattern: PATTERNS.tableNo });
  if (!sessionId && !orderId && !tableNo) bad('Nothing to settle.');
  const r = refs(ctx.db);

  return ctx.db.runTransaction(async (tx) => {
    let session = null;
    let snaps = [];
    if (sessionId) {
      const s = await tx.get(r.session(sessionId));
      if (!s.exists || s.data().restaurantId !== rid) fail('not-found', 'Bill not found.');
      session = s.data();
      tableNo = session.tableNo;
      if (session.orderIds.length) snaps = await tx.getAll(...session.orderIds.map((id) => r.order(id)));
    } else if (orderId) {
      const s = await tx.get(r.order(orderId));
      if (!s.exists || s.data().restaurantId !== rid) fail('not-found', 'Order not found.');
      if (s.data().sessionId) fail('failed-precondition', 'Settle this order from its table bill.');
      snaps = [s];
      tableNo = '';
    } else {
      const q = ctx.db.collection('orders').where('restaurantId', '==', rid)
        .where('tableNo', '==', tableNo).where('paymentStatus', '==', 'unpaid');
      snaps = (await tx.get(q)).docs.filter((d) => !d.data().sessionId);
    }
    const table = tableNo ? await tx.get(r.table(rid, tableNo)) : null;

    const now = ctx.now();
    let paid = 0;
    for (const snap of snaps) {
      if (!snap.exists) continue;
      const order = snap.data();
      if (BILLABLE_EXCLUDED.has(order.status) || order.paymentStatus === 'paid') continue;
      const patch = { paymentStatus: 'paid', acknowledged: true, updatedAt: now };
      if (order.status === 'ready') {
        patch.status = 'served_completed';
        patch.statusHistory = [...order.statusHistory, { status: 'served_completed', at: now, by: 'owner' }];
      }
      tx.update(r.order(snap.id), patch);
      paid += order.total;
    }
    if (session) tx.update(r.session(sessionId), { status: 'paid_closed', closedAt: now });
    if (table?.exists && (!table.data().currentSessionId || table.data().currentSessionId === sessionId)) {
      tx.update(r.table(rid, tableNo), { status: 'free', currentSessionId: null });
    }
    return { ok: true, amount: Math.round(paid * 100) / 100 };
  });
}

module.exports = {
  updateOrderStatus, markOrderItemUnavailable, getOrderByTrackingCode, settleTableSession, TRANSITIONS,
};
