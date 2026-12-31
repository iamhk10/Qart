'use strict';

/**
 * Payment hook. The MVP is "pay at counter": the owner confirms payment in the app
 * (settleTableSession). To add a gateway, create the gateway order here, return
 * paymentMode "online", and set paymentStatus "paid" only from a verified webhook.
 */
function initialPayment() {
  return { paymentMode: 'pay_at_counter', paymentStatus: 'unpaid' };
}

module.exports = { initialPayment };
