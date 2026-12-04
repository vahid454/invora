import { db } from "./store.js";
import { check, type Row } from "./core.js";
import { MIRROR_COLLECTIONS } from "./sync.js";

/** Recovery rehearsal only. A production restore requires operator reconciliation. */
export async function restoreToEmulator(
  data: Row,
  target: string,
): Promise<number> {
  check(
    /^127\.0\.0\.1:\d+$/.test(process.env.FIRESTORE_EMULATOR_HOST ?? ""),
    "Restoration drills require a local emulator.",
  );
  check(
    data.format === "invora-shop-v1" && data.collections && data.shop,
    "Invalid recovery snapshot.",
  );
  check(/^drill-[a-z0-9-]{8,80}$/.test(target), "Use a new drill tenant.");
  const root = db().doc(`shops/${target}`);
  check(!(await root.get()).exists, "Recovery target must be empty.", 409);
  const docs: { path: string; value: Row }[] = [
    {
      path: root.path,
      value: { ...data.shop, id: target, restoredFromShopId: data.shopId },
    },
  ];
  for (const [collection, rows] of Object.entries(data.collections)) {
    check(
      MIRROR_COLLECTIONS.includes(collection) && Array.isArray(rows),
      "Unexpected recovery collection.",
    );
    for (const row of rows as Row[]) {
      check(
        typeof row.id === "string" && !!row.id && !row.id.includes("/"),
        "Invalid recovery record ID.",
      );
      docs.push({ path: `${root.path}/${collection}/${row.id}`, value: row });
    }
  }
  // create() cannot silently replace an existing record, even in the emulator.
  for (let i = 0; i < docs.length; i += 300) {
    const batch = db().batch();
    for (const d of docs.slice(i, i + 300))
      batch.create(db().doc(d.path), d.value);
    await batch.commit();
  }
  return docs.length;
}
