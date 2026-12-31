// Dish details and customisation: portion, add-ons, quantity, cooking instructions.
import { el, fill, money, sheet, stepper, toast, errorText } from './dom.js';
import { unitPrice, isSoldOut, maxQty } from './pricing.js';
import { dietBadge, soldOutText, thumbnail } from './dish.js';
import * as api from './api.js';

const SPICE = { mild: 'Mild', medium: 'Medium spicy', spicy: 'Spicy' };

export function openItemSheet(itemId, ctx) {
  const state = {
    portionId: ctx.item(itemId)?.portions?.[0]?.id || '', addonIds: new Set(), qty: 1, note: '',
    requestNote: '', phone: '',
  };
  let shown = '';
  let footer;
  const view = sheet(ctx.item(itemId).name, () => unsubscribe());

  function drawFooter(item) {
    const room = maxQty(item) - ctx.cartQty(itemId);
    state.qty = Math.max(1, Math.min(state.qty, Math.max(room, 1)));
    const price = unitPrice(item, state.portionId, [...state.addonIds]);
    const canAdd = ctx.canOrder() && room > 0;
    fill(footer,
      el('div', { class: 'row' },
        stepper(state.qty, () => { state.qty -= 1; drawFooter(item); },
          () => { state.qty += 1; drawFooter(item); }, { canUp: state.qty < room }),
        el('button', {
          class: 'btn btn-primary grow', type: 'button', disabled: !canAdd,
          onclick: () => {
            ctx.addLine({ itemId, portionId: state.portionId, addonIds: [...state.addonIds], qty: state.qty, note: state.note.trim() });
            view.close();
            toast(`${item.name} added`);
          },
        }, `Add · ${money(price * state.qty)}`)),
      !ctx.canOrder() && el('p', { class: 'muted small' }, 'Ordering is not available right now.'),
      ctx.canOrder() && room <= 0 && el('p', { class: 'warn' }, 'All remaining plates are already in your cart.'));
  }

  function soldOutBlock(item) {
    const done = ctx.requested.has(itemId);
    return el('div', { class: 'stack' },
      el('p', { class: 'danger' }, soldOutText(item)),
      el('label', { class: 'field' }, el('span', {}, 'Note for the kitchen (optional)'),
        el('input', { class: 'input', maxlength: 200, value: state.requestNote, oninput: (e) => { state.requestNote = e.target.value; } })),
      el('label', { class: 'field' }, el('span', {}, 'Phone (optional)'),
        el('input', { class: 'input', inputmode: 'numeric', maxlength: 10, value: state.phone, oninput: (e) => { state.phone = e.target.value; } })),
      el('button', {
        class: 'btn btn-block', type: 'button', disabled: done,
        onclick: async (e) => {
          const button = e.currentTarget;
          button.disabled = true;
          try {
            await api.recordDishRequest({ restaurantSlug: ctx.slug, itemId, note: state.requestNote, phone: state.phone });
            ctx.requested.add(itemId);
            button.textContent = 'Kitchen notified ✓';
            ctx.refresh();
          } catch (err) {
            button.disabled = false;
            toast(errorText(err));
          }
        },
      }, done ? 'Kitchen notified ✓' : 'Want this? Notify kitchen'),
      el('button', { class: 'btn btn-primary btn-block', type: 'button', disabled: true }, 'Sold out'));
  }

  function draw() {
    const item = ctx.item(itemId);
    if (!item) { view.close(); return; }
    // Rebuild only when the dish itself (or ordering) changed, so typing is not interrupted.
    const signature = JSON.stringify([item, ctx.canOrder()]);
    if (signature === shown) { if (footer && !isSoldOut(item)) drawFooter(item); return; }
    shown = signature;

    const portions = item.portions || [];
    if (portions.length && !portions.some((p) => p.id === state.portionId)) state.portionId = portions[0].id;

    const facts = [
      SPICE[item.spiceLevel],
      item.prepTimeMinutes && `${item.prepTimeMinutes} min`,
      item.servingInfo,
    ].filter(Boolean).join(' · ');

    footer = el('div', { class: 'stack' });
    fill(view.body,
      item.imageUrl && el('p', { class: 'row' }, thumbnail(item)),
      el('div', { class: 'stack' },
        el('div', { class: 'row wrap' }, dietBadge(item), (item.tags || []).map((t) => el('span', { class: 'tag' }, t))),
        item.description && el('p', {}, item.description),
        el('p', { class: 'muted small' }, facts),
        el('p', { class: 'price' }, money(item.price))),
      isSoldOut(item) ? soldOutBlock(item) : el('div', {},
        portions.length > 0 && el('fieldset', {}, el('legend', {}, 'Portion (required)'),
          portions.map((p) => el('label', { class: 'choice' },
            el('input', {
              type: 'radio', name: 'portion', checked: state.portionId === p.id,
              onchange: () => { state.portionId = p.id; drawFooter(item); },
            }),
            el('span', { class: 'grow' }, p.label),
            el('span', {}, money(unitPrice(item, p.id)))))),
        (item.addons || []).length > 0 && el('fieldset', {}, el('legend', {}, 'Add-ons'),
          item.addons.map((a) => el('label', { class: 'choice' },
            el('input', {
              type: 'checkbox', checked: state.addonIds.has(a.id),
              onchange: (e) => { e.target.checked ? state.addonIds.add(a.id) : state.addonIds.delete(a.id); drawFooter(item); },
            }),
            el('span', { class: 'grow' }, a.label),
            el('span', {}, `+ ${money(a.price)}`)))),
        el('label', { class: 'field' }, el('span', {}, 'Cooking instructions'),
          el('textarea', { class: 'input', maxlength: 200, rows: 2, placeholder: 'Less spicy, no onion/garlic…', oninput: (e) => { state.note = e.target.value; } }, state.note)),
        footer));
    if (!isSoldOut(item)) drawFooter(item);
  }

  const unsubscribe = ctx.subscribe(draw);
  draw();
}
