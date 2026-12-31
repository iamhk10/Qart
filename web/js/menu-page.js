// The live menu: header, filters, dish list and sticky cart bar.
import { el, fill, money, message, stepper, toast, errorText } from './dom.js';
import { unitPrice, isSoldOut, maxQty, acceptsOrders } from './pricing.js';
import { loadCart, saveCart, activeOrders, forgetOrder } from './store.js';
import { dietBadge, soldOutText, thumbnail } from './dish.js';
import { openItemSheet } from './item-sheet.js';
import { openCartSheet } from './cart-sheet.js';
import { serviceButtons } from './service.js';
import { navigate } from './router.js';
import * as api from './api.js';

const AVAILABILITY = [['all', 'All'], ['available', 'Available'], ['soldout', 'Sold Out']];
const DIETS = [['veg', 'Veg'], ['non_veg', 'Non-Veg'], ['egg', 'Egg']];
const slugify = (s) => s.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');

export function menuPage(root, route) {
  const { slug, tableNo } = route;
  let restaurant;
  let items = null;
  let table = null;
  let tableChecked = !tableNo;
  let failed = null;
  let disposed = false;
  let mode = route.mode;
  let cart = loadCart(slug);
  const filters = { availability: 'all', diet: null, category: route.category, search: '' };
  const listeners = new Set();
  const stops = [];
  const requested = new Set();
  let shell = null;

  const item = (id) => items?.find((i) => i.id === id);
  const canOrder = () => acceptsOrders(restaurant) && modes().length > 0;
  const modes = () => {
    const s = restaurant?.settings || {};
    return [s.allowDineIn && table && 'dine_in', s.allowTakeaway && 'takeaway'].filter(Boolean);
  };
  const currentMode = () => (modes().includes(mode) ? mode : modes()[0] || null);
  const cartQty = (id) => cart.filter((l) => l.itemId === id).reduce((s, l) => s + l.qty, 0);

  /** Cart lines joined with the live menu, so price and stock changes show immediately. */
  function cartLines() {
    const used = new Map();
    return cart.map((line) => {
      const dish = item(line.itemId);
      if (!dish) return { ...line, name: 'Removed dish', addonLabels: [], unit: 0, problem: 'No longer on the menu. Remove it.', canAddMore: false };
      const portion = (dish.portions || []).find((p) => p.id === line.portionId);
      const addons = (dish.addons || []).filter((a) => line.addonIds.includes(a.id));
      const total = (used.get(dish.id) || 0) + line.qty;
      used.set(dish.id, total);
      let problem = '';
      if (isSoldOut(dish)) problem = `${soldOutText(dish)}. Remove it.`;
      else if (total > maxQty(dish)) problem = `Only ${maxQty(dish)} left.`;
      else if (((dish.portions || []).length && !portion) || addons.length !== line.addonIds.length) problem = 'Options changed. Remove and add again.';
      return {
        ...line, item: dish, name: dish.name, portionLabel: portion?.label || '',
        addonLabels: addons.map((a) => a.label), unit: unitPrice(dish, line.portionId, line.addonIds),
        problem, canAddMore: !problem && cartQty(dish.id) < maxQty(dish),
      };
    });
  }

  function setCart(next) {
    cart = next;
    saveCart(slug, cart);
    update();
  }

  const keyOf = (l) => JSON.stringify([l.itemId, l.portionId || '', [...l.addonIds].sort(), l.note || '']);
  function addLine(line) {
    const key = keyOf(line);
    const found = cart.find((l) => l.key === key);
    setCart(found
      ? cart.map((l) => (l.key === key ? { ...l, qty: l.qty + line.qty } : l))
      : [...cart, { ...line, key }]);
  }
  const changeLine = (key, delta) => setCart(cart
    .map((l) => (l.key === key ? { ...l, qty: l.qty + delta } : l))
    .filter((l) => l.qty > 0));

  const ctx = {
    slug, tableNo, item, cartQty, cartLines, addLine, changeLine, canOrder, modes, requested,
    restaurant: () => restaurant,
    mode: currentMode,
    setMode: (m) => { mode = m; update(); },
    tableLabel: () => table?.label || `Table ${tableNo}`,
    subscribe: (fn) => { listeners.add(fn); return () => listeners.delete(fn); },
    refresh: () => update(),
  };

  function dishCard(dish) {
    const sold = isSoldOut(dish);
    const qty = cartQty(dish.id);
    const customisable = (dish.portions || []).length > 0 || (dish.addons || []).length > 0;
    const open = () => openItemSheet(dish.id, ctx);
    const plusOne = () => (customisable ? open() : addLine({ itemId: dish.id, portionId: '', addonIds: [], qty: 1, note: '' }));
    const minusOne = () => {
      const last = [...cart].reverse().find((l) => l.itemId === dish.id);
      if (last) changeLine(last.key, -1);
    };

    let action;
    if (sold) action = el('button', { class: 'btn', type: 'button', disabled: true }, 'Add');
    else if (qty > 0) action = stepper(qty, minusOne, plusOne, { canUp: canOrder() && qty < maxQty(dish), label: dish.name });
    else action = el('button', { class: 'btn btn-primary', type: 'button', disabled: !canOrder(), onclick: plusOne }, 'Add');

    return el('article', { class: `card ${sold ? 'soldout' : ''}`, 'data-item': dish.id },
      el('div', { class: 'card-info' },
        el('div', { class: 'row wrap' }, dietBadge(dish), dish.isRecommended && el('span', { class: 'tag' }, 'Recommended')),
        el('button', { class: 'card-open', type: 'button', onclick: open }, el('h3', {}, dish.name)),
        el('div', { class: 'row wrap' },
          el('span', { class: 'price' }, money(dish.price)),
          dish.prepTimeMinutes ? el('span', { class: 'muted small' }, `${dish.prepTimeMinutes} min`) : null),
        dish.description && el('p', { class: 'muted small clamp' }, dish.description),
        (dish.tags || []).length > 0 && el('div', { class: 'row wrap' }, dish.tags.map((t) => el('span', { class: 'tag' }, t))),
        !sold && dish.availabilityMode === 'daily_batch' && el('p', { class: 'warn' }, `Only ${dish.remainingQty} left`),
        sold && el('p', { class: 'danger' }, soldOutText(dish)),
        sold && el('div', { class: 'notify' }, el('button', {
          class: 'btn small', type: 'button', disabled: requested.has(dish.id),
          onclick: async (e) => {
            const button = e.currentTarget;
            button.disabled = true;
            try {
              await api.recordDishRequest({ restaurantSlug: slug, itemId: dish.id });
              requested.add(dish.id);
              button.textContent = 'Kitchen notified ✓';
            } catch (err) {
              button.disabled = false;
              toast(errorText(err));
            }
          },
        }, requested.has(dish.id) ? 'Kitchen notified ✓' : 'Want this? Notify kitchen'))),
      el('div', { class: 'card-side' }, thumbnail(dish), action));
  }

  function buildShell() {
    const header = el('header', { class: 'header' });
    const notices = el('div');
    const extras = el('div');
    const search = el('input', {
      class: 'input', type: 'search', placeholder: 'Search dishes', 'aria-label': 'Search dishes',
      oninput: (e) => { filters.search = e.target.value.trim().toLowerCase(); drawList(); },
    });
    const chips = el('div', { class: 'scroller' });
    const tabs = el('div', { class: 'scroller', role: 'group', 'aria-label': 'Categories' });
    const list = el('div');
    const bar = el('div', { class: 'bottom-bar' });
    fill(root, header, notices, extras, el('div', { class: 'toolbar' }, search, chips, tabs), list, bar);
    return { header, notices, extras, chips, tabs, list, bar };
  }

  const chip = (label, pressed, onclick) =>
    el('button', { class: 'chip', type: 'button', 'aria-pressed': String(pressed), onclick }, label);

  const categories = () => [...new Set(items.map((i) => i.category))].sort((a, b) => a.localeCompare(b));

  function drawList() {
    const cats = categories();
    const wanted = cats.find((c) => slugify(c) === filters.category) || null;
    fill(shell.chips,
      AVAILABILITY.map(([v, l]) => chip(l, filters.availability === v, () => { filters.availability = v; drawList(); })),
      DIETS.map(([v, l]) => chip(l, filters.diet === v, () => { filters.diet = filters.diet === v ? null : v; drawList(); })));
    fill(shell.tabs,
      chip('All categories', !wanted, () => { filters.category = null; drawList(); }),
      cats.map((c) => chip(c, wanted === c, () => { filters.category = slugify(c); drawList(); })));

    const shown = items.filter((i) => (!wanted || i.category === wanted)
      && (filters.availability === 'all' || (filters.availability === 'soldout') === isSoldOut(i))
      && (!filters.diet || i.dietType === filters.diet)
      && (!filters.search || `${i.name} ${i.description} ${(i.tags || []).join(' ')}`.toLowerCase().includes(filters.search)));

    fill(shell.list, shown.length
      ? cats.map((c) => {
        const group = shown.filter((i) => i.category === c)
          .sort((a, b) => Number(b.isRecommended) - Number(a.isRecommended) || a.name.localeCompare(b.name));
        return group.length ? [el('h2', { class: 'section-title' }, c), group.map(dishCard)] : null;
      })
      : message(items.length ? 'No dishes match' : 'The menu is empty', items.length ? 'Try another filter or search.' : 'Please ask the staff.'));
  }

  function drawChrome() {
    const open = acceptsOrders(restaurant);
    const [cls, label] = !open ? ['closed', 'Closed']
      : restaurant.kitchenStatus === 'busy' ? ['busy', 'Busy'] : ['open', 'Open'];
    const chosen = currentMode();
    document.title = `${restaurant.name} · Menu`;
    fill(shell.header,
      el('div', { class: 'spread' }, el('h1', {}, restaurant.name), el('span', {}, el('span', { class: `badge badge-${cls}` }, label))),
      restaurant.tagline && el('p', { class: 'muted' }, restaurant.tagline),
      el('p', { class: 'row wrap' },
        chosen && el('span', { class: 'tag' }, chosen === 'takeaway' ? 'Takeaway' : ctx.tableLabel()),
        restaurant.phone && el('a', { class: 'small muted', href: `tel:${restaurant.phone}` }, restaurant.phone)));

    fill(shell.notices,
      !open && el('p', { class: 'notice notice-error' }, 'Ordering is paused. You can still browse the menu.'),
      open && restaurant.kitchenStatus === 'busy' && el('p', { class: 'notice' }, 'The kitchen is busy; orders may take longer.'),
      (route.badTable || (tableNo && tableChecked && !table)) && el('p', { class: 'notice notice-error' }, 'This table QR is not active. Please ask the staff.'),
      open && !chosen && el('p', { class: 'notice' }, 'To order, scan the QR code on your table.'));
  }

  function drawExtras() {
    const latest = activeOrders(slug).at(-1);
    const service = table && restaurant.isOpen && restaurant.settings?.enableCallWaiter;
    // Kept as is while unchanged, so a button does not re-enable on every menu update.
    const signature = JSON.stringify([latest?.trackingCode, Boolean(service)]);
    if (shell.extras.dataset.signature === signature) return;
    shell.extras.dataset.signature = signature;
    fill(shell.extras, (latest || service) && el('div', { class: 'panel stack' },
      latest && el('button', { class: 'btn btn-primary', type: 'button', onclick: () => navigate(`/o/${latest.trackingCode}`) },
        `View Active Order (${latest.tokenNumber})`),
      service && serviceButtons(slug, tableNo)));
  }

  function drawBar() {
    const lines = cartLines();
    const count = lines.reduce((s, l) => s + l.qty, 0);
    const total = lines.reduce((s, l) => s + l.unit * l.qty, 0);
    fill(shell.bar, count > 0 && el('button', { class: 'btn btn-primary btn-block', type: 'button', onclick: () => openCartSheet(ctx) },
      el('span', {}, `${count} item${count > 1 ? 's' : ''} · ${money(total)}`), el('span', {}, 'View cart →')));
    shell.bar.hidden = count === 0;
  }

  function update() {
    if (disposed) return;
    if (failed) {
      fill(root, message('Could not load the menu', failed,
        el('button', { class: 'btn', type: 'button', onclick: () => location.reload() }, 'Try again')));
      shell = null;
      return;
    }
    if (restaurant === null) {
      fill(root, message('Restaurant not found', 'Check the link or scan the QR code again.'));
      shell = null;
      return;
    }
    if (!restaurant || !items || !tableChecked) return;
    shell ||= buildShell();
    drawChrome();
    drawExtras();
    drawList();
    drawBar();
    listeners.forEach((fn) => fn());
  }

  const onError = (err) => { failed = errorText(err); update(); };
  const keep = (stop) => { if (disposed) stop(); else stops.push(stop); };

  fill(root, el('div', { class: 'center' }, 'Loading menu…'));
  api.watchRestaurant(slug, (data) => { restaurant = data; update(); }, onError).then(keep, onError);
  api.watchMenu(slug, (data) => { items = data; update(); }, onError).then(keep, onError);
  if (tableNo) {
    api.getTable(slug, tableNo).then((data) => { table = data; tableChecked = true; update(); }, onError);
  }

  // Drop finished orders from the shortcut.
  for (const saved of activeOrders(slug)) {
    api.getOrderByTrackingCode(saved.trackingCode).then(({ order, session }) => {
      const over = ['served_completed', 'rejected', 'cancelled'].includes(order.status)
        && (!session || session.status === 'paid_closed');
      if (over) { forgetOrder(slug, saved.trackingCode); update(); }
    }, (err) => {
      if (String(err.code).endsWith('not-found')) { forgetOrder(slug, saved.trackingCode); update(); }
    });
  }

  return () => {
    disposed = true;
    stops.forEach((stop) => stop());
    listeners.clear();
  };
}
