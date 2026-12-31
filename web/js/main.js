import { parseRoute } from './router.js';
import { closeSheet, fill, message } from './dom.js';
import { menuPage } from './menu-page.js';
import { trackPage } from './track-page.js';

const root = document.getElementById('app');
let dispose = null;

function render() {
  dispose?.();
  dispose = null;
  closeSheet();
  scrollTo(0, 0);
  const route = parseRoute();
  if (route.name === 'menu') dispose = menuPage(root, route);
  else if (route.name === 'track') dispose = trackPage(root, route);
  else {
    fill(root, message(route.name === 'invalid' ? 'This link is not valid' : 'Scan to see the menu',
      'Point your phone camera at the QR code on your table or at the counter.'));
  }
}

addEventListener('popstate', render);
render();
