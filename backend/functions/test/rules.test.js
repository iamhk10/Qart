'use strict';
// Needs the Firestore emulator: firebase emulators:exec --only firestore "npm --prefix backend/functions run test:rules"
const { test, before, after, beforeEach } = require('node:test');
const { readFileSync } = require('node:fs');
const path = require('node:path');
const { initializeTestEnvironment, assertFails, assertSucceeds } = require('@firebase/rules-unit-testing');
const { doc, getDoc, getDocs, setDoc, updateDoc, collection, query, where, writeBatch } = require('firebase/firestore');
const { restaurant, menuItems, tables } = require('../scripts/sample-data');

let env;
const RID = 'chai-junction';
const rest = `restaurants/${RID}`;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-qart-rules',
    firestore: { rules: readFileSync(path.join(__dirname, '../../firestore.rules'), 'utf8') },
  });
});
after(async () => env?.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (admin) => {
    const db = admin.firestore();
    await setDoc(doc(db, rest), restaurant);
    await setDoc(doc(db, `${rest}/private/config`), { ownerUid: 'owner', tablePin: '1234', fcmTokens: [] });
    const [id, item] = menuItems[0];
    await setDoc(doc(db, `${rest}/menuItems/${id}`), item);
    await setDoc(doc(db, `${rest}/menuItems/hidden`), { ...item, isVisible: false });
    await setDoc(doc(db, `${rest}/tables/01`), tables[0]);
    await setDoc(doc(db, 'orders/o1'), { restaurantId: RID, customerPhone: '9876543210' });
  });
});

const guest = () => env.unauthenticatedContext().firestore();
const as = (uid) => env.authenticatedContext(uid).firestore();

test('guests see public data only', async () => {
  const db = guest();
  await assertSucceeds(getDoc(doc(db, rest)));
  await assertSucceeds(getDoc(doc(db, `${rest}/tables/01`)));
  await assertSucceeds(getDocs(query(collection(db, `${rest}/menuItems`), where('isVisible', '==', true))));
  await assertFails(getDoc(doc(db, `${rest}/menuItems/hidden`)));
  await assertFails(getDocs(collection(db, 'restaurants')));
  await assertFails(getDoc(doc(db, `${rest}/private/config`)));
  await assertFails(getDoc(doc(db, 'orders/o1')));
  await assertFails(setDoc(doc(db, 'orders/o2'), { restaurantId: RID }));
  await assertFails(updateDoc(doc(db, `${rest}/menuItems/masala-chai`), { price: 1 }));
});

test('only the owner reads orders and edits the menu', async () => {
  const orders = (db) => getDocs(query(collection(db, 'orders'), where('restaurantId', '==', RID)));
  await assertSucceeds(orders(as('owner')));
  await assertFails(orders(as('intruder')));
  await assertSucceeds(updateDoc(doc(as('owner'), `${rest}/menuItems/masala-chai`), { price: 25 }));
  await assertFails(updateDoc(doc(as('intruder'), `${rest}/menuItems/masala-chai`), { price: 1 }));
  await assertFails(updateDoc(doc(as('owner'), rest), { activeOrderCounter: 99 }));
  await assertFails(updateDoc(doc(as('owner'), rest), { tablePin: '1111' }));
});

function onboard(db, slug, uid) {
  const batch = writeBatch(db);
  batch.set(doc(db, `restaurants/${slug}`), { ...restaurant, slug });
  batch.set(doc(db, `restaurants/${slug}/private/config`), { ownerUid: uid, tablePin: '1111', fcmTokens: [] });
  // As many tables as a large outlet, to stay within the rules' document access limits.
  for (let i = 1; i <= 40; i++) {
    const tableNo = String(i).padStart(2, '0');
    batch.set(doc(db, `restaurants/${slug}/tables/${tableNo}`), { ...tables[0], tableNo });
  }
  batch.set(doc(db, `owners/${uid}`), { restaurantId: slug });
  return batch.commit();
}

test('onboarding works once and a taken slug cannot be claimed', async () => {
  await assertSucceeds(onboard(as('newbie'), 'spice-hub', 'newbie'));
  await assertFails(onboard(as('intruder'), RID, 'intruder'));
  await assertFails(setDoc(doc(as('intruder'), `${rest}/private/config`), { ownerUid: 'intruder' }));
  await assertFails(setDoc(doc(as('intruder'), 'owners/intruder'), { restaurantId: RID }));
});
