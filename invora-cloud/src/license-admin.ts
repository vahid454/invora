import { db } from "./store.js";
import { check, hash, now, type Row } from "./core.js";
import { extendTrialUntil } from "./licensing-policy.js";
/** Trusted operator tool only. No shop-facing HTTP route grants extra trial days. */
export async function extendShopTrial(
  shopId: string,
  days: number,
  operator: string,
  requestKey: string,
  reason: string,
): Promise<Row> {
  check(/^[a-f0-9]{32}$/.test(shopId), "Choose a valid shop.");
  check(
    operator && reason.trim() && /^[a-zA-Z0-9_-]{8,150}$/.test(requestKey),
    "An operator, reason and stable request key are required.",
  );
  const fingerprint = hash([shopId, days, reason]),
    root = db().doc(`shops/${shopId}`),
    audit = root
      .collection("licenseAudit")
      .doc(hash(["trial", operator, requestKey]));
  return db().runTransaction(async (tx) => {
    const [shop, license, trial, config, prior] = await tx.getAll(
      root,
      root.collection("subscriptions").doc("current"),
      root.collection("subscriptions").doc("trial"),
      db().doc("platformBilling/config"),
      audit,
    );
    check(shop.exists, "Shop not found.", 404);
    check(
      !shop.get("maintenance"),
      "Shop maintenance is in progress. Retry shortly.",
      503,
    );
    if (prior.exists) {
      check(
        prior.get("fingerprint") === fingerprint,
        "This request key already belongs to another trial extension.",
        409,
      );
      return prior.get("result");
    }
    const until = extendTrialUntil(
      config.data() ?? {},
      license.data() ?? {},
      shop.data() ?? {},
      trial.data() ?? {},
      days,
    );
    const result = { shopId, extraDays: days, trialUntilUtc: until };
    tx.set(root.collection("subscriptions").doc("trial"), {
      enabled: true,
      trialUntilUtc: until,
      lastGrantedDays: days,
      updatedAtUtc: now(),
      updatedBy: operator,
    });
    tx.create(audit, {
      action: "TrialExtended",
      operator,
      reason,
      fingerprint,
      result,
      previousTrialUntilUtc: trial.get("trialUntilUtc") ?? null,
      createdAtUtc: now(),
    });
    return result;
  });
}
