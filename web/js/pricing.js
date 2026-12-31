// Preview totals only. The server recalculates everything when the order is placed.
const paise = (v) => Math.round(Number(v || 0) * 100);

export function unitPrice(item, portionId, addonIds = []) {
  const portion = (item.portions || []).find((p) => p.id === portionId);
  const addons = (item.addons || []).filter((a) => addonIds.includes(a.id));
  return (paise(item.price) + paise(portion?.priceDelta) + addons.reduce((s, a) => s + paise(a.price), 0)) / 100;
}

export function bill(lines, settings = {}) {
  const subtotal = lines.reduce((s, l) => s + paise(l.unit) * l.qty, 0);
  const tax = Math.round((subtotal * Number(settings.taxPercent || 0)) / 100);
  const service = Math.round((subtotal * Number(settings.serviceChargePercent || 0)) / 100);
  return { subtotal: subtotal / 100, tax: tax / 100, service: service / 100, total: (subtotal + tax + service) / 100 };
}

export function estimateWait(items, restaurant) {
  const longest = Math.max(0, ...items.map((i) => Number(i.prepTimeMinutes) || 0));
  return (longest || restaurant.defaultPrepMinutes || 15) + (restaurant.kitchenStatus === 'busy' ? 10 : 0);
}

export const isSoldOut = (item) => !item.isAvailable
  || (item.availabilityMode === 'daily_batch' && !(item.remainingQty > 0));

export const maxQty = (item) => {
  if (isSoldOut(item)) return 0;
  return item.availabilityMode === 'daily_batch' ? Math.min(20, item.remainingQty) : 20;
};

export const acceptsOrders = (restaurant) => Boolean(restaurant?.isOpen) && restaurant.kitchenStatus !== 'paused';
