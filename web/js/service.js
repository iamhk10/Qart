// "Call waiter", "Water" and "Request bill" buttons, shared by the menu and tracking pages.
import * as api from './api.js';
import { el, toast, errorText } from './dom.js';

const ACTIONS = [
  ['call_waiter', 'Call Waiter', 'A waiter has been called.'],
  ['water', 'Ask for Water', 'Water request sent.'],
  ['request_bill', 'Request Bill', 'Bill requested.'],
];

export function serviceButtons(slug, tableNo) {
  return el('div', { class: 'service' }, ACTIONS.map(([type, label, done]) =>
    el('button', {
      class: 'btn', type: 'button',
      onclick: async (e) => {
        const button = e.currentTarget;
        button.disabled = true;
        try {
          const res = await api.createServiceRequest({ restaurantSlug: slug, tableNo, type });
          toast(res.alreadyOpen ? 'The staff already has this request.' : done);
        } catch (err) {
          toast(errorText(err));
        }
        setTimeout(() => { button.disabled = false; }, 5000);
      },
    }, label)));
}
