// Tiny DOM helpers. Data only ever reaches the page as text, never as HTML.
export function el(tag, attrs = {}, ...children) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(attrs || {})) {
    if (value === undefined || value === null || value === false) continue;
    if (key.startsWith('on')) node.addEventListener(key.slice(2), value);
    else if (key === 'class') node.className = value;
    else if (['value', 'checked', 'disabled', 'hidden'].includes(key)) node[key] = value;
    else node.setAttribute(key, value === true ? '' : value);
  }
  node.append(...children.flat(Infinity).filter((c) => c !== null && c !== undefined && c !== false));
  return node;
}

export const fill = (node, ...children) => {
  node.replaceChildren(...children.flat(Infinity).filter(Boolean));
  return node;
};

export const money = (value) => new Intl.NumberFormat('en-IN', {
  style: 'currency', currency: 'INR',
  minimumFractionDigits: Number.isInteger(value) ? 0 : 2, maximumFractionDigits: 2,
}).format(value || 0);

let toastTimer;
export function toast(message) {
  document.querySelector('.toast')?.remove();
  const node = el('div', { class: 'toast', role: 'status' }, message);
  document.body.append(node);
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => node.remove(), 4000);
}

let openSheet = null;

/** Bottom sheet. Returns { body, close }. Only one is open at a time. */
export function sheet(title, onClose) {
  openSheet?.close();
  document.querySelector('.toast')?.remove();
  const opener = document.activeElement;
  const body = el('div');
  const close = () => {
    backdrop.remove();
    document.removeEventListener('keydown', onKey);
    document.body.style.overflow = '';
    openSheet = null;
    opener?.focus?.();
    onClose?.();
  };
  const onKey = (e) => { if (e.key === 'Escape') close(); };
  const panel = el('div', { class: 'sheet', role: 'dialog', 'aria-modal': 'true', 'aria-label': title, tabindex: '-1' },
    el('div', { class: 'sheet-head' }, el('h2', {}, title),
      el('button', { class: 'btn', type: 'button', onclick: close, 'aria-label': 'Close' }, '✕')),
    body);
  const backdrop = el('div', { class: 'sheet-backdrop', onclick: (e) => { if (e.target === backdrop) close(); } }, panel);
  document.addEventListener('keydown', onKey);
  document.body.style.overflow = 'hidden';
  document.body.append(backdrop);
  panel.focus();
  openSheet = { body, close };
  return openSheet;
}

export const closeSheet = () => openSheet?.close();

export function stepper(qty, onDown, onUp, { canUp = true, label = 'quantity' } = {}) {
  return el('div', { class: 'stepper' },
    el('button', { type: 'button', onclick: onDown, 'aria-label': `Decrease ${label}` }, '−'),
    el('output', {}, String(qty)),
    el('button', { type: 'button', onclick: onUp, disabled: !canUp, 'aria-label': `Increase ${label}` }, '+'));
}

export const message = (title, text, action) =>
  el('div', { class: 'center' }, el('h2', {}, title), el('p', { class: 'muted' }, text), action);

export const errorText = (err) => {
  const code = String(err?.code || '').replace('functions/', '');
  if (['unavailable', 'deadline-exceeded', 'internal'].includes(code) && !navigator.onLine) {
    return 'No internet connection. Please try again.';
  }
  if (['unavailable', 'deadline-exceeded'].includes(code)) return 'The connection is slow. Please try again.';
  return err?.message || 'Something went wrong. Please try again.';
};
