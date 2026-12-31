// Small pieces of dish markup shared by the list and the detail sheet.
import { el } from './dom.js';

const DIET = { veg: 'Veg', non_veg: 'Non-Veg', egg: 'Egg' };

export const dietBadge = (item) => el('span', { class: `diet diet-${item.dietType}` }, DIET[item.dietType] || 'Veg');

export const soldOutText = (item) => [
  item.unavailableReason || 'Sold out',
  item.availableAgainAt && `Available again: ${item.availableAgainAt}`,
].filter(Boolean).join(' · ');

export function thumbnail(item) {
  const fallback = () => el('div', { class: 'thumb', 'aria-hidden': 'true' }, (item.name || '?').charAt(0).toUpperCase());
  if (!/^https?:\/\//.test(item.imageUrl || '')) return fallback();
  const img = el('img', { class: 'thumb', src: item.imageUrl, alt: '', loading: 'lazy', decoding: 'async' });
  img.addEventListener('error', () => img.replaceWith(fallback()));
  return img;
}
