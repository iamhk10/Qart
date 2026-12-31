'use strict';
const {
  fail, bad, str, PATTERNS, paise, rupees, businessDay, randomCode, hash, rateLimit, refs,
} = require('./lib');
const { computeTotals, sessionTotal, estimateWait } = require('./pricing');
const { initialPayment } = require('./payments');

const MAX_LINES = 40;
const MAX_QTY = 20;

function parseInput(data) {
  const orderType = data.orderType;
  if (!['dine_in', 'takeaway'].includes(orderType)) bad('Choose dine-in or takeaway.');
  if (!Array.isArray(data.items) || !data.items.length) bad('Your cart is empty.');
  if (data.items.length > MAX_LINES) bad('Too many dishes in one order.');

  const items = data.items.map((line) => {
    const qty = Number(line?.qty);
    if (!Number.isInteger(qty) || qty < 1 || qty > MAX_QTY) bad(`Quantity must be 1 to ${MAX_QTY}.`);
    const addonIds = Array.isArray(line.addonIds) ? line.addonIds : [];
    if (addonIds.length > 15 || new Set(addonIds).size !== addonIds.length) bad('Invalid add-ons.');
    return {
      itemId: str(line.itemId, 'itemId', { required: true, pattern: PATTERNS.id }),
      portionId: str(line.portionId, 'portion', { pattern: PATTERNS.id }),
      addonIds: addonIds.map((a) => str(a, 'add-on', { required: true, pattern: PATTERNS.id })),
      qty,
      cookingNote: str(line.cookingNote, 'Cooking instructions', { max: 200 }),
    };
  });

  const takeaway = orderType === 'takeaway';
  return {
    restaurantId: str(data.restaurantSlug, 'restaurant', { required: true, pattern: PATTERNS.slug }),
    orderType,
    tableNo: takeaway ? '' : str(data.tableNo, 'Table', { required: true, pattern: PATTERNS.tableNo }),
    customerName: str(data.customerName, 'Name', { max: 60, required: takeaway }),
    customerPhone: str(data.customerPhone, '10-digit phone number',
      { max: 10, required: takeaway, pattern: PATTERNS.phone }),
    tablePin: str(data.tablePin, 'PIN', { max: 4 }),
    idempotencyKey: str(data.idempotencyKey, 'idempotencyKey',
      { required: true, pattern: /^[A-Za-z0-9-]{16,64}$/ }),
    items,
  };
}

const replay = (doc) => ({ ...doc.result, duplicate: true });

/** Prices one cart line from the server copy of the menu item. */
function priceLine(line, item) {
  const portions = item.portions || [];
  let portion = null;
  if (portions.length) {
    portion = portions.find((p) => p.id === line.portionId);
    if (!portion) fail('failed-precondition', `Choose a portion for ${item.name}.`,
      { reason: 'MENU_CHANGED' });
  }
  const addons = line.addonIds.map((id) => {
    const addon = (item.addons || []).find((a) => a.id === id);
    if (!addon) fail('failed-precondition', `An add-on for ${item.name} is no longer offered.`,
      { reason: 'MENU_CHANGED' });
    return addon;
  });
  const unit = paise(item.price) + paise(portion?.priceDelta)
    + addons.reduce((s, a) => s + paise(a.price), 0);
  return {
    itemId: line.itemId,
    name: item.name,
    dietType: item.dietType,
    portionLabel: portion ? portion.label : '',
    addonLabels: addons.map((a) => a.label),
    unitPrice: rupees(unit),
    qty: line.qty,
    cookingNote: line.cookingNote,
    itemStatus: 'active',
    lineTotal: rupees(unit * line.qty),
  };
}

async function placeOrder(ctx, data) {
  const input = parseInput(data || {});
  const { db } = ctx;
  const r = refs(db);
  const rid = input.restaurantId;
  const idemRef = db.collection('idempotency').doc(hash(`${rid}:${input.idempotencyKey}`));

  // A retry of an order that already went through must succeed, whatever changed since.
  const earlier = await idemRef.get();
  if (earlier.exists) return replay(earlier.data());

  await rateLimit(ctx, `order:${rid}:${ctx.ip}`, 40);

  const [restaurantSnap, configSnap] = await Promise.all([r.restaurant(rid).get(), r.config(rid).get()]);
  if (!restaurantSnap.exists || !configSnap.exists) fail('not-found', 'Restaurant not found.');

  if (restaurantSnap.data().settings?.requireTablePin) {
    // Count the attempt before comparing so parallel guesses cannot slip past the limit.
    const giveBackIp = await rateLimit(ctx, `pin:${rid}:${ctx.ip}`, 8);
    const giveBackAll = await rateLimit(ctx, `pin:${rid}`, 100);
    if (!input.tablePin || input.tablePin !== configSnap.data().tablePin) {
      fail('permission-denied', 'Wrong table PIN. Ask the staff for today\'s PIN.', { reason: 'BAD_PIN' });
    }
    await Promise.all([giveBackIp(), giveBackAll()]);
  }

  const orderRef = db.collection('orders').doc();
  const newSessionRef = db.collection('tableSessions').doc();
  const itemIds = [...new Set(input.items.map((i) => i.itemId))];

  const outcome = await db.runTransaction(async (tx) => {
    const idem = await tx.get(idemRef);
    if (idem.exists) return { result: replay(idem.data()) };

    const restaurant = (await tx.get(r.restaurant(rid))).data();
    const config = (await tx.get(r.config(rid))).data();
    const settings = restaurant.settings || {};
    if (!restaurant.isOpen || restaurant.kitchenStatus === 'paused') {
      fail('failed-precondition', 'The restaurant is not taking orders right now.', { reason: 'CLOSED' });
    }
    const dineIn = input.orderType === 'dine_in';
    if (dineIn && !settings.allowDineIn) fail('failed-precondition', 'Dine-in ordering is off.');
    if (!dineIn && !settings.allowTakeaway) fail('failed-precondition', 'Takeaway ordering is off.');

    const itemSnaps = await tx.getAll(...itemIds.map((id) => r.item(rid, id)));
    const menu = new Map(itemSnaps.map((s, i) => [itemIds[i], s.exists ? s.data() : null]));

    let table = null;
    let session = null;
    let sessionRef = null;
    let sessionOrders = [];
    if (dineIn) {
      const tableSnap = await tx.get(r.table(rid, input.tableNo));
      if (!tableSnap.exists || !tableSnap.data().isActive) {
        fail('failed-precondition', 'This table is not accepting orders. Please ask the staff.');
      }
      table = tableSnap.data();
      if (settings.enableTableTab) {
        if (table.currentSessionId) {
          const snap = await tx.get(r.session(table.currentSessionId));
          if (snap.exists && snap.data().status !== 'paid_closed'
              && snap.data().restaurantId === rid) {
            session = snap.data();
            sessionRef = r.session(table.currentSessionId);
            if (session.orderIds.length) {
              sessionOrders = (await tx.getAll(...session.orderIds.map((id) => r.order(id))))
                .filter((s) => s.exists).map((s) => s.data());
            }
          }
        }
        sessionRef = sessionRef || newSessionRef;
      }
    }

    // Stock check across all lines (the same dish may appear twice).
    const wanted = new Map();
    for (const line of input.items) wanted.set(line.itemId, (wanted.get(line.itemId) || 0) + line.qty);
    const unavailable = [];
    for (const [itemId, qty] of wanted) {
      const item = menu.get(itemId);
      const batch = item?.availabilityMode === 'daily_batch';
      const left = batch ? Number(item.remainingQty || 0) : null;
      if (!item || !item.isVisible || !item.isAvailable || (batch && left < qty)) {
        unavailable.push({
          itemId,
          name: item?.name || 'A removed dish',
          requested: qty,
          available: item && item.isVisible && item.isAvailable ? left : 0,
        });
      }
    }
    if (unavailable.length) {
      fail('failed-precondition', 'Some dishes are no longer available.',
        { reason: 'OUT_OF_STOCK', items: unavailable });
    }

    const lines = input.items.map((line) => priceLine(line, menu.get(line.itemId)));
    const totals = computeTotals(lines, settings.taxPercent, settings.serviceChargePercent);
    const now = ctx.now();
    const today = businessDay(now);
    const token = (config.counterDate === today ? restaurant.activeOrderCounter || 0 : 0) + 1;
    const auto = settings.orderApprovalMode === 'auto';
    const status = auto ? 'accepted' : 'new';
    const roundNumber = (session?.orderIds.length || 0) + 1;
    const wait = estimateWait(input.items.map((l) => menu.get(l.itemId).prepTimeMinutes), restaurant);

    const order = {
      restaurantId: rid,
      restaurantSlug: restaurant.slug,
      sessionId: sessionRef ? sessionRef.id : null,
      trackingCode: randomCode(18),
      tokenNumber: `#${token}`,
      roundNumber,
      idempotencyKey: input.idempotencyKey,
      orderType: input.orderType,
      tableNo: dineIn ? input.tableNo : null,
      customerName: input.customerName,
      customerPhone: input.customerPhone,
      items: lines,
      ...totals,
      taxPercent: Number(settings.taxPercent || 0),
      serviceChargePercent: Number(settings.serviceChargePercent || 0),
      estimatedWaitMinutes: wait,
      ...initialPayment(),
      status,
      acknowledged: false,
      statusHistory: [{ status, at: now, by: auto ? 'system' : 'customer' }],
      rejectionReason: '',
      createdAt: now,
      updatedAt: now,
    };

    for (const [itemId, qty] of wanted) {
      const item = menu.get(itemId);
      if (item.availabilityMode !== 'daily_batch') continue;
      const left = item.remainingQty - qty;
      tx.update(r.item(rid, itemId), left > 0 ? { remainingQty: left } : {
        remainingQty: 0, isAvailable: false, autoSoldOut: true, unavailableReason: 'Sold out today',
      });
    }
    tx.update(r.restaurant(rid), { activeOrderCounter: token, updatedAt: now });
    tx.update(r.config(rid), { counterDate: today });

    let sessionCode = null;
    let runningTotal = null;
    if (sessionRef) {
      sessionCode = session?.sessionCode || randomCode(6);
      runningTotal = sessionTotal([...sessionOrders, order]);
      tx.set(sessionRef, {
        restaurantId: rid,
        tableNo: input.tableNo,
        sessionCode,
        status: 'open',
        orderIds: [...(session?.orderIds || []), orderRef.id],
        runningTotal,
        openedAt: session?.openedAt || now,
        closedAt: null,
      });
    }
    if (dineIn) {
      tx.update(r.table(rid, input.tableNo), {
        status: 'occupied', currentSessionId: sessionRef ? sessionRef.id : null,
      });
    }

    tx.set(orderRef, order);
    const result = {
      orderId: orderRef.id,
      trackingCode: order.trackingCode,
      tokenNumber: order.tokenNumber,
      total: order.total,
      estimatedWaitMinutes: wait,
      sessionCode,
      runningTotal,
    };
    tx.set(idemRef, { result, createdAt: now });
    return { result, order };
  });

  if (outcome.order) {
    const o = outcome.order;
    const where = o.orderType === 'dine_in' ? `Table ${o.tableNo}` : 'Takeaway';
    await ctx.notify(rid, {
      title: `New order ${o.tokenNumber} · ${where}`,
      body: o.items.map((i) => `${i.qty}× ${i.name}`).join(', ').slice(0, 180),
      data: { type: 'new_order', orderId: outcome.result.orderId },
    });
  }
  return outcome.result;
}

module.exports = { placeOrder };
