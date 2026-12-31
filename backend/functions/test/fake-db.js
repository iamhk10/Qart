'use strict';
// Small in-memory stand-in for the Firestore calls the handlers use, so the tests run without
// an emulator. CI runs the same tests again against the real Firestore emulator.

const clone = (v) => structuredClone(v);

function createFakeDb() {
  const store = new Map();
  let auto = 0;
  let queue = Promise.resolve();

  const snapshot = (ref) => {
    const data = store.get(ref.path);
    return { id: ref.id, ref, exists: data !== undefined, data: () => (data === undefined ? undefined : clone(data)) };
  };

  const docRef = (path) => ({
    path,
    id: path.split('/').pop(),
    get: async () => snapshot(docRef(path)),
    set: async (data) => { store.set(path, clone(data)); },
    update: async (patch) => {
      if (!store.has(path)) throw new Error(`No document to update: ${path}`);
      store.set(path, { ...store.get(path), ...clone(patch) });
    },
    delete: async () => { store.delete(path); },
    collection: (name) => collection(`${path}/${name}`),
  });

  const query = (path, filters, max) => ({
    where: (field, _op, value) => query(path, [...filters, [field, value]], max),
    limit: (n) => query(path, filters, n),
    get: async () => {
      const depth = path.split('/').length + 1;
      const docs = [...store.keys()]
        .filter((k) => k.startsWith(`${path}/`) && k.split('/').length === depth)
        .filter((k) => filters.every(([f, v]) => store.get(k)[f] === v))
        .slice(0, max)
        .map((k) => snapshot(docRef(k)));
      return { docs, empty: !docs.length, size: docs.length };
    },
  });

  const collection = (path) => ({
    ...query(path, [], Infinity),
    doc: (id) => docRef(`${path}/${id || `auto${String(++auto).padStart(8, '0')}`}`),
  });

  return {
    collection,
    getAll: async (...list) => list.map(snapshot),
    // Transactions run one at a time and buffer writes until the body succeeds.
    runTransaction(body) {
      const run = queue.then(async () => {
        const writes = [];
        const tx = {
          get: async (target) => {
            if (writes.length) throw new Error('Firestore transactions require all reads before writes.');
            return target.get();
          },
          getAll: async (...list) => {
            if (writes.length) throw new Error('Firestore transactions require all reads before writes.');
            return list.map(snapshot);
          },
          set: (ref, data) => writes.push(() => ref.set(data)),
          update: (ref, data) => writes.push(() => ref.update(data)),
        };
        const result = await body(tx);
        for (const write of writes) await write();
        return result;
      });
      queue = run.catch(() => {});
      return run;
    },
  };
}

module.exports = { createFakeDb };
