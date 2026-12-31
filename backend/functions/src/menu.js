'use strict';
const { fail, bad, str, PATTERNS, refs, requireOwner } = require('./lib');

async function ownedItem(ctx, data) {
  const rid = await requireOwner(ctx, data?.restaurantId);
  const itemId = str(data.itemId, 'itemId', { required: true, pattern: PATTERNS.id });
  return refs(ctx.db).item(rid, itemId);
}

async function toggleDishAvailability(ctx, data) {
  const ref = await ownedItem(ctx, data);
  if (typeof data.isAvailable !== 'boolean') bad('isAvailable must be true or false.');
  const reason = str(data.unavailableReason, 'Reason', { max: 80 });
  const again = str(data.availableAgainAt, 'Available again', { max: 60 });

  await ctx.db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) fail('not-found', 'Dish not found.');
    const item = snap.data();
    if (data.isAvailable && item.availabilityMode === 'daily_batch' && !(item.remainingQty > 0)) {
      fail('failed-precondition', 'Add plates remaining first.', { reason: 'NO_PLATES' });
    }
    tx.update(ref, {
      isAvailable: data.isAvailable,
      autoSoldOut: false,
      unavailableReason: data.isAvailable ? '' : reason || item.unavailableReason || 'Sold out today',
      availableAgainAt: data.isAvailable ? '' : again || item.availableAgainAt || '',
    });
  });
  return { ok: true };
}

async function adjustBatchQty(ctx, data) {
  const ref = await ownedItem(ctx, data);
  const hasSet = data.setTo !== undefined && data.setTo !== null;
  const value = Number(hasSet ? data.setTo : data.delta);
  if (!Number.isInteger(value) || Math.abs(value) > 1000) bad('Quantity must be a whole number.');

  return ctx.db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) fail('not-found', 'Dish not found.');
    const item = snap.data();
    if (item.availabilityMode !== 'daily_batch') fail('failed-precondition', 'This dish has no plate count.');
    const before = Number(item.remainingQty || 0);
    const qty = Math.max(0, hasSet ? value : before + value);
    const patch = { remainingQty: qty };
    if (qty === 0 && item.isAvailable) {
      Object.assign(patch, { isAvailable: false, autoSoldOut: true, unavailableReason: 'Sold out today' });
    } else if (qty > 0 && (item.autoSoldOut || before === 0)) {
      Object.assign(patch, { isAvailable: true, autoSoldOut: false, unavailableReason: '', availableAgainAt: '' });
    }
    tx.update(ref, patch);
    return { ok: true, remainingQty: qty };
  });
}

module.exports = { toggleDishAvailability, adjustBatchQty };
