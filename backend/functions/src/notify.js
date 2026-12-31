'use strict';
const { refs } = require('./lib');

const DEAD_TOKEN = new Set(['messaging/registration-token-not-registered', 'messaging/invalid-registration-token']);

/** Pushes to every owner/kitchen device. A push failure never fails the request. */
function createNotifier(db, messaging, logger) {
  return async (restaurantId, { title, body, data }) => {
    try {
      const ref = refs(db).config(restaurantId);
      const tokens = (await ref.get()).data()?.fcmTokens || [];
      if (!tokens.length) return;
      const res = await messaging.sendEachForMulticast({
        tokens: tokens.slice(-500),
        notification: { title, body },
        data,
        android: {
          priority: 'high',
          notification: { channelId: 'qart_orders', sound: 'order_chime' },
        },
        apns: { headers: { 'apns-priority': '10' }, payload: { aps: { sound: 'default' } } },
      });
      const dead = new Set(tokens.slice(-500).filter((_, i) => DEAD_TOKEN.has(res.responses[i]?.error?.code)));
      if (dead.size) {
        await db.runTransaction(async (tx) => {
          const current = (await tx.get(ref)).data()?.fcmTokens || [];
          tx.update(ref, { fcmTokens: current.filter((t) => !dead.has(t)) });
        });
      }
    } catch (err) {
      logger.error('Push notification failed', err);
    }
  };
}

module.exports = { createNotifier };
