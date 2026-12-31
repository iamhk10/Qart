// /o/:trackingCode — live status, bill and table actions.
import { el, fill, money, message, errorText } from './dom.js';
import { serviceButtons } from './service.js';
import { menuUrl, navigate } from './router.js';
import { forgetOrder } from './store.js';
import * as api from './api.js';

const STEPS = [['new', 'Order Placed'], ['accepted', 'Accepted'], ['preparing', 'Preparing'], ['ready', 'Ready'], ['served_completed', 'Served']];
const LABELS = { ...Object.fromEntries(STEPS), rejected: 'Rejected', cancelled: 'Cancelled' };
const FINAL = ['served_completed', 'rejected', 'cancelled'];

const itemRows = (items) => items.map((i) => {
  const removed = i.itemStatus !== 'active';
  return el('div', { class: 'line spread' },
    el('div', { class: 'grow' },
      el('div', { class: removed ? 'removed' : '' }, `${i.qty} × ${i.name}`),
      el('div', { class: 'muted small' }, [i.portionLabel, ...i.addonLabels].filter(Boolean).join(' · ')),
      i.cookingNote && el('div', { class: 'muted small' }, `“${i.cookingNote}”`),
      removed && el('div', { class: 'danger' }, 'Unavailable — removed from your bill')),
    el('div', { class: removed ? 'removed' : 'price' }, money(i.lineTotal)));
});

const row = (label, value, cls) => el('div', { class: `spread ${cls || ''}` }, el('span', {}, label), el('span', {}, value));

export function trackPage(root, { trackingCode }) {
  let restaurant = null;
  let data = null;
  let timer = null;
  let stopRestaurant = null;
  let disposed = false;
  let rendered = '';
  const started = Date.now();

  function draw(warning) {
    const { order, session, restaurantSlug: slug } = data;
    const signature = JSON.stringify([data, restaurant?.settings, restaurant?.isOpen, warning || '']);
    if (signature === rendered) return;
    rendered = signature;

    const stopped = order.status === 'rejected' || order.status === 'cancelled';
    const at = STEPS.findIndex(([s]) => s === order.status);
    const dineIn = order.orderType === 'dine_in';
    const settings = restaurant?.settings || {};
    const tabOpen = session && session.status !== 'paid_closed';
    const canOrderMore = dineIn && settings.enableTableTab && tabOpen;
    document.title = `Order ${order.tokenNumber}`;

    fill(root,
      el('header', { class: 'header' },
        el('div', { class: 'spread' }, el('h1', {}, `Order ${order.tokenNumber}`), el('span', {}, el('span', { class: 'badge' }, LABELS[order.status]))),
        el('p', { class: 'muted' }, [restaurant?.name, dineIn ? `Table ${order.tableNo}` : 'Takeaway', order.roundNumber > 1 && `Round ${order.roundNumber}`].filter(Boolean).join(' · '))),
      warning && el('p', { class: 'notice' }, warning),
      el('section', { class: 'panel', 'aria-live': 'polite' }, stopped
        ? el('p', { class: 'danger' }, `${LABELS[order.status]}${order.rejectionReason ? `: ${order.rejectionReason}` : ''}. Please speak to the staff.`)
        : [el('ol', { class: 'timeline' }, STEPS.map(([, label], i) =>
          el('li', { class: i < at ? 'done' : i === at ? 'current' : '' }, label))),
        at < 3 && el('p', { class: 'muted small' }, `Estimated wait about ${order.estimatedWaitMinutes} min`)]),
      el('section', { class: 'panel' },
        itemRows(order.items),
        el('div', { class: 'bill' },
          row('Subtotal', money(order.subtotal)),
          order.taxAmount > 0 && row('Tax', money(order.taxAmount)),
          order.serviceChargeAmount > 0 && row('Service charge', money(order.serviceChargeAmount)),
          row(stopped ? 'Total (not charged)' : 'Total', money(order.total), 'total'),
          el('div', { class: 'muted small' }, order.paymentStatus === 'paid' ? 'Paid' : 'Pay at the counter'))),
      session && session.rounds.length > 1 && el('section', { class: 'panel' },
        el('h2', {}, 'Table bill'),
        session.rounds.map((r) => el('details', {},
          el('summary', { class: 'line' }, `Round ${r.roundNumber} · ${r.tokenNumber} · ${LABELS[r.status]} · ${money(r.total)}`),
          itemRows(r.items))),
        el('div', { class: 'bill' }, row('Combined total', money(session.runningTotal), 'total'))),
      session?.status === 'paid_closed' && el('p', { class: 'notice' }, 'This table bill is closed. Thank you!'),
      el('div', { class: 'panel stack' },
        canOrderMore && el('button', { class: 'btn btn-primary', type: 'button', onclick: () => navigate(menuUrl(slug, { tableNo: order.tableNo })) }, 'Order More Items'),
        el('button', { class: 'btn', type: 'button', onclick: () => navigate(menuUrl(slug, dineIn ? { tableNo: order.tableNo } : { mode: 'takeaway' })) }, 'Back to menu'),
        dineIn && restaurant?.isOpen && settings.enableCallWaiter && session?.status !== 'paid_closed'
          && order.paymentStatus !== 'paid' && serviceButtons(slug, order.tableNo)));
  }

  async function poll() {
    clearTimeout(timer);
    if (disposed || document.hidden) return;
    try {
      data = await api.getOrderByTrackingCode(trackingCode);
      if (disposed) return;
      if (!stopRestaurant) {
        stopRestaurant = () => {};
        api.watchRestaurant(data.restaurantSlug, (r) => { restaurant = r; if (data) draw(); }, () => {})
          .then((stop) => { if (disposed) stop(); else stopRestaurant = stop; });
      }
      draw();
      const over = FINAL.includes(data.order.status) && (!data.session || data.session.status === 'paid_closed');
      if (over) { forgetOrder(data.restaurantSlug, trackingCode); return; }
    } catch (err) {
      if (disposed) return;
      if (String(err.code).endsWith('not-found')) {
        fill(root, message('Order not found', 'Check the link, or ask the staff.'));
        return;
      }
      if (data) draw('Connection lost. Retrying…');
      else fill(root, message('Loading your order…', errorText(err)));
    }
    // Quick at first, then gentler for a long meal.
    timer = setTimeout(poll, Date.now() - started < 10 * 60 * 1000 ? 6000 : 20000);
  }

  const onVisible = () => { if (!document.hidden) poll(); };
  document.addEventListener('visibilitychange', onVisible);
  fill(root, el('div', { class: 'center' }, 'Loading your order…'));
  poll();

  return () => {
    disposed = true;
    clearTimeout(timer);
    stopRestaurant?.();
    document.removeEventListener('visibilitychange', onVisible);
  };
}
