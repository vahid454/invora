import { test } from "node:test";
import assert from "node:assert/strict";
import {
  shopWorkbookName,
  assertOwnedWorkbook,
} from "../src/workbook-connection.js";
import { shopMetrics } from "../src/workbook-business.js";
test("workbook names remain readable without path separators or email identifiers", () => {
  assert.equal(
    shopWorkbookName(" ABC Shop / Mobile\\ Retail "),
    "ABC Shop Mobile Retail_Shop",
  );
  assert.equal(shopWorkbookName(""), "Invora_Shop");
});
test("a workbook requires the correct owner, tenant, setup nonce and runtime edit access", () => {
  const expected = {
    email: "owner@example.test",
    shopId: "a",
    provisionId: "nonce",
  };
  const file = {
    mimeType: "application/vnd.google-apps.spreadsheet",
    owners: [{ emailAddress: "OWNER@example.test" }],
    properties: { invoraShopId: "a", invoraProvisionId: "nonce" },
    capabilities: { canEdit: true },
  };
  assert.doesNotThrow(() => assertOwnedWorkbook(file, expected));
  for (const patch of [
    { trashed: true },
    { mimeType: "text/csv" },
    { owners: [{ emailAddress: "other@example.test" }] },
    { properties: { invoraShopId: "b", invoraProvisionId: "nonce" } },
    { properties: { invoraShopId: "a", invoraProvisionId: "other" } },
    { capabilities: { canEdit: false } },
  ])
    assert.throws(() => assertOwnedWorkbook({ ...file, ...patch }, expected));
});
test("shop stock value counts only available devices and does not multiply aggregate quantity purchase value", () => {
  const metrics = new Map(
    shopMetrics({
      collections: {
        units: [
          { status: "InStock", purchaseValue: "120" },
          { status: "Sold", purchaseValue: "300" },
        ],
        balances: [{ quantity: 10, purchaseValue: "500" }],
        payments: [
          { direction: "In", amount: "50" },
          { direction: "In", amount: "20", isReversed: true },
        ],
        members: [
          { isOwner: true, isActive: true },
          { isOwner: false, isActive: true },
          { isOwner: false, isActive: false },
        ],
      },
    }).map((r) => [r[0], r[1]]),
  );
  assert.equal(metrics.get("Stock purchase value INR"), 620);
  assert.equal(metrics.get("Devices in stock"), 1);
  assert.equal(metrics.get("Quantity items in stock"), 10);
  assert.equal(metrics.get("Recorded receipts INR"), 50);
  assert.equal(metrics.get("Active staff"), 1);
});
