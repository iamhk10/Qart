#!/usr/bin/env node
'use strict';
/*
 * Creates the "chai-junction" demo restaurant and its owner login.
 *
 *   Emulator : FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
 *              node scripts/seed.js --project demo-qart --email owner@example.com --password secret123
 *   Real     : GOOGLE_APPLICATION_CREDENTIALS=serviceAccount.json \
 *              node scripts/seed.js --project <id> --email you@example.com --password '<choose one>'
 */
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');
const { restaurant, menuItems, tables } = require('./sample-data');

function arg(name) {
  const i = process.argv.indexOf(`--${name}`);
  return i > 0 ? process.argv[i + 1] : undefined;
}

async function main() {
  const projectId = arg('project') || process.env.GCLOUD_PROJECT;
  const email = arg('email');
  const password = arg('password');
  if (!projectId || !email || !password) {
    console.error('Usage: node scripts/seed.js --project <id> --email <owner email> --password <min 6 chars>');
    process.exit(1);
  }
  initializeApp({ projectId });
  const auth = getAuth();
  const db = getFirestore();

  let user;
  try {
    user = await auth.getUserByEmail(email);
  } catch (err) {
    if (err.code !== 'auth/user-not-found') throw err;
    user = await auth.createUser({ email, password });
  }

  const doc = db.collection('restaurants').doc(restaurant.slug);
  const config = await doc.collection('private').doc('config').get();
  if (config.exists && config.data().ownerUid !== user.uid) {
    throw new Error(`"${restaurant.slug}" already belongs to another account. Not overwriting it.`);
  }

  const batch = db.batch();
  batch.set(doc, { ...restaurant, updatedAt: new Date() });
  batch.set(doc.collection('private').doc('config'), { ownerUid: user.uid, tablePin: '1234', fcmTokens: [] });
  batch.set(db.collection('owners').doc(user.uid), { restaurantId: restaurant.slug });
  for (const [id, item] of menuItems) batch.set(doc.collection('menuItems').doc(id), item);
  for (const table of tables) batch.set(doc.collection('tables').doc(table.tableNo), table);
  await batch.commit();
  console.log(`Seeded ${restaurant.slug}: ${menuItems.length} dishes, ${tables.length} tables. Owner: ${email}`);
}

main().catch((err) => {
  console.error(err.message || err);
  process.exit(1);
});
