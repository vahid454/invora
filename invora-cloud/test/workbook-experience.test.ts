import { test } from "node:test";
import assert from "node:assert/strict";
import { ledgerWorkbookGrids } from "../src/workbook-ledger.js";
import {
  advancedLookup,
  statementFormulas,
} from "../src/workbook-experience.js";
import {
  lookupFormulas,
  workbookUpdate,
  WORKBOOK_INPUTS,
} from "../src/workbook-layout.js";
import { readableWorkbook } from "../src/workbook-projection.js";
const snap: any = {
  revision: 1,
  exportedAtUtc: "2026-12-06T00:00:00Z",
  collections: {
    config: [{ id: "business", tradeName: "Shop" }],
    branches: [
      { id: "one", name: "One" },
      { id: "two", name: "Two" },
    ],
    parties: [
      { id: "a", type: "Customer", name: "Same name", phone: "9876500001" },
      { id: "b", type: "Customer", name: "Same name", phone: "9876500001" },
      { id: "c", type: "Customer", name: "No history" },
    ],
    accounts: [
      { partyId: "a", branchId: "one", netBalance: "200" },
      { partyId: "a", branchId: "two", netBalance: "100" },
      { partyId: "b", branchId: "one", netBalance: "0" },
    ],
    ledger: [
      {
        id: "older",
        partyId: "a",
        branchId: "one",
        businessDate: "2024-01-01",
        debit: "300",
        credit: "0",
        sourceOriginalAmount: "500",
        sourceReceivedAmount: "200",
      },
      {
        id: "paid",
        partyId: "a",
        branchId: "one",
        businessDate: "2024-06-01",
        debit: "0",
        credit: "300",
      },
      {
        id: "new",
        partyId: "a",
        branchId: "one",
        businessDate: "2025-06-06",
        debit: "200",
        credit: "0",
      },
      {
        id: "other-branch",
        partyId: "a",
        branchId: "two",
        businessDate: "2025-07-07",
        debit: "100",
        credit: "0",
      },
      {
        id: "settled-give",
        partyId: "b",
        branchId: "one",
        businessDate: "2024-01-01",
        debit: "50",
        credit: "0",
      },
      {
        id: "settled-paid",
        partyId: "b",
        branchId: "one",
        businessDate: "2024-01-02",
        debit: "0",
        credit: "50",
      },
    ],
  },
};
test("statement retains settled history, distinguishes identical customers and preserves net opening balance", () => {
  const g = ledgerWorkbookGrids(snap),
    people = g["Customer Index"].slice(1),
    a = g["Ledger Trace"].slice(1).filter((r) => r[10] === "a");
  assert.equal(people.length, 2);
  assert.notEqual(people[0][0], people[1][0]);
  assert.deepEqual(
    a.map((r) => r[6]),
    [300, 0, 200, 300],
  );
  assert.deepEqual(
    a.map((r) => r[13]),
    [300, 0, 200, 100],
  );
  assert.deepEqual(a[0].slice(3, 7), ["Opening / old due", 300, 0, 300]);
  assert.equal(a[0][11], 500);
  assert.equal(a[0][12], 200);
  assert.equal(people.find((r) => r[1] === "a")?.[5], 300);
  assert.equal(
    g["Ledger Trace"].slice(1).filter((r) => r[10] === "b").length,
    2,
  );
});
test("enhanced formulas are balanced, exact-customer scoped and keep running balances before filters", () => {
  const base = lookupFormulas(200),
    advanced = advancedLookup(base, 20, 200),
    statement = statementFormulas(500, 20, 20, 1200);
  for (const f of [...Object.values(advanced), ...Object.values(statement)]) {
    let n = 0;
    for (const c of f.replace(/"(?:""|[^"])*"/g, "")) {
      if (c === "(") n++;
      if (c === ")") n--;
      assert(n >= 0, f);
    }
    assert.equal(n, 0, f);
  }
  assert(advanced.matches.includes("Receivables!Q2:Q200="));
  assert(advanced.matches.includes("Promises overdue"));
  assert(advanced.shown.includes("ARRAYFORMULA"));
  assert(advanced.error.includes("Choose the customer again"));
  assert(statement.matches.includes("'Ledger Trace'!K2:K500="));
  assert(statement.shown.includes("IF(OR("));
  assert(statement.shown.includes(",7,14)"));
  assert(statement.caption.includes("History differs from account"));
});
test("enhanced refresh keeps all user inputs, protects complete merged controls and survives empty shops", () => {
  for (const data of [snap, { revision: 0, collections: {} }]) {
    const grids = readableWorkbook(data, "owner@example.test");
    const names = [
      ...Object.keys(grids),
      "Dashboard",
      "LenDen Lookup",
      "Customer Statement",
      "Recovery Print",
    ];
    const meta = names.map((title, i) => ({
      properties: {
        title,
        sheetId: 10 + i,
        gridProperties: { rowCount: 2000, columnCount: 40 },
      },
    }));
    const requests = workbookUpdate(
      grids,
      meta,
      {
        spreadsheetId: "valid_spreadsheet_identifier_123",
        linkedOwnerEmail: "owner@example.test",
      },
      data,
    );
    for (const name of ["LenDen Lookup", "Customer Statement"]) {
      const id = meta.find((s) => s.properties.title === name)!.properties
        .sheetId;
      const inputs =
        name === "LenDen Lookup"
          ? WORKBOOK_INPUTS
          : ["B5", "E5", "B6", "H6", "B7", "E7"];
      for (const a of inputs)
        assert(
          !requests.some(
            (r) =>
              r.updateCells?.start?.sheetId === id &&
              (r.updateCells.rows ?? []).some(
                (row, ri) =>
                  (r.updateCells!.start!.rowIndex ?? 0) + ri ===
                    Number(a.slice(1)) - 1 &&
                  (row.values ?? []).some(
                    (_v, ci) =>
                      (r.updateCells!.start!.columnIndex ?? 0) + ci ===
                      a.charCodeAt(0) - 65,
                  ),
              ),
          ),
          name + a,
        );
      const protection = requests.find(
        (r) => r.addProtectedRange?.protectedRange?.range?.sheetId === id,
      )?.addProtectedRange?.protectedRange;
      assert(protection?.unprotectedRanges?.length);
      if (name === "LenDen Lookup")
        assert(
          protection?.unprotectedRanges?.some(
            (r) =>
              r.startRowIndex === 2 &&
              r.startColumnIndex === 1 &&
              r.endColumnIndex === 6,
          ),
        );
    }
    assert(!JSON.stringify(requests).includes("Receivables!I2:I1"));
  }
});

test("shop dashboard leads with stock; recovery export is seven columns, filtered and does not repeat headers", () => {
  const grids = readableWorkbook(snap, "owner@example.test");
  const requests = workbookUpdate(
    grids,
    [],
    { spreadsheetId: "valid_spreadsheet_identifier_123" },
    snap,
  );
  const id = (name: string) =>
    requests.find((r) => r.addSheet?.properties?.title === name)!.addSheet!
      .properties!.sheetId;
  const writes = (name: string) =>
    requests.filter((r) => r.updateCells?.start?.sheetId === id(name));
  const dashboard = writes("Dashboard").map((r) =>
    JSON.stringify(r.updateCells),
  );
  assert(dashboard.some((r) => r.includes("DEVICES AVAILABLE")));
  // The final dashboard replacement must clear old financial cards first.
  const clearIndex = requests.findLastIndex(
    (r) =>
      r.updateCells?.range?.sheetId === id("Dashboard") &&
      r.updateCells?.rows?.length === 0,
  );
  const final = requests.slice(clearIndex);
  assert(!JSON.stringify(final).includes("TOTAL TO COLLECT"));
  const printLink =
    final.find(
      (r) =>
        r.updateCells?.start?.sheetId === id("Recovery Print") &&
        r.updateCells?.start?.rowIndex === 1,
    )?.updateCells?.rows?.[0]?.values?.[0]?.userEnteredValue?.formulaValue ??
    "";
  assert(requests.some(r=>r.updateSheetProperties?.properties?.sheetId===id("Recovery Print") && r.updateSheetProperties.properties.gridProperties?.frozenRowCount===0));
  assert(printLink.includes("fzr=false"));
  assert(printLink.includes("c2=7"));
  assert(printLink.includes(`gid=${id("Recovery Print")}`));
  assert(printLink.includes("COUNT('Recovery Print'!F5:F"));
  assert(
    lookupFormulas(200).printable.includes("CHOOSECOLS(printRows,7,8,9,11)"),
  );
  assert(!lookupFormulas(200).printable.includes("7,8,9,6,11"));
  const header = writes("Recovery Print")
    .find((r) => r.updateCells?.start?.rowIndex === 3)
    ?.updateCells?.rows?.[0]?.values?.map(
      (c) => c.userEnteredValue?.stringValue,
    );
  assert.deepEqual(header?.slice(0, 7), [
    "Original date",
    "Customer",
    "Phone",
    "Original ₹",
    "Received / adjusted ₹",
    "Remaining ₹",
    "Notes",
  ]);
  assert(
    requests.some(
      (r) =>
        r.updateBorders?.range?.sheetId === id("LenDen Lookup") &&
        r.updateBorders.innerHorizontal &&
        r.updateBorders.innerVertical,
    ),
  );
});

test('lookup and recovery use real display dates and numeric page-size normalization',()=>{
 const data=readableWorkbook(snap,'owner@example.test');
 const requests=workbookUpdate(data,[],{spreadsheetId:'valid_spreadsheet_identifier_123'},snap);
 const id=(name:string)=>requests.find(r=>r.addSheet?.properties?.title===name)!.addSheet!.properties!.sheetId;
 const rendered=requests.filter(r=>r.updateCells?.start?.sheetId===id('LenDen Lookup')).flatMap(r=>(r.updateCells?.rows??[]).flatMap(row=>(row.values??[]).map(c=>c.userEnteredValue?.formulaValue??'')));
 assert(requests.some(r=>r.updateSpreadsheetProperties?.properties?.locale==='en_GB'));
 assert(rendered.some(f=>f.includes('VALUE($E$7)')));assert(rendered.some(f=>f.includes('DATEVALUE(sourceDay)')));
 assert(requests.some(r=>r.repeatCell?.range?.sheetId===id('Recovery Print')&&r.repeatCell.cell?.userEnteredFormat?.numberFormat?.pattern==='dd/mm/yyyy'));
 assert(requests.some(r=>r.updateDimensionProperties?.range?.sheetId===id('LenDen Lookup')&&r.updateDimensionProperties.range.endIndex===112&&Number(r.updateDimensionProperties.properties?.pixelSize)>=36));
});
