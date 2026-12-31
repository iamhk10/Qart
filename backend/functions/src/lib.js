'use strict';
const crypto = require('node:crypto');

/** Error with a callable status code; index.js converts it to HttpsError. */
class AppError extends Error {
  constructor(code, message, details) {
    super(message);
    this.code = code;
    this.details = details;
  }
}

const fail = (code, message, details) => { throw new AppError(code, message, details); };
const bad = (message) => fail('invalid-argument', message);

function str(value, name, { max = 200, required = false, pattern } = {}) {
  if (value === undefined || value === null || value === '') {
    if (required) bad(`${name} is required.`);
    return '';
  }
  if (typeof value !== 'string') bad(`${name} must be text.`);
  const out = value.trim();
  if (required && !out) bad(`${name} is required.`);
  if (out.length > max) bad(`${name} is too long.`);
  if (out && pattern && !pattern.test(out)) bad(`${name} is not valid.`);
  return out;
}

const PATTERNS = {
  slug: /^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$/,
  id: /^[A-Za-z0-9_-]{1,80}$/,
  tableNo: /^[A-Za-z0-9-]{1,12}$/,
  phone: /^[6-9]\d{9}$/,
  trackingCode: /^[A-Za-z0-9_-]{24}$/,
};

// Money is computed in paise to avoid floating point drift.
const paise = (rupees) => Math.round(Number(rupees || 0) * 100);
const rupees = (p) => Math.round(p) / 100;

const toMillis = (v) => {
  if (!v) return 0;
  if (typeof v.toMillis === 'function') return v.toMillis();
  return new Date(v).getTime();
};

/** Calendar day in India; daily token numbers and batch counts follow it. */
const businessDay = (date) =>
  new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Kolkata' }).format(date);

const randomCode = (bytes = 18) => crypto.randomBytes(bytes).toString('base64url');
const hash = (value) => crypto.createHash('sha256').update(value).digest('hex').slice(0, 40);

/** Fixed-window counter. Returns a function that gives the attempt back. */
async function rateLimit(ctx, key, max, windowMs = 10 * 60 * 1000) {
  const ref = ctx.db.collection('rateLimits').doc(hash(key));
  await ctx.db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const now = ctx.now().getTime();
    let data = snap.exists ? snap.data() : null;
    if (!data || now - data.windowStart >= windowMs) data = { windowStart: now, count: 0 };
    if (data.count >= max) fail('resource-exhausted', 'Too many attempts. Please wait a few minutes.');
    tx.set(ref, { windowStart: data.windowStart, count: data.count + 1 });
  });
  return () => ctx.db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (snap.exists) tx.update(ref, { count: Math.max(0, snap.data().count - 1) });
  });
}

const refs = (db) => ({
  restaurant: (rid) => db.collection('restaurants').doc(rid),
  config: (rid) => db.collection('restaurants').doc(rid).collection('private').doc('config'),
  table: (rid, t) => db.collection('restaurants').doc(rid).collection('tables').doc(t),
  item: (rid, id) => db.collection('restaurants').doc(rid).collection('menuItems').doc(id),
  order: (id) => db.collection('orders').doc(id),
  session: (id) => db.collection('tableSessions').doc(id),
});

/** Throws unless the caller is the signed-in owner of the restaurant. */
async function requireOwner(ctx, restaurantId) {
  if (!ctx.uid) fail('unauthenticated', 'Please sign in.');
  const rid = str(restaurantId, 'restaurantId', { required: true, pattern: PATTERNS.slug });
  const snap = await refs(ctx.db).config(rid).get();
  if (!snap.exists || snap.data().ownerUid !== ctx.uid) {
    fail('permission-denied', 'You do not manage this restaurant.');
  }
  return rid;
}

module.exports = {
  AppError, fail, bad, str, PATTERNS, paise, rupees, toMillis, businessDay,
  randomCode, hash, rateLimit, refs, requireOwner,
};
