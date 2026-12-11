import { test } from "node:test";
import assert from "node:assert/strict";
import { readableWorkbook } from "../src/workbook-projection.js";
import { MIRROR_SCHEMA_VERSION } from "../src/core.js";
test("readable workbook keeps original amounts and sources, excludes flagged calling accounts, and identifies the shop", () => {
  const data = readableWorkbook(
    {
      shopId: "shop-a",
      revision: 4,
      exportedAtUtc: "2026-11-30",
      collections: {
        config: [{ id: "business", tradeName: "Test shop" }],
        branches: [{ id: "main", name: "Main shop" }],
        parties: [
          { id: "a", type: "Customer", name: "A", phone: "9876543210" },
          { id: "b", type: "Customer", name: "B", safetyStatus: "Blocked" },
        ],
        accounts: [
          { partyId: "a", branchId: "main", netBalance: "150" },
          { partyId: "b", branchId: "main", netBalance: "100" },
        ],
        ledger: [
          {
            id: "e1",
            partyId: "a",
            branchId: "main",
            businessDate: "2024-01-01",
            debit: "100",
            credit: "0",
          },
          {
            id: "e2",
            partyId: "a",
            branchId: "main",
            businessDate: "2025-06-06",
            debit: "100",
            credit: "0",
          },
          {
            id: "pay",
            partyId: "a",
            branchId: "main",
            businessDate: "2026-11-30",
            debit: "0",
            credit: "50",
          },
          {
            id: "bad",
            partyId: "b",
            branchId: "main",
            businessDate: "2024-01-01",
            debit: "100",
            credit: "0",
          },
        ],
      },
    },
    "owner@example.test",
  );
  assert.equal(data.Collections.length, 3);
  assert.equal(data.Collections[1][0], "2024-01-01");
  assert.equal(data.Collections[1][6], 100);
  assert.equal(data.Collections[1][7], 50);
  assert.equal(data.Collections[2][7], 100);
  assert.equal(
    data.Overview.find((r) => r[0] === "Customer Lena hai INR")?.[1],
    250,
  );
  assert.equal(
    data.Overview.find((r) => r[0] === "Eligible collection amount INR")?.[1],
    150,
  );
  assert.equal(
    data.Overview.find((r) => r[0] === "Shop Gmail")?.[1],
    "owner@example.test",
  );
});

test("changing workbook identity requires a fresh mirror even at the same revision", async () => {
  const { mirrorIsCurrent } = await import("../src/sync.js");
  const current = {
    sheets: "synced",
    lastMirroredRevision: 7,
    mirrorSchemaVersion: MIRROR_SCHEMA_VERSION,
    spreadsheetId: "old",
  };
  assert.equal(mirrorIsCurrent(current, 7, "new"), false);
  assert.equal(mirrorIsCurrent(current, 7, "old"), true);
});
