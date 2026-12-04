import type { Row } from './core.js';

/** Raw rows only; authorization and branch/cost filtering still run for every request.
 * Financial commands never receive this cache. A committed shop revision is part
 * of the key, so a successful sale/payment invalidates all prior projections.
 */
export class RevisionReadCache {
  private entries = new Map<string, {expires: number; bytes: number; rows: Row[]}>();
  private bytes = 0;
  constructor(private readonly ttlMs = 15_000, private readonly maxBytes = 8 * 1024 * 1024,
    private readonly clock: () => number = Date.now) {}
  key(shop: string, revision: number, collection: string, field?: string, value?: string) {
    return JSON.stringify([shop, revision, collection, field ?? null, value ?? null]);
  }
  get(key: string): Row[] | undefined {
    const item = this.entries.get(key);
    if (!item) return undefined;
    if (item.expires <= this.clock()) { this.remove(key); return undefined; }
    this.entries.delete(key); this.entries.set(key, item);
    return structuredClone(item.rows);
  }
  set(key: string, rows: Row[]) {
    const encoded = JSON.stringify(rows), bytes = Buffer.byteLength(encoded);
    if (bytes > Math.min(this.maxBytes, 1024 * 1024)) return;
    this.remove(key);
    for (const [k, v] of this.entries) if (v.expires <= this.clock()) this.remove(k);
    while (this.entries.size >= 128 || this.bytes + bytes > this.maxBytes) {
      const first = this.entries.keys().next().value;
      if (first === undefined) break;
      this.remove(first);
    }
    // JSON snapshots contain only Firestore DTO primitives and cannot be mutated
    // through another caller's enriched invoice or filtered stock response.
    this.entries.set(key, {rows: JSON.parse(encoded), bytes, expires: this.clock() + this.ttlMs});
    this.bytes += bytes;
  }
  private remove(key: string) {
    const old = this.entries.get(key);
    if (old) this.bytes -= old.bytes;
    this.entries.delete(key);
  }
  clear() { this.entries.clear(); this.bytes = 0; }
}
export const revisionReadCache = new RevisionReadCache();
const businessCollections = new Set([
  'categories', 'brands', 'taxRates', 'products', 'parties', 'units', 'balances',
  'sales', 'quotations', 'repairJobs', 'repairEvents', 'repairParts', 'repairPhotos',
  'inventoryLosses', 'shifts', 'approvals', 'purchases', 'payments', 'ledger', 'accounts',
  'followups', 'expenses', 'transfers', 'acquisitions', 'creditNotes', 'corrections',
]);
export const cacheableCollection = (name: string) => businessCollections.has(name);
