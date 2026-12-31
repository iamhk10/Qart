'use strict';
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');
const { setGlobalOptions } = require('firebase-functions/v2');
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const logger = require('firebase-functions/logger');

const { AppError } = require('./src/lib');
const { createNotifier } = require('./src/notify');
const { placeOrder } = require('./src/placeOrder');
const orders = require('./src/orders');
const menu = require('./src/menu');
const requests = require('./src/requests');

initializeApp();
// Keep in step with web/js/config.js and owner_app/lib/firebase_config.dart.
setGlobalOptions({ region: 'asia-south1', maxInstances: 20 });

const db = getFirestore();
const notify = createNotifier(db, getMessaging(), logger);

const callable = (handler) => onCall({ cors: true }, async (request) => {
  const ctx = {
    db,
    notify,
    uid: request.auth?.uid || null,
    ip: request.rawRequest?.ip || 'unknown',
    now: () => new Date(),
  };
  try {
    return await handler(ctx, request.data);
  } catch (err) {
    if (err instanceof AppError) throw new HttpsError(err.code, err.message, err.details);
    logger.error(err);
    throw new HttpsError('internal', 'Something went wrong. Please try again.');
  }
});

exports.placeOrder = callable(placeOrder);
exports.getOrderByTrackingCode = callable(orders.getOrderByTrackingCode);
exports.updateOrderStatus = callable(orders.updateOrderStatus);
exports.markOrderItemUnavailable = callable(orders.markOrderItemUnavailable);
exports.settleTableSession = callable(orders.settleTableSession);
exports.toggleDishAvailability = callable(menu.toggleDishAvailability);
exports.adjustBatchQty = callable(menu.adjustBatchQty);
exports.recordDishRequest = callable(requests.recordDishRequest);
exports.createServiceRequest = callable(requests.createServiceRequest);
