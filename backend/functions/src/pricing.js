'use strict';
const { paise, rupees } = require('./lib');

const BILLABLE_EXCLUDED = new Set(['rejected', 'cancelled']);

/** Totals for the active lines of an order. Tax and service charge apply to the subtotal. */
function computeTotals(items, taxPercent = 0, serviceChargePercent = 0) {
  const subtotal = items
    .filter((i) => i.itemStatus === 'active')
    .reduce((sum, i) => sum + paise(i.lineTotal), 0);
  const tax = Math.round((subtotal * Number(taxPercent || 0)) / 100);
  const service = Math.round((subtotal * Number(serviceChargePercent || 0)) / 100);
  return {
    subtotal: rupees(subtotal),
    taxAmount: rupees(tax),
    serviceChargeAmount: rupees(service),
    total: rupees(subtotal + tax + service),
  };
}

const sessionTotal = (orders) => rupees(
  orders.filter((o) => !BILLABLE_EXCLUDED.has(o.status)).reduce((s, o) => s + paise(o.total), 0),
);

function estimateWait(prepTimes, restaurant) {
  const longest = Math.max(0, ...prepTimes.map(Number).filter((n) => n > 0));
  const base = longest || Number(restaurant.defaultPrepMinutes) || 15;
  return base + (restaurant.kitchenStatus === 'busy' ? 10 : 0);
}

module.exports = { computeTotals, sessionTotal, estimateWait, BILLABLE_EXCLUDED };
