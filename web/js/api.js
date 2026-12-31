// The only module that knows about Firebase. Views receive plain objects.
import { firebaseConfig, FUNCTIONS_REGION, FIREBASE_SDK, USE_EMULATORS } from './config.js';

let ready;

async function resolveConfig() {
  if (!firebaseConfig.apiKey.startsWith('YOUR_')) return firebaseConfig;
  const res = await fetch('/__/firebase/init.json').catch(() => null);
  if (res?.ok) return res.json();
  throw new Error('This menu is not set up yet: add the Firebase settings in web/js/config.js.');
}

function init() {
  ready ||= (async () => {
    const config = await resolveConfig();
    const [app, fs, fn] = await Promise.all(['app', 'firestore', 'functions']
      .map((name) => import(`${FIREBASE_SDK}/firebase-${name}.js`)));
    const instance = app.initializeApp(config);
    const db = fs.getFirestore(instance);
    const functions = fn.getFunctions(instance, FUNCTIONS_REGION);
    if (USE_EMULATORS && ['localhost', '127.0.0.1'].includes(location.hostname)) {
      fs.connectFirestoreEmulator(db, location.hostname, 8080);
      fn.connectFunctionsEmulator(functions, location.hostname, 5001);
    }
    return { fs, fn, db, functions };
  })();
  ready.catch(() => { ready = null; });
  return ready;
}

/** Live restaurant document. onData(null) means there is no such restaurant. */
export async function watchRestaurant(slug, onData, onError) {
  const { fs, db } = await init();
  return fs.onSnapshot(fs.doc(db, 'restaurants', slug),
    (snap) => {
      // An empty cache answer says nothing about the server.
      if (!snap.exists() && snap.metadata.fromCache) return;
      onData(snap.exists() ? snap.data() : null);
    }, onError);
}

export async function watchMenu(slug, onData, onError) {
  const { fs, db } = await init();
  const q = fs.query(fs.collection(db, 'restaurants', slug, 'menuItems'), fs.where('isVisible', '==', true));
  return fs.onSnapshot(q,
    (snap) => onData(snap.docs.map((d) => ({ id: d.id, ...d.data() }))), onError);
}

/** An inactive or unknown table resolves to null (the rules hide inactive ones). */
export async function getTable(slug, tableNo) {
  const { fs, db } = await init();
  try {
    const snap = await fs.getDoc(fs.doc(db, 'restaurants', slug, 'tables', tableNo));
    return snap.exists() && snap.data().isActive ? snap.data() : null;
  } catch (err) {
    if (err.code === 'permission-denied') return null;
    throw err;
  }
}

async function call(name, data) {
  const { fn, functions } = await init();
  const result = await fn.httpsCallable(functions, name, { timeout: 25000 })(data);
  return result.data;
}

export const placeOrder = (payload) => call('placeOrder', payload);
export const getOrderByTrackingCode = (trackingCode) => call('getOrderByTrackingCode', { trackingCode });
export const recordDishRequest = (payload) => call('recordDishRequest', payload);
export const createServiceRequest = (payload) => call('createServiceRequest', payload);
