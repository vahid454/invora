import { test } from "node:test";
import assert from "node:assert/strict";
import { exportRows, getRoute } from "../src/retail.js";
import type { UnitOfWork } from "../src/store.js";
import type { Row } from "../src/core.js";

test("dashboard reuses branch sales and product reads and counts customer receipts only", async () => {
  const rows: Record<string, Row[]> = {
    parties: [
      { id: "c", type: "Customer" },
      { id: "s", type: "Supplier" },
    ],
    payments: [
      { partyId: "c", branchId: "a", direction: "In", amount: "50.00" },
      { partyId: "c", branchId: "a", direction: "Out", amount: "10.00" },
      { partyId: "s", branchId: "a", direction: "In", amount: "100.00" },
      { partyId: "c", branchId: "b", direction: "In", amount: "200.00" },
    ],
    products: [{ id: "p", category: "Phones" }],
    categories: [{ name: "Phones", group: "Mobile" }],
    sales: [
      {
        id: "one",
        branchId: "a",
        status: "Completed",
        total: "50.00",
        items: [
          {
            productVariantId: "p",
            quantity: 1,
            cost: "20.00",
            taxable: "50.00",
            total: "50.00",
          },
        ],
      },
    ],
  };
  const calls: string[] = [];
  const u = {
    actor: { isOwner: false, permissions: ["reports.view"], branchIds: ["a"] },
    allow(permission: string) {
      assert.equal(permission, "reports.view");
    },
    async list(name: string) {
      calls.push(name);
      return rows[name] ?? [];
    },
  } as unknown as UnitOfWork;
  const summary = await getRoute(u, "/dashboard/summary", { branchId: "a" });
  assert.equal(summary.paymentsReceived, "40.00");
  assert.equal(summary.phonesSold, 1);
  assert.equal(summary.grossProfit, undefined);
  assert.equal(calls.filter((name) => name === "products").length, 1);
  assert.equal(calls.filter((name) => name === "sales").length, 1);
  assert.ok(!calls.includes("purchases"));
});

test("LenDen page totals include all filtered balances and exclude other branches", async () => {
  const parties = Array.from({ length: 24 }, (_, i) => ({
    id: String(i),
    type: "Customer",
    name: i === 0 ? "Other" : "Matching",
  }));
  const rows: Record<string, Row[]> = {
    parties,
    accounts: parties.map((party, i) => ({
      branchId: i === 1 ? "b" : "a",
      partyId: party.id,
      netBalance: "-10.00",
    })),
  };
  const u = {
    actor: { isOwner: false, branchIds: ["a"] },
    allow(permission: string) {
      assert.equal(permission, "customers.credit.view");
    },
    async list(name: string) {
      return rows[name] ?? [];
    },
  } as unknown as UnitOfWork;
  const query = { filter: "credit", search: "Matching", page: 2, pageSize: 20 };
  const page = await getRoute(u, "/lenden/accounts", query);
  assert.equal(page.items.length, 2);
  assert.deepEqual(page.summary, {
    accounts: 22,
    lenaHai: "0.00",
    denaHai: "220.00",
  });
  assert.deepEqual(page.summary, await getRoute(u, "/lenden/summary", query));
});

test("sales export settles full accounts before narrowing the date and isolates branches", async () => {
  const base = {
    branchId: "a",
    partyId: "person",
    businessDate: "2026-02-02",
    createdAtUtc: "2026-02-02",
  };
  const rows: Record<string, Row[]> = {
    sales: ["one", "two"].map((id) => ({ ...base, id })),
    ledger: [
      {
        ...base,
        id: "old",
        businessDate: "2025-12-31",
        sourceId: "previous",
        debit: "100",
        credit: "0",
      },
      { ...base, id: "first", sourceId: "one", debit: "500", credit: "0" },
      { ...base, id: "second", sourceId: "two", debit: "250", credit: "0" },
      {
        ...base,
        id: "later",
        businessDate: "2026-03-01",
        sourceId: "receipt",
        debit: "0",
        credit: "300",
      },
      {
        ...base,
        id: "other",
        partyId: "another",
        sourceId: "one",
        debit: "121",
        credit: "0",
      },
      {
        ...base,
        id: "other-branch",
        branchId: "b",
        sourceId: "two",
        debit: "300",
        credit: "0",
      },
    ],
  };
  const u = {
    actor: { isOwner: true },
    allow(permission: string) {
      assert.ok(["reports.export", "sales.view"].includes(permission));
    },
    async list(name: string) {
      return rows[name] ?? [];
    },
  } as unknown as UnitOfWork;
  const result = await exportRows(u, "/exports/sales", {
    from: "2026-02-01",
    to: "2026-02-28",
  });
  assert.deepEqual(
    result.map((r) => r.outstanding),
    ["300.00", "250.00"],
  );
});

test("grouped stock and reorder alerts reuse the catalog without exposing costs", async () => {
  let catalogs = 0;
  const u = {
    actor: {
      isOwner: false,
      branchIds: ["a"],
      permissions: ["inventory.view", "reports.view"],
    },
    clock: "2026-01-10T10:00:00Z",
    allow(permission: string) {
      assert.ok(["inventory.view", "reports.view"].includes(permission));
    },
    async list(name: string) {
      if (name === "products") {
        catalogs++;
        return [{ id: "case", name: "Case", reorderLevel: 7, cost: "100" }];
      }
      if (name === "balances")
        return [{ branchId: "a", productVariantId: "case", quantity: 6 }];
      assert.equal(name, "units");
      return [];
    },
  } as unknown as UnitOfWork;
  const stock = await getRoute(u, "/inventory/groups", {});
  assert.equal(stock.items[0].availableQuantity, 6);
  assert.equal(stock.items[0].cost, undefined);
  assert.equal(catalogs, 1);
  const alerts = await getRoute(u, "/dashboard/actions", {});
  assert.equal(alerts.actions[0].title, "Case");
  assert.equal(catalogs, 2);
});
