// Three-way merge against the last saved snapshot. Conflicting edits never
// choose a winner; callers retain both snapshots for explicit recovery.
export const same = (a, b) => {
  if (a === b) return true;
  if (!a || !b || typeof a !== 'object' || typeof b !== 'object') return false;
  if (Array.isArray(a) !== Array.isArray(b)) return false;
  const keys = Object.keys(a);
  return keys.length === Object.keys(b).length && keys.every(key => Object.hasOwn(b, key) && same(a[key], b[key]));
};
const object = value => value && !Array.isArray(value) && typeof value === 'object';
const keyed = value => Array.isArray(value) && value.every(item => object(item) && typeof item.id === 'string')
  && new Set(value.map(item => item.id)).size === value.length;
export function mergeSnapshots(base, local, remote) {
  if (same(local, remote) || same(base, remote)) return structuredClone(local);
  if (same(base, local)) return structuredClone(remote);
  if (object(base) && object(local) && object(remote)) {
    const merged = {};
    for (const key of new Set([...Object.keys(base), ...Object.keys(local), ...Object.keys(remote)])) {
      if (['__proto__', 'prototype', 'constructor'].includes(key)) throw new Error('Invalid saved data.');
      const value = mergeSnapshots(base[key], local[key], remote[key]);
      if (value !== undefined) merged[key] = value;
    }
    return merged;
  }
  if (keyed(base) && keyed(local) && keyed(remote)) {
    const maps = [base, local, remote].map(items => new Map(items.map(item => [item.id, item])));
    const ids = [...new Set([...local, ...remote].map(item => item.id))];
    const values = new Map(ids.map(id => [id, mergeSnapshots(...maps.map(map => map.get(id)))]));
    // Keep a one-sided reorder; reject incompatible ordering instead of guessing.
    const common = base.filter(item => maps[1].has(item.id) && maps[2].has(item.id)).map(item => item.id);
    const orders = [local, remote].map(items => items.map(item => item.id).filter(id => common.includes(id)));
    if (!same(common, orders[0]) && !same(common, orders[1]) && !same(orders[0], orders[1])) throw new Error('The same items were reordered in two tabs.');
    const [primary, secondary] = same(common, orders[0]) ? [remote, local] : [local, remote];
    const ordered = primary.map(item => item.id).filter(id => values.get(id) !== undefined);
    // Insert newly added items at their surviving next neighbor, not at the end.
    for (let index = 0; index < secondary.length; index += 1) {
      const id = secondary[index].id;
      if (ordered.includes(id) || values.get(id) === undefined) continue;
      const next = secondary.slice(index + 1).find(item => ordered.includes(item.id));
      ordered.splice(next ? ordered.indexOf(next.id) : ordered.length, 0, id);
    }
    return ordered.map(id => values.get(id));
  }
  throw new Error('The same content was edited in two tabs.');
}
