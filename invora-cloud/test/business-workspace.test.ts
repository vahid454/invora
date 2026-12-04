import { test } from "node:test";
import assert from "node:assert/strict";
import { closingFigures, financePosition } from "../src/business-workspace.js";
import { supportPolicy, activeAccess } from "../src/access-policy.js";
test("daily closing counts actual methods, refunds, supplier payouts, finance receipts and expenses once", () => {
  const r = closingFigures(
    [
      { method: 1, direction: "In", amount: "2100" },
      { method: 1, direction: "Out", amount: "100" },
      { method: 2, direction: "In", amount: "500" },
      { method: 1, direction: "In", amount: "999", isReversed: true },
    ],
    [{ method: 1, amount: "50" }],
    [{ method: 1, direction: "In", amount: "1000" }],
    "200",
  );
  assert.equal(r.expectedCash, "3150.00");
  assert.equal(r.methods[1].received, "500.00");
  assert.equal(r.methods[0].net, "2950.00");
});
test("provider receipts and returns can create provider credit without creating customer debt", () => {
  const sale = { id: "s", financeAssigned: "100", returnedFinance: "20" };
  assert.deepEqual(
    financePosition(sale, [
      { saleId: "s", direction: "In", amount: "100" },
      { saleId: "other", direction: "In", amount: "999" },
    ]),
    { assigned: "80.00", received: "100.00", remaining: "-20.00" },
  );
  assert.equal(
    financePosition(sale, [
      { saleId: "s", direction: "In", amount: "100" },
      { saleId: "s", direction: "Out", amount: "20" },
    ]).remaining,
    "0.00",
  );
});
test("temporary support requires explicit read scopes and expires without a scheduled revoke job", () => {
  const clock = Date.now(),
    b = {
      supportReadOnly: true,
      permissions: ["inventory.view"],
      accessExpiresAtUtc: new Date(clock + 3600000).toISOString(),
    };
  const policy = supportPolicy(b, clock);
  assert.equal(policy.accessExpiresAtMillis, clock + 3600000);
  activeAccess(policy, clock);
  assert.throws(() => activeAccess(policy, clock + 3600001), /expired/);
  for (const extra of [
    { permissions: ["payments.create"] },
    { permissions: ["reports.export"] },
    { accessExpiresAtUtc: new Date(clock + 48 * 3600000).toISOString() },
    { accessExpiresAtUtc: "bad" },
    { accessExpiresAtUtc: new Date(clock - 1).toISOString() },
  ])
    assert.throws(() => supportPolicy({ ...b, ...extra }, clock));
});
