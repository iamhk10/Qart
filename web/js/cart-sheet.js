// Cart review and order submission.
import { el, fill, money, sheet, stepper, errorText } from './dom.js';
import { bill, estimateWait } from './pricing.js';
import { loadGuest, saveGuest, saveCart, idempotencyKey, clearIdempotencyKey, rememberOrder } from './store.js';
import { navigate } from './router.js';
import * as api from './api.js';

export function openCartSheet(ctx) {
  const guest = loadGuest();
  const form = { name: guest.name || '', phone: guest.phone || '', pin: '' };
  let sending = false;
  const view = sheet('Your order', () => unsubscribe());

  const lines = el('div');
  const summary = el('div', { class: 'bill' });
  const modeRow = el('div', { class: 'row wrap' });
  const error = el('p', { class: 'danger', role: 'alert' });
  const submit = el('button', { class: 'btn btn-primary btn-block', type: 'submit' }, 'Place order');

  const input = (label, key, attrs) => el('label', { class: 'field' }, el('span', {}, label),
    el('input', { class: 'input', value: form[key], oninput: (e) => { form[key] = e.target.value; }, ...attrs }));
  const nameField = input('Name', 'name', { maxlength: 60, autocomplete: 'name' });
  const phoneField = input('10-digit phone', 'phone', { type: 'tel', inputmode: 'numeric', maxlength: 10, autocomplete: 'tel-national' });
  const pinField = input('Table / Restaurant PIN (ask the staff)', 'pin', { inputmode: 'numeric', maxlength: 4, autocomplete: 'off' });

  function draw() {
    const restaurant = ctx.restaurant();
    const settings = restaurant.settings || {};
    const cart = ctx.cartLines();
    const mode = ctx.mode();
    const takeaway = mode === 'takeaway';

    fill(lines, cart.map((line) => el('div', { class: 'line' },
      el('div', { class: 'spread' },
        el('div', { class: 'grow' },
          el('div', {}, line.name),
          el('div', { class: 'muted small' }, [line.portionLabel, ...line.addonLabels].filter(Boolean).join(' · ')),
          line.note && el('div', { class: 'muted small' }, `“${line.note}”`),
          line.problem && el('div', { class: 'danger' }, line.problem)),
        el('div', { class: 'price' }, money(line.unit * line.qty))),
      el('div', { class: 'row' },
        stepper(line.qty, () => ctx.changeLine(line.key, -1), () => ctx.changeLine(line.key, 1), { canUp: line.canAddMore, label: line.name }),
        el('button', { class: 'btn-link btn small', type: 'button', onclick: () => ctx.changeLine(line.key, -line.qty) }, 'Remove')))),
    !cart.length && el('p', { class: 'muted' }, 'Your cart is empty.'));

    fill(modeRow, ctx.modes().map((m) => el('button', {
      class: 'chip', type: 'button', 'aria-pressed': String(m === mode), onclick: () => ctx.setMode(m),
    }, m === 'takeaway' ? 'Takeaway' : `Dine-In (${ctx.tableLabel()})`)));

    nameField.firstChild.textContent = takeaway ? 'Name' : 'Name (optional)';
    phoneField.firstChild.textContent = takeaway ? '10-digit phone' : '10-digit phone (optional)';
    pinField.hidden = !settings.requireTablePin;

    const totals = bill(cart, settings);
    const row = (label, value, cls) => el('div', { class: `spread ${cls || ''}` }, el('span', {}, label), el('span', {}, value));
    fill(summary,
      row('Subtotal', money(totals.subtotal)),
      totals.tax > 0 && row(`Tax (${settings.taxPercent}%)`, money(totals.tax)),
      totals.service > 0 && row(`Service charge (${settings.serviceChargePercent}%)`, money(totals.service)),
      row('Total', money(totals.total), 'total'),
      cart.length > 0 && el('div', { class: 'muted small' },
        `Estimated wait about ${estimateWait(cart.map((l) => l.item).filter(Boolean), restaurant)} min · Pay at counter`));

    const blocked = !mode ? 'Scan the QR code on your table to order.'
      : !ctx.canOrder() ? 'The restaurant is not taking orders right now.'
        : cart.some((l) => l.problem) ? 'Fix the dishes marked above to continue.' : '';
    submit.disabled = sending || !cart.length || Boolean(blocked);
    submit.textContent = sending ? 'Sending…' : 'Place order';
    if (blocked) error.textContent = blocked;
    else if (error.dataset.blocked) error.textContent = '';
    error.dataset.blocked = blocked;
  }

  async function send(event) {
    event.preventDefault();
    if (sending) return;
    const takeaway = ctx.mode() === 'takeaway';
    const name = form.name.trim();
    const phone = form.phone.trim();
    const settings = ctx.restaurant().settings || {};
    const problem = takeaway && !name ? 'Please enter your name.'
      : (takeaway || phone) && !/^[6-9]\d{9}$/.test(phone) ? 'Enter a valid 10-digit mobile number.'
        : settings.requireTablePin && !/^\d{4}$/.test(form.pin) ? 'Enter the 4-digit PIN.' : '';
    error.textContent = problem;
    if (problem) return;

    const payload = {
      restaurantSlug: ctx.slug,
      orderType: ctx.mode(),
      tableNo: takeaway ? null : ctx.tableNo,
      customerName: name,
      customerPhone: phone,
      tablePin: form.pin,
      items: ctx.cartLines().map((l) => ({
        itemId: l.itemId, portionId: l.portionId, addonIds: l.addonIds, qty: l.qty, cookingNote: l.note,
      })),
    };
    payload.idempotencyKey = idempotencyKey(ctx.slug, payload);
    saveGuest({ name, phone });
    sending = true;
    draw();
    try {
      const result = await api.placeOrder(payload);
      rememberOrder(ctx.slug, {
        trackingCode: result.trackingCode, tokenNumber: result.tokenNumber,
        tableSessionCode: result.sessionCode, tableNo: payload.tableNo,
      });
      saveCart(ctx.slug, []);
      clearIdempotencyKey(ctx.slug);
      view.close();
      navigate(`/o/${result.trackingCode}`);
    } catch (err) {
      sending = false;
      draw();
      const details = err.details || {};
      if (details.reason === 'OUT_OF_STOCK') {
        error.textContent = `Out of stock: ${details.items.map((i) => (i.available ? `${i.name} (only ${i.available} left)` : i.name)).join(', ')}.`;
      } else {
        const unsure = ['functions/unavailable', 'functions/deadline-exceeded', 'functions/internal'].includes(err.code);
        error.textContent = errorText(err) + (unsure ? ' Tap Place order again; it will not be placed twice.' : '');
      }
    }
  }

  view.body.append(el('form', { onsubmit: send, novalidate: true },
    lines, el('div', { class: 'field' }, modeRow), nameField, phoneField, pinField, summary, error, submit));
  const unsubscribe = ctx.subscribe(draw);
  draw();
}
