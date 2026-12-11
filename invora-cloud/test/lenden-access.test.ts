import { test } from "node:test";
import assert from "node:assert/strict";
import { canCreateLenDen, requireLenDenOwner } from "../src/lenden-access.js";
test("new-entry access stays separate from existing-ledger ownership", () => {
  assert(canCreateLenDen({ isOwner: true }));
  assert(
    canCreateLenDen({
      permissions: ["lenden.create", "payments.create", "customers.view"],
    }),
  );
  assert(
    canCreateLenDen({
      permissions: ["sales.create", "payments.create", "customers.view"],
    }),
  );
  assert(
    !canCreateLenDen({
      permissions: ["customers.view", "customers.credit.view"],
    }),
  );
  assert.throws(
    () =>
      requireLenDenOwner({
        isOwner: false,
        permissions: ["lenden.collect", "ledger.adjust", "customers.manage"],
      }),
    /owner/,
  );
  assert.doesNotThrow(() => requireLenDenOwner({ isOwner: true }));
});
