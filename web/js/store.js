// Per-device conveniences in localStorage; everything keeps working if storage is blocked.
const memory = new Map();

function read(key, fallback) {
  try {
    const raw = localStorage.getItem(key);
    if (raw !== null) return JSON.parse(raw);
  } catch { /* private mode or blocked storage */ }
  return memory.has(key) ? memory.get(key) : fallback;
}

function write(key, value) {
  memory.set(key, value);
  try { localStorage.setItem(key, JSON.stringify(value)); } catch { /* keep the in-memory copy */ }
}

export const loadCart = (slug) => {
  const cart = read(`qart.cart.${slug}`, []);
  return Array.isArray(cart) ? cart : [];
};
export const saveCart = (slug, lines) => write(`qart.cart.${slug}`, lines);

export const loadGuest = () => read('qart.guest', {});
export const saveGuest = (guest) => write('qart.guest', guest);

const DAY = 24 * 60 * 60 * 1000;
export const activeOrders = (slug) =>
  read(`qart.orders.${slug}`, []).filter((o) => Date.now() - o.at < DAY / 2);
export const rememberOrder = (slug, order) =>
  write(`qart.orders.${slug}`, [...activeOrders(slug), { ...order, at: Date.now() }].slice(-10));
export const forgetOrder = (slug, trackingCode) =>
  write(`qart.orders.${slug}`, activeOrders(slug).filter((o) => o.trackingCode !== trackingCode));

function uuid() {
  if (crypto.randomUUID) return crypto.randomUUID();
  return Array.from(crypto.getRandomValues(new Uint8Array(16)), (b) => b.toString(16).padStart(2, '0')).join('');
}

/** Same order content keeps the same key, so a retry on a bad network is never placed twice. */
export function idempotencyKey(slug, payload) {
  const signature = JSON.stringify({ ...payload, tablePin: undefined });
  const saved = read(`qart.idem.${slug}`, null);
  if (saved?.signature === signature) return saved.key;
  const key = uuid();
  write(`qart.idem.${slug}`, { signature, key });
  return key;
}
export const clearIdempotencyKey = (slug) => write(`qart.idem.${slug}`, null);
