import { test } from "node:test";
import assert from "node:assert/strict";
import { readableWorkbook } from "../src/workbook-projection.js";
import {
  workbookUpdate,
  lookupFormulas,
  literalCell,
  assertWorkbookLink,
  WORKBOOK_INPUTS,
  VISIBLE_TABS,
} from "../src/workbook-layout.js";
const fixture: any = {
  shopId: "a",
  revision: 9,
  exportedAtUtc: "2026-12-04T09:00:00Z",
  collections: {
    config: [{ id: "business", tradeName: "Test shop" }],
    branches: [{ id: "main", name: "Main shop" }],
    parties: [
      {
        id: "a",
        type: "Customer",
        name: "A",
        phone: "09876543210",
        notes: "Lock problem",
      },
      {
        id: "b",
        type: "Customer",
        name: "B",
        phone: "9876543210",
        safetyStatus: "Fraud",
      },
    ],
    accounts: [
      { partyId: "a", branchId: "main", netBalance: "150" },
      { partyId: "b", branchId: "main", netBalance: "100" },
    ],
    ledger: [
      {
        id: "old",
        partyId: "a",
        branchId: "main",
        businessDate: "2024-01-01",
        debit: "100",
        credit: "0",
      },
      {
        id: "new",
        partyId: "a",
        branchId: "main",
        businessDate: "2025-06-06",
        debit: "100",
        credit: "0",
      },
      {
        id: "paid",
        partyId: "a",
        branchId: "main",
        businessDate: "2026-01-01",
        debit: "0",
        credit: "50",
      },
      {
        id: "bad",
        partyId: "b",
        branchId: "main",
        businessDate: "2024-02-01",
        debit: "100",
        credit: "0",
      },
    ],
    sales: [
      {
        id: "s",
        status: "Completed",
        total: "1000",
        finance: { provider: "BAJAJ" },
        financeAssigned: "800",
        returnedFinance: "0",
        outstanding: "50",
      },
    ],
    creditNotes: [{ id: "return", total: "100" }],
    payments: [
      { id: "p", amount: "150", method: 1, direction: "In", partyId: "a" },
    ],
    financeSettlements: [
      { id: "f", saleId: "s", amount: "200", method: 2, direction: "In" },
    ],
    expenses: [{ id: "x", amount: "30", method: 1 }],
    products: [],
    units: [],
    balances: [],
  },
};
const cfg = {
  spreadsheetId: "approved_workbook_id_12345",
  linkedOwnerEmail: "owner@example.test",
};
function grids() {
  return readableWorkbook(structuredClone(fixture), "owner@example.test");
}
function meta() {
  return Object.keys(grids())
    .concat(["Dashboard", "LenDen Lookup", "Recovery Print"])
    .map((title, i) => ({
      properties: {
        title,
        sheetId: 100 + i,
        gridProperties: { rowCount: 1000, columnCount: 40 },
      },
    }));
}
test("repeated advances preserve original dates and partial repayment allocation; flagged records remain searchable", () => {
  const data = grids(),
    rows = data.Receivables.slice(1);
  assert.equal(rows.length, 3);
  assert.deepEqual(
    rows.filter((r) => r[1] === "A").map((r) => [r[0], r[6], r[7], r[8]]),
    [
      ["2024-01-01", 100, 50, 50],
      ["2025-06-06", 100, 0, 100],
    ],
  );
  assert.equal(
    data.Collections.slice(1).some((r) => r[1] === "B"),
    false,
  );
  assert.equal(rows.find((r) => r[1] === "B")?.[12], "Fraud");
  assert.equal(
    rows
      .filter((r) => r[1] === "A")
      .every((r) => String(r[18]).includes("lock problem")),
    true,
  );
  assert.equal(rows[0][2], "09876543210");
});
test("shop overview keeps net sales, actual movement, finance and customer debt separate", () => {
  const d = grids(),
    metric = (key: string) => d.Overview.find((r) => r[0] === key)?.[1];
  assert.equal(metric("Sales net of returns INR"), 900);
  assert.equal(metric("Cash net movement INR"), 120);
  assert.equal(metric("UPI net movement INR"), 200);
  assert.equal(metric("Finance remaining INR"), 600);
  assert.equal(metric("Customer Lena hai INR"), 250);
  assert.equal(d["Money Register"].length, 4);
  for (const tab of [
    "Sales Register",
    "Purchase Register",
    "Stock Register",
    "Customer Directory",
    "Operations",
  ])
    assert.ok(d[tab]);
});
test("formulas have balanced structure, bounded references and consistent original-date source filtering", () => {
  const f = lookupFormulas(321);
  for (const [name, formula] of Object.entries(f)) {
    if (typeof formula !== "string") continue;
    let depth = 0;
    for (const c of formula.replace(/"(?:""|[^"])*"/g, "")) {
      if (c === "(") depth++;
      if (c === ")") depth--;
      assert.ok(depth >= 0, `${name} has an extra closing parenthesis`);
    }
    assert.equal(depth, 0, name);
  }
  assert.ok(f.matches.includes("Receivables!A2:R321"));
  assert.ok(f.matches.includes("BYROW"));
  assert.ok(f.matches.includes("FIND"));
  assert.ok(f.shown.includes("SEQUENCE"));
  assert.ok(f.printable.includes('"Clear"'));
  assert.ok(!f.printable.includes("$B$7")); // Collection printing never truncates to the selected page.
});
test("refresh retains filter input values and uses explicit literal types for merchant strings", () => {
  const m = meta(),
    lookup = m.find((s) => s.properties.title === "LenDen Lookup")!.properties
      .sheetId;
  const requests = workbookUpdate(grids(), m, cfg, fixture);
  const writes = requests
    .filter((r) => r.updateCells?.start?.sheetId === lookup)
    .map((r) => r.updateCells!.start!);
  for (const input of WORKBOOK_INPUTS) {
    const row = Number(input.slice(1)) - 1,
      column = input.charCodeAt(0) - 65;
    assert.ok(
      !writes.some((w) => w.rowIndex === row && w.columnIndex === column),
      `${input} must survive a mirror refresh`,
    );
  }
  assert.deepEqual(literalCell('=IMPORTXML("https://invalid","x")'), {
    userEnteredValue: { stringValue: '=IMPORTXML("https://invalid","x")' },
  });
  assert.deepEqual(literalCell("00123456"), {
    userEnteredValue: { stringValue: "00123456" },
  });
  assert.ok(!requests.some((r) => r.deleteSheet || r.deleteDimension));
});
test("initial generation seeds editable controls, module navigation and no overlapping merged cells", () => {
  const requests = workbookUpdate(grids(), [], cfg, fixture);
  assert.equal(
    requests.filter((r) => r.addSheet).length,
    Object.keys(grids()).length + 4,
  );
  for (const name of VISIBLE_TABS)
    assert.ok(requests.some((r) => r.addSheet?.properties?.title === name));
  let merged: any[] = [];
  for (const request of requests) {
    const cleared = request.unmergeCells?.range;
    if (cleared)
      merged = merged.filter(
        (a) =>
          !(
            a.sheetId === cleared.sheetId &&
            a.startRowIndex! >= cleared.startRowIndex! &&
            a.endRowIndex! <= cleared.endRowIndex! &&
            a.startColumnIndex! >= cleared.startColumnIndex! &&
            a.endColumnIndex! <= cleared.endColumnIndex!
          ),
      );
    if (request.mergeCells) merged.push(request.mergeCells.range!);
  }
  for (let i = 0; i < merged.length; i++)
    for (let j = i + 1; j < merged.length; j++) {
      const a = merged[i],
        b = merged[j];
      if (a.sheetId !== b.sheetId) continue;
      assert.ok(
        !(
          a.startRowIndex! < b.endRowIndex! &&
          b.startRowIndex! < a.endRowIndex! &&
          a.startColumnIndex! < b.endColumnIndex! &&
          b.startColumnIndex! < a.endColumnIndex!
        ),
        "Merged ranges must not overlap",
      );
    }
  assert.ok(
    requests.some(
      (r) =>
        r.addProtectedRange?.protectedRange?.unprotectedRanges?.length ===
        WORKBOOK_INPUTS.length,
    ),
  );
});
test("workbook assignments fail closed across shops and prevent path injection", () => {
  assert.throws(() => assertWorkbookLink("a", cfg, { shopId: "b" }));
  assert.throws(() => assertWorkbookLink("a", cfg, undefined));
  assert.throws(() =>
    assertWorkbookLink(
      "a",
      { spreadsheetId: "../other-shop" },
      { shopId: "a" },
    ),
  );
  assert.doesNotThrow(() => assertWorkbookLink("a", cfg, { shopId: "a" }));
});

test("collection phone concatenation expands across every filtered row", () => {
  assert(
    lookupFormulas(300).printable.includes(
      "ARRAYFORMULA(CHOOSECOLS(printRows,3)",
    ),
  );
});
