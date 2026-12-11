import {
  normalizedSheetDay,
  sheetDayColumn,
  presentationDate,
} from "./date-presentation.js";
import type { sheets_v4 } from "googleapis";
import type { Row } from "./core.js";
import type { Grid } from "./workbook-business.js";

const teal = { red: 0.08, green: 0.25, blue: 0.27 },
  mint = { red: 0.91, green: 0.97, blue: 0.95 },
  gray = { red: 0.94, green: 0.95, blue: 0.95 },
  white = { red: 1, green: 1, blue: 1 },
  ink = { red: 0.09, green: 0.14, blue: 0.2 },
  amber = { red: 1, green: 0.96, blue: 0.86 };
export const COLLECTION_PRESETS = [
  "All pending",
  "Promises overdue",
  "Contact due",
  "No promise",
  "Older than 90 days",
  "Older than 365 days",
];
export const STATEMENT_INPUTS = ["B5", "E5", "B6", "H6", "B7", "E7"];
const normalized = normalizedSheetDay;
export function selectedCustomer(
  indexEnd: number,
  cell = "'LenDen Lookup'!$B$3",
) {
  return `IFNA(XLOOKUP(${cell},'Customer Index'!A2:A${Math.max(2, indexEnd)},'Customer Index'!B2:B${Math.max(2, indexEnd)},"",0),"")`;
}
export function advancedLookup(base: Row, indexEnd: number, lastRow: number) {
  const end = Math.max(2, lastRow),
    r = (c: string) => `Receivables!${c}2:${c}${end}`,
    selected = selectedCustomer(indexEnd, "$B$3"),
    all = `ROW(${r("A")})>0`;
  // Google Sheets SWITCH can collapse a range-valued choice to one row.
  // Arithmetic masks keep every FILTER condition the same height as its source.
  const preset = `ARRAYFORMULA((N(OR($H$3="",$H$3="All pending"))*(${all})+N($H$3="Promises overdue")*(${r("N")}<>"")*(${r("N")}<TEXT(TODAY(),"yyyy-mm-dd"))+N($H$3="Contact due")*(${r("O")}<>"")*(${r("O")}<=TEXT(TODAY(),"yyyy-mm-dd"))+N($H$3="No promise")*(${r("N")}="")+N($H$3="Older than 90 days")*(${r("A")}<TEXT(TODAY()-90,"yyyy-mm-dd"))+N($H$3="Older than 365 days")*(${r("A")}<TEXT(TODAY()-365,"yyyy-mm-dd")))>0)`;

  const error = base.error.replace(
    'TRUE,"")',
    `AND($B$3<>"",${selected}=""),"Choose the customer again; the saved name / phone may have changed",AND($H$3<>"",ISNA(MATCH($H$3,{${COLLECTION_PRESETS.map((p) => '"' + p + '"').join(",")}},0))),"Choose a valid collection focus",TRUE,"")`,
  );
  const matches = base.matches.replace(
    `${r("I")}>0,`,
    `${r("I")}>0,IF($B$3="",${all},${r("Q")}=${selected}),${preset},`,
  );
  const shown = `=IF($A$8<>"","Fix filters above",IF($I$10=0,"No matching dues. Clear optional filters or choose another customer.",IF($B$7>$L$10,"Choose a page from 1 to "&$L$10,LET(pageRows,CHOOSEROWS($U$13:$AL$${base.out},SEQUENCE(MIN($E$7,$I$10-($B$7-1)*$E$7),1,($B$7-1)*$E$7+1)),HSTACK(${sheetDayColumn("CHOOSECOLS(pageRows,1)")},CHOOSECOLS(pageRows,2),ARRAYFORMULA(CHOOSECOLS(pageRows,3)&IF(CHOOSECOLS(pageRows,4)="",""," / "&CHOOSECOLS(pageRows,4))),CHOOSECOLS(pageRows,7,8,9),MAP(CHOOSECOLS(pageRows,1),LAMBDA(originalDay,IFERROR(MAX(0,TODAY()-DATEVALUE(originalDay)),""))),CHOOSECOLS(pageRows,11,10,6,12,13,5),${sheetDayColumn("CHOOSECOLS(pageRows,14)")},${sheetDayColumn("CHOOSECOLS(pageRows,15)")},CHOOSECOLS(pageRows,16))))))`;
  return { error, matches, shown };
}
export function statementFormulas(
  traceEnd: number,
  indexEnd: number,
  accountEnd: number,
  out: number,
) {
  const end = Math.max(2, traceEnd),
    aEnd = Math.max(2, accountEnd),
    r = (c: string) => `'Ledger Trace'!${c}2:${c}${end}`,
    selected = selectedCustomer(indexEnd),
    branch = "'LenDen Lookup'!$H$7",
    allBranch = `OR(${branch}="",${branch}="All branches")`,
    branchMatch = `IF(${allBranch},ROW(${r("A")})>0,${r("J")}=${branch})`;
  const from = normalized("$B$5"),
    to = normalized("$E$5");
  const error = `=IFS('LenDen Lookup'!$B$3="","Choose a customer in LenDen Lookup to trace their complete account",${selected}="","Choose the customer again in LenDen Lookup",OR(${from}="INVALID",${to}="INVALID"),"Enter valid original dates",AND($B$5<>"",$E$5<>"",${from}>${to}),"From date must be before To date",OR(NOT(ISNUMBER($B$7)),$B$7<1,MOD($B$7,1)<>0),"Page must be a positive whole number",NOT(OR($E$7=20,$E$7=50,$E$7=100)),"Choose 20, 50 or 100 rows",AND($H$6<>"",ISNA(MATCH($H$6,{"All movements","Give / added","Receive / reduced","Opening / old due"},0))),"Choose a valid movement filter",TRUE,"")`;
  const search = `IF(TRIM($B$6)="",ROW(${r("A")})>0,BYROW(ARRAYFORMULA(${r("H")}&" "&${r("I")}&" "&${r("D")}),LAMBDA(traceText,MIN(ARRAYFORMULA(N(ISNUMBER(FIND(SPLIT(LOWER(TRIM($B$6))," "),LOWER(traceText)))))))))`;
  const matches = `=IF($A$8<>"","",IFNA(FILTER('Ledger Trace'!A2:O${end},${r("K")}=${selected},${branchMatch},IF($B$5="",ROW(${r("A")})>0,${r("A")}>=${from}),IF($E$5="",ROW(${r("A")})>0,${r("A")}<=${to}),${search},IF($H$6="Give / added",${r("E")}>0,IF($H$6="Receive / reduced",${r("F")}>0,IF($H$6="Opening / old due",${r("D")}="Opening / old due",ROW(${r("A")})>0)))),""))`;
  const shown = `=IF($A$8<>"",$A$8,IF($I$10=0,"No matching movements. Clear optional filters to see full history.",IF($B$7>$L$10,"Choose a page from 1 to "&$L$10,LET(tracePage,CHOOSEROWS($U$13:$AI$${out},SEQUENCE(MIN($E$7,$I$10-($B$7-1)*$E$7),1,($B$7-1)*$E$7+1)),HSTACK(${sheetDayColumn("CHOOSECOLS(tracePage,1)")},CHOOSECOLS(tracePage,4,5,6,IF(${allBranch},7,14),12,13,8,9,10))))))`;
  const current = `IF(${selected}="",0,IF(${allBranch},SUMIF('Account Index'!A2:A${aEnd},${selected},'Account Index'!C2:C${aEnd}),SUMIFS('Account Index'!C2:C${aEnd},'Account Index'!A2:A${aEnd},${selected},'Account Index'!B2:B${aEnd},${branch})))`;
  const opening = `=IF(OR($A$8<>"",$B$5=""),0,IFNA(SUM(FILTER(${r("E")},${r("K")}=${selected},${branchMatch},${r("A")}<${from})),0)-IFNA(SUM(FILTER(${r("F")},${r("K")}=${selected},${branchMatch},${r("A")}<${from})),0))`;
  const ledgerNet = `IFNA(SUM(FILTER(${r("E")},${r("K")}=${selected},${branchMatch})),0)-IFNA(SUM(FILTER(${r("F")},${r("K")}=${selected},${branchMatch})),0)`;
  const caption = `=IF(${selected}="","Select a customer using the highlighted selector in LenDen Lookup","Current account balance ₹ "&TEXT(${current},"#,##0.00")&" · "&IF(${allBranch},"All branches",${branch})&" · "&IF(ABS((${ledgerNet})-(${current}))<0.005,"History reconciles","History differs from account — review in Invora"))`;
  return { error, matches, shown, opening, caption };
}
export function enhanceWorkbook(
  requests: sheets_v4.Schema$Request[],
  props: Map<string, sheets_v4.Schema$SheetProperties>,
  meta: sheets_v4.Schema$Sheet[],
  cfg: Row,
  snap: Row,
  grids: Record<string, Grid>,
  base: Row,
) {
  const id = (name: string) => props.get(name)!.sheetId!;
  const range = (
    name: string,
    rs: number,
    re: number,
    cs: number,
    ce: number,
  ) => ({
    sheetId: id(name),
    startRowIndex: rs,
    endRowIndex: re,
    startColumnIndex: cs,
    endColumnIndex: ce,
  });
  const literal = (v: unknown) => ({
    userEnteredValue:
      typeof v === "number"
        ? { numberValue: v }
        : { stringValue: String(v ?? "") },
  });
  const write = (
    name: string,
    row: number,
    col: number,
    values: unknown[][],
    formulas = false,
  ) =>
    requests.push({
      updateCells: {
        start: { sheetId: id(name), rowIndex: row, columnIndex: col },
        rows: values.map((r) => ({
          values: r.map((v) =>
            formulas
              ? { userEnteredValue: { formulaValue: String(v) } }
              : literal(v),
          ),
        })),
        fields: "userEnteredValue",
      },
    });
  const fx = (name: string, row: number, col: number, formula: string) =>
    write(name, row, col, [[formula]], true);
  const fmt = (
    name: string,
    rs: number,
    re: number,
    cs: number,
    ce: number,
    style: sheets_v4.Schema$CellFormat,
  ) =>
    requests.push({
      repeatCell: {
        range: range(name, rs, re, cs, ce),
        cell: { userEnteredFormat: style },
        fields: "userEnteredFormat",
      },
    });
  const merge = (name: string, r: number, cs: number, ce: number) =>
    requests.push({
      mergeCells: {
        range: range(name, r, r + 1, cs, ce),
        mergeType: "MERGE_ALL",
      },
    });
  const widths = (name: string, sizes: number[]) =>
    sizes.forEach((px, i) =>
      requests.push({
        updateDimensionProperties: {
          range: {
            sheetId: id(name),
            dimension: "COLUMNS",
            startIndex: i,
            endIndex: i + 1,
          },
          properties: { pixelSize: px },
          fields: "pixelSize",
        },
      }),
    );
  const validate = (
    name: string,
    cell: string,
    choices: string[],
    isRange = false,
  ) => {
    const rs = Number(cell.slice(1)) - 1,
      cs = cell.charCodeAt(0) - 65;
    requests.push({
      setDataValidation: {
        range: range(name, rs, rs + 1, cs, cs + 1),
        rule: {
          condition: {
            type: isRange ? "ONE_OF_RANGE" : "ONE_OF_LIST",
            values: choices.map((v) => ({ userEnteredValue: v })),
          },
          strict: true,
          showCustomUi: true,
        },
      },
    });
    fmt(name, rs, rs + 1, cs, cs + 1, {
      backgroundColor: mint,
      textFormat: { fontSize: 11, foregroundColor: teal, bold: true },
    });
  };
  const indexEnd = grids["Customer Index"].length,
    traceEnd = grids["Ledger Trace"].length,
    accountEnd = grids["Account Index"].length,
    statementOut = Math.max(base.out, traceEnd + 13);
  const a = advancedLookup(base, indexEnd, grids.Receivables.length),
    statement = statementFormulas(traceEnd, indexEnd, accountEnd, statementOut);
  const oldControls = (
    meta.find((s) => s.properties?.title === "LenDen Lookup")
      ?.protectedRanges ?? []
  ).some((p) =>
    (p.unprotectedRanges ?? []).some(
      (r) => r.startRowIndex === 3 && r.startColumnIndex === 8,
    ),
  );
  if (oldControls) {
    requests.push(
      { unmergeCells: { range: range("LenDen Lookup", 3, 4, 8, 16) } },
      { unmergeCells: { range: range("LenDen Lookup", 5, 6, 10, 16) } },
    );
    for (const [sr, sc, dr, dc] of [
      [3, 8, 2, 1],
      [5, 10, 2, 7],
    ])
      requests.push({
        copyPaste: {
          source: range("LenDen Lookup", sr, sr + 1, sc, sc + 1),
          destination: range("LenDen Lookup", dr, dr + 1, dc, dc + 1),
          pasteType: "PASTE_VALUES",
        },
      });
    for (const [row, start, end] of [
      [3, 7, 16],
      [5, 9, 16],
    ]) {
      requests.push({
        updateCells: {
          range: range("LenDen Lookup", row, row + 1, start, end),
          rows: [],
          fields: "userEnteredValue",
        },
      });
      fmt("LenDen Lookup", row, row + 1, start, end, {
        backgroundColor: white,
        textFormat: { fontFamily: "Arial", fontSize: 11, foregroundColor: ink },
      });
    }
  }
  write("LenDen Lookup", 3, 7, [[""]]);
  write("LenDen Lookup", 5, 9, [[""]]);
  fmt("LenDen Lookup", 3, 4, 8, 16, {
    backgroundColor: white,
    textFormat: { fontFamily: "Arial", fontSize: 11, foregroundColor: ink },
  });
  fmt("LenDen Lookup", 5, 6, 10, 16, {
    backgroundColor: white,
    textFormat: { fontFamily: "Arial", fontSize: 11, foregroundColor: ink },
  });
  // Refresh only generated values. Existing shared lookup inputs and statement inputs are never rewritten.
  fx("LenDen Lookup", 7, 0, a.error);
  fx("LenDen Lookup", 12, 20, a.matches);
  fx("LenDen Lookup", 12, 0, a.shown);
  write("LenDen Lookup", 2, 0, [["Customer"]]);
  write("LenDen Lookup", 2, 6, [["Focus"]]);
  requests.push(
    { unmergeCells: { range: range("LenDen Lookup", 2, 3, 1, 6) } },
    { unmergeCells: { range: range("LenDen Lookup", 2, 3, 7, 9) } },
  );
  merge("LenDen Lookup", 2, 1, 6);
  merge("LenDen Lookup", 2, 7, 9);
  validate(
    "LenDen Lookup",
    "B3",
    [`='Customer Index'!A2:A${Math.max(2, indexEnd)}`],
    true,
  );
  validate("LenDen Lookup", "H3", COLLECTION_PRESETS);
  write("LenDen Lookup", 10, 0, [
    [
      "Each row is one original advance / invoice due. Received / adjusted includes historical receipts or credits. Clear Customer and Focus to return to all dues.",
    ],
  ]);
  write("LenDen Lookup", 11, 0, [
    [
      "Original date",
      "Customer",
      "Contact numbers",
      "Original ₹",
      "Received / adjusted ₹",
      "Remaining ₹",
      "Age (days)",
      "Notes",
      "Reference",
      "Address",
      "Branch",
      "Contact status",
      "Supporting contact",
      "Promise",
      "Next contact",
      "Outcome",
    ],
  ]);
  widths(
    "LenDen Lookup",
    [
      120, 225, 220, 120, 140, 130, 85, 520, 145, 220, 120, 110, 170, 110, 110,
      150,
    ],
  );
  fmt("LenDen Lookup", 12, base.out, 0, 16, {
    textFormat: { fontFamily: "Arial", fontSize: 10, foregroundColor: ink },
    wrapStrategy: "WRAP",
    verticalAlignment: "TOP",
    numberFormat: { type: "TEXT" },
  });
  fmt("LenDen Lookup", 12, base.out, 3, 6, {
    numberFormat: { type: "NUMBER", pattern: "#,##0.00" },
    horizontalAlignment: "RIGHT",
    textFormat: { fontSize: 11, foregroundColor: teal, bold: true },
    backgroundColor: mint,
  });
  fmt("LenDen Lookup", 12, base.out, 6, 7, {
    numberFormat: { type: "NUMBER", pattern: "0" },
    horizontalAlignment: "RIGHT",
  });
  requests.push({
    unmergeCells: { range: range("LenDen Lookup", 8, 10, 0, 10) },
  });
  for (const [start, end] of [
    [0, 3],
    [3, 6],
    [6, 8],
    [8, 10],
  ])
    for (const row of [8, 9]) merge("LenDen Lookup", row, start, end);
  for (const [start, end] of [
    [0, 3],
    [3, 6],
    [6, 8],
  ])
    fmt("LenDen Lookup", 9, 10, start, end, {
      numberFormat: { type: "NUMBER", pattern: "#,##0.00" },
      horizontalAlignment: "RIGHT",
      textFormat: {
        fontFamily: "Arial",
        fontSize: 18,
        bold: true,
        foregroundColor: teal,
      },
    });
  // Statement follows the exact selected account and branch. Running balances are computed before period or note filters.

  requests.push({
    updateSheetProperties: {
      properties: {
        sheetId: id("Customer Statement"),
        gridProperties: {
          rowCount: Math.max(1020, statementOut + 20),
          columnCount: 40,
          frozenRowCount: 12,
          hideGridlines: true,
        },
      },
      fields: "gridProperties",
    },
  });
  fmt("Customer Statement", 0, statementOut, 0, 16, {
    textFormat: { fontFamily: "Arial", fontSize: 10, foregroundColor: ink },
    verticalAlignment: "TOP",
    wrapStrategy: "WRAP",
  });
  requests.push({
    unmergeCells: { range: range("Customer Statement", 0, 12, 0, 16) },
  });
  for (const row of [0, 1, 2, 7, 10]) merge("Customer Statement", row, 0, 12);
  merge("Customer Statement", 5, 1, 6);
  write("Customer Statement", 0, 0, [
    [
      `${(snap.collections?.config ?? []).find((r: Row) => r.id === "business")?.tradeName ?? "Invora"} · Customer statement`,
    ],
  ]);
  write("Customer Statement", 1, 0, [
    [
      "Select Customer and Branch in LenDen Lookup. This statement includes settled advances, receipts, invoices and reversals. Positive balance = lena hai; negative = shop owes.",
    ],
  ]);
  fx("Customer Statement", 2, 0, statement.caption);
  fx(
    "Customer Statement",
    3,
    0,
    `=HYPERLINK("#gid=${id("LenDen Lookup")}&range=B3","← Choose / change customer in LenDen Lookup")`,
  );
  merge("Customer Statement", 3, 0, 4);
  merge("Customer Statement", 3, 4, 12);
  fx("Customer Statement", 3, 4, `='LenDen Lookup'!B3`);
  fmt("Customer Statement", 3, 4, 4, 12, {
    textFormat: {
      fontFamily: "Arial",
      fontSize: 13,
      bold: true,
      foregroundColor: teal,
    },
    wrapStrategy: "WRAP",
  });
  write("Customer Statement", 4, 0, [["Date from"]]);
  write("Customer Statement", 4, 3, [["To"]]);
  write("Customer Statement", 5, 0, [["Search note / reference"]]);
  write("Customer Statement", 5, 6, [["Movement"]]);
  write("Customer Statement", 6, 0, [["Page"]]);
  write("Customer Statement", 6, 3, [["Rows"]]);
  validate("Customer Statement", "H6", [
    "All movements",
    "Give / added",
    "Receive / reduced",
    "Opening / old due",
  ]);
  validate("Customer Statement", "E7", ["20", "50", "100"]);
  for (const cell of STATEMENT_INPUTS) {
    const r = Number(cell.slice(1)) - 1,
      c = cell.charCodeAt(0) - 65;
    fmt("Customer Statement", r, r + 1, c, c + 1, {
      backgroundColor: mint,
      textFormat: { fontSize: 11, foregroundColor: teal, bold: true },
    });
  }
  if (!meta.some((s) => s.properties?.title === "Customer Statement")) {
    write("Customer Statement", 6, 1, [[1]]);
    write("Customer Statement", 6, 4, [[20]]);
  }
  fx("Customer Statement", 7, 0, statement.error);
  write("Customer Statement", 8, 0, [
    [
      "Balance before date",
      "",
      "",
      "Added shown",
      "",
      "",
      "Reduced shown",
      "",
      "Entries",
      "",
      "",
      "Pages",
    ],
  ]);
  fx("Customer Statement", 9, 0, statement.opening);
  fx("Customer Statement", 9, 3, `=SUM(Y13:Y${statementOut})`);
  fx("Customer Statement", 9, 6, `=SUM(Z13:Z${statementOut})`);
  fx("Customer Statement", 9, 8, `=COUNTIF(U13:U${statementOut},"?*")`);
  fx("Customer Statement", 9, 11, "=IFERROR(MAX(1,ROUNDUP(I10/E7,0)),1)");
  write("Customer Statement", 10, 0, [
    [
      "Balance after each entry uses complete history, before filters. Original source / prior receipts explain brought-forward dues; they are not additional cash movements.",
    ],
  ]);
  write("Customer Statement", 11, 0, [
    [
      "Date",
      "Movement",
      "Give / added ₹",
      "Receive / reduced ₹",
      "Balance after ₹",
      "Original source ₹",
      "Prior receipts ₹",
      "Reference",
      "Notes",
      "Branch",
    ],
  ]);
  fx("Customer Statement", 12, 20, statement.matches);
  fx("Customer Statement", 12, 0, statement.shown);
  widths(
    "Customer Statement",
    [100, 150, 115, 115, 125, 115, 115, 150, 300, 125, 80, 100],
  );
  fmt("Customer Statement", 0, 1, 0, 12, {
    backgroundColor: teal,
    textFormat: {
      fontFamily: "Arial",
      fontSize: 18,
      bold: true,
      foregroundColor: white,
    },
  });
  fmt("Customer Statement", 11, 12, 0, 10, {
    backgroundColor: gray,
    textFormat: { fontSize: 11, bold: true, foregroundColor: teal },
    wrapStrategy: "WRAP",
  });
  fmt("Customer Statement", 12, statementOut, 2, 7, {
    numberFormat: { type: "NUMBER", pattern: "#,##0.00;[Red]-#,##0.00" },
    horizontalAlignment: "RIGHT",
  });
  fmt("Customer Statement", 12, statementOut, 2, 3, {
    backgroundColor: { red: 1, green: 0.94, blue: 0.93 },
    numberFormat: { type: "NUMBER", pattern: "#,##0.00" },
    horizontalAlignment: "RIGHT",
  });
  fmt("Customer Statement", 12, statementOut, 3, 4, {
    backgroundColor: mint,
    numberFormat: { type: "NUMBER", pattern: "#,##0.00" },
    horizontalAlignment: "RIGHT",
  });
  requests.push(
    {
      updateDimensionProperties: {
        range: {
          sheetId: id("Customer Statement"),
          dimension: "COLUMNS",
          startIndex: 20,
          endIndex: 40,
        },
        properties: { hiddenByUser: true },
        fields: "hiddenByUser",
      },
    },
    {
      updateDimensionProperties: {
        range: {
          sheetId: id("Customer Statement"),
          dimension: "ROWS",
          startIndex: 0,
          endIndex: 12,
        },
        properties: { pixelSize: 34 },
        fields: "pixelSize",
      },
    },
  );
  // Shop-wide overview. Current positions and lifetime flows are deliberately separate.
  requests.push(
    { unmergeCells: { range: range("Dashboard", 0, 100, 0, 12) } },
    {
      updateCells: {
        range: range("Dashboard", 0, 100, 0, 12),
        rows: [],
        fields: "userEnteredValue",
      },
    },
  );
  widths("Dashboard", Array(12).fill(90));
  fmt("Dashboard", 0, 55, 0, 12, {
    backgroundColor: white,
    textFormat: { fontFamily: "Arial", fontSize: 11, foregroundColor: ink },
    wrapStrategy: "WRAP",
    verticalAlignment: "MIDDLE",
  });
  for (const row of [0, 1, 2, 10, 17, 25, 32, 37, 40])
    merge("Dashboard", row, 0, 12);
  write("Dashboard", 0, 0, [
    [
      `${(snap.collections?.config ?? []).find((r: Row) => r.id === "business")?.tradeName ?? "Invora"} · Shop overview`,
    ],
  ]);
  write("Dashboard", 1, 0, [
    [
      `Linked shop: ${cfg.linkedOwnerEmail ?? ""} · Saved revision ${snap.revision} · Refreshed ${presentationDate(snap.exportedAtUtc)}`,
    ],
  ]);
  write("Dashboard", 2, 0, [
    [
      "YOUR SHOP AT A GLANCE · Stock and balances are current. Sales and money movement are labelled lifetime totals.",
    ],
  ]);
  fmt("Dashboard", 0, 1, 0, 12, {
    backgroundColor: teal,
    textFormat: {
      fontFamily: "Arial",
      fontSize: 19,
      bold: true,
      foregroundColor: white,
    },
  });
  const metric = (key: string) =>
    `IFNA(VLOOKUP("${key}",Overview!A1:B100,2,FALSE),0)`;
  const cards: [string, string, boolean][] = [
    ["DEVICES AVAILABLE", "Devices in stock", false],
    ["ACCESSORY / QUANTITY UNITS", "Quantity items in stock", false],
    ["PRODUCT MODELS", "Product models", false],
    ["STOCK PURCHASE VALUE ₹", "Stock purchase value INR", true],
    ["LIFETIME NET SALES ₹", "Sales net of returns INR", true],
    ["LIFETIME COMPLETED INVOICES", "Completed invoices", false],
  ];
  cards.forEach(([label, key, currency], i) => {
    const row = 4 + Math.floor(i / 3) * 3,
      col = (i % 3) * 4;
    merge("Dashboard", row, col, col + 3);
    merge("Dashboard", row + 1, col, col + 3);
    write("Dashboard", row, col, [[label]]);
    fx("Dashboard", row + 1, col, `=${metric(key)}`);
    fmt("Dashboard", row, row + 2, col, col + 3, {
      backgroundColor: mint,
      textFormat: { fontSize: 10, bold: true, foregroundColor: teal },
      wrapStrategy: "WRAP",
      verticalAlignment: "MIDDLE",
    });
    fmt("Dashboard", row + 1, row + 2, col, col + 3, {
      backgroundColor: mint,
      textFormat: { fontSize: 19, bold: true, foregroundColor: teal },
      numberFormat: { type: "NUMBER", pattern: currency ? "#,##0.00" : "0" },
    });
  });
  const section = (row: number, label: string) => {
    write("Dashboard", row, 0, [[label]]);
    fmt("Dashboard", row, row + 1, 0, 12, {
      backgroundColor: gray,
      textFormat: { fontSize: 11, bold: true, foregroundColor: teal },
    });
  };
  section(10, "INVENTORY & PEOPLE · current positions");
  const position = [
    ["Brands", "Brands", "Categories", "Categories"],
    ["Customers", "Customers", "Active staff", "Active staff"],
    [
      "Open repairs",
      "Open repairs",
      "Completed purchases",
      "Lifetime purchases",
    ],
    [
      "Finance remaining INR",
      "Finance provider balance ₹",
      "Customer Dena hai INR",
      "Customer credit held ₹",
    ],
  ];
  position.forEach((items, i) => {
    for (let j = 0; j < 2; j++) {
      const row = 11 + i,
        col = j * 6,
        key = items[j * 2],
        label = items[j * 2 + 1];
      merge("Dashboard", row, col, col + 4);
      merge("Dashboard", row, col + 4, col + 6);
      write("Dashboard", row, col, [[label]]);
      fx("Dashboard", row, col + 4, `=${metric(key)}`);
      fmt("Dashboard", row, row + 1, col + 4, col + 6, {
        numberFormat: {
          type: "NUMBER",
          pattern: key.endsWith("INR") ? "#,##0.00" : "0",
        },
        horizontalAlignment: j === 0 ? "CENTER" : "RIGHT",
        textFormat: { bold: true, foregroundColor: teal, fontSize: 11 },
      });
    }
  });
  section(
    17,
    "MONEY MOVEMENT · lifetime recorded flows, not cash currently in the till",
  );
  [
    ["Recorded receipts INR", "Recorded receipts · excluding finance payouts"],
    ["Cash net movement INR", "Cash net · receipts − payouts − expenses"],
    ["UPI net movement INR", "UPI net · receipts − payouts − expenses"],
    ["Card net movement INR", "Card net · receipts − payouts − expenses"],
    ["Expenses INR", "Recorded expenses"],
  ].forEach(([key, label], i) => {
    const row = 18 + i;
    merge("Dashboard", row, 0, 8);
    merge("Dashboard", row, 8, 12);
    write("Dashboard", row, 0, [[label]]);
    fx("Dashboard", row, 8, `=${metric(key)}`);
    fmt("Dashboard", row, row + 1, 8, 12, {
      numberFormat: { type: "NUMBER", pattern: "#,##0.00;[Red]-#,##0.00" },
      horizontalAlignment: "RIGHT",
    });
  });
  section(25, "COLLECTIONS · current customer dues");
  const end = Math.max(2, grids.Receivables.length);
  [
    ["Remaining customer dues ₹", `=${metric("Customer Lena hai INR")}`],
    ["Open original entries", `=COUNT(Receivables!I2:I${end})`],
    [
      "Promises overdue · entries",
      `=SUM(ARRAYFORMULA(N(Receivables!N2:N${end}<>"")*N(Receivables!N2:N${end}<TEXT(TODAY(),"yyyy-mm-dd"))))`,
    ],
    [
      "Accounts excluded from calling",
      `=${metric("Accounts excluded from calling")}`,
    ],
  ].forEach(([label, value], i) => {
    const row = 26 + i;
    merge("Dashboard", row, 0, 8);
    merge("Dashboard", row, 8, 12);
    write("Dashboard", row, 0, [[label]]);
    fx("Dashboard", row, 8, value);
    fmt("Dashboard", row, row + 1, 8, 12, {
      numberFormat: { type: "NUMBER", pattern: i === 0 ? "#,##0.00" : "0" },
      horizontalAlignment: "RIGHT",
      textFormat: { fontSize: 11, foregroundColor: ink },
    });
  });
  section(32, "OPEN A SHOP REPORT");
  [
    ["Stock Register", "Sales Register", "Purchase Register"],
    ["Customer Directory", "Money Register", "Operations"],
    ["LenDen Lookup", "Customer Statement", "Recovery Print"],
  ].forEach((names, i) =>
    names.forEach((name, j) => {
      const row = 33 + i,
        col = j * 4;
      merge("Dashboard", row, col, col + 4);
      fx("Dashboard", row, col, `=HYPERLINK("#gid=${id(name)}","${name} →")`);
    }),
  );
  const printUrl = `https://docs.google.com/spreadsheets/d/${cfg.spreadsheetId}/export?format=pdf&gid=${id("Recovery Print")}&size=A4&portrait=false&fitw=true&sheetnames=false&gridlines=false&printtitle=false&fzr=false&c1=0&c2=7`;
  const printTarget = `"${printUrl}&r2="&MAX(5,4+COUNT('Recovery Print'!F5:F${base.out}))`;
  fx(
    "Dashboard",
    37,
    0,
    `=HYPERLINK("#gid=${id("Recovery Print")}","Open Recovery Print → A4 print / save")`,
  );
  write("Dashboard", 40, 0, [
    [
      "Use highlighted LenDen inputs to filter all matching entries. Recovery Print excludes flagged / unusable contacts. Post shop changes in Invora; generated report cells are protected.",
    ],
  ]);
  // Distinct, bordered records; never merge notes across rows or truncate them.
  const borders = {
    style: "SOLID",
    color: { red: 0.8, green: 0.85, blue: 0.84 },
  };
  const table = (name: string, start: number, end: number, columns: number) => {
    requests.push({
      updateBorders: {
        range: range(name, start, end, 0, columns),
        top: borders,
        bottom: borders,
        left: borders,
        right: borders,
        innerHorizontal: borders,
        innerVertical: borders,
      },
    });
    requests.push({
      repeatCell: {
        range: range(name, start + 1, end, 0, columns),
        cell: {
          userEnteredFormat: { wrapStrategy: "WRAP", verticalAlignment: "TOP" },
        },
        fields:
          "userEnteredFormat.wrapStrategy,userEnteredFormat.verticalAlignment",
      },
    });
  };
  table("LenDen Lookup", 11, 112, 16);
  table("Customer Statement", 11, 112, 10);
  table("Recovery Print", 3, Math.max(5, grids.Receivables.length + 4), 7);
  for (const name of [
    "Collections",
    "Customer Directory",
    "Stock Register",
    "Sales Register",
    "Purchase Register",
    "Money Register",
    "Operations",
  ]) {
    const grid = grids[name];
    if (!grid) continue;
    table(name, 0, Math.max(2, grid.length), grid[0].length);
    grid[0].forEach((heading, col) => {
      if (/note|item|description|issue/i.test(String(heading)))
        requests.push({
          updateDimensionProperties: {
            range: {
              sheetId: id(name),
              dimension: "COLUMNS",
              startIndex: col,
              endIndex: col + 1,
            },
            properties: { pixelSize: 320 },
            fields: "pixelSize",
          },
        });
    });
    requests.push({
      autoResizeDimensions: {
        dimensions: {
          sheetId: id(name),
          dimension: "ROWS",
          startIndex: 0,
          endIndex: Math.max(2, grid.length),
        },
      },
    });
  }
  // Recovery is a dedicated print sheet with no frozen rows; the PDF URL also disables repetition.
  fx(
    "Recovery Print",
    1,
    0,
    `=HYPERLINK(${printTarget},"PRINT A4 / SAVE PDF → · Only this Recovery Print tab · All matching eligible entries · Headings on first page")`,
  );
  requests.push({
    repeatCell: {
      range: range("Recovery Print", 4, base.out, 0, 7),
      cell: {
        userEnteredFormat: {
          wrapStrategy: "WRAP",
          verticalAlignment: "TOP",
          textFormat: { fontFamily: "Arial", fontSize: 12 },
        },
      },
      fields:
        "userEnteredFormat.wrapStrategy,userEnteredFormat.verticalAlignment,userEnteredFormat.textFormat",
    },
  });
  for (const name of ["LenDen Lookup", "Customer Statement", "Recovery Print"])
    requests.push({
      autoResizeDimensions: {
        dimensions: {
          sheetId: id(name),
          dimension: "ROWS",
          startIndex: name === "Recovery Print" ? 4 : 12,
          endIndex: name === "Customer Statement" ? statementOut : base.out,
        },
      },
    });
  requests.push({
    autoResizeDimensions: {
      dimensions: {
        sheetId: id("LenDen Lookup"),
        dimension: "ROWS",
        startIndex: 2,
        endIndex: 8,
      },
    },
  });
  // Useful return links on generated reports; source data is preserved.
  for (const name of ["LenDen Lookup", "Customer Statement"]) {
    fx(
      name,
      1,
      0,
      `=HYPERLINK("#gid=${id("Dashboard")}","← Dashboard · ${name === "Recovery Print" ? "All matching pages; flagged / unusable contacts excluded" : name === "Customer Statement" ? "Choose Customer / Branch in LenDen Lookup. Positive balance = lena hai" : "Search or choose a customer; post Give / Receive in Invora"}")`,
    );
  }
  const dateColumn = (name: string, start: number, end: number, col: number) =>
    requests.push({
      repeatCell: {
        range: range(name, start, end, col, col + 1),
        cell: {
          userEnteredFormat: {
            numberFormat: { type: "DATE", pattern: "dd/mm/yyyy" },
          },
        },
        fields: "userEnteredFormat.numberFormat",
      },
    });
  dateColumn("LenDen Lookup", 12, base.out, 0);
  dateColumn("LenDen Lookup", 12, base.out, 13);
  dateColumn("LenDen Lookup", 12, base.out, 14);
  dateColumn("Customer Statement", 12, statementOut, 0);
  dateColumn("Recovery Print", 4, base.out, 0);
  for (const name of ["LenDen Lookup", "Customer Statement"])
    for (const col of [1, 4]) dateColumn(name, 4, 5, col);
  for (const [name, row, cols] of [
    ["Recovery Print", 3, 7],
    ["LenDen Lookup", 11, 16],
  ] as const)
    requests.push({
      updateDimensionProperties: {
        range: {
          sheetId: id(name),
          dimension: "ROWS",
          startIndex: row,
          endIndex: row + 1,
        },
        properties: { pixelSize: 46 },
        fields: "pixelSize",
      },
    });
  // All selectable lookup pages fit the longest source note, including rows first revealed by 50/100.
  const noteRows = (grids.Receivables ?? []).slice(1);
  const lookupRowHeight = Math.max(
    36,
    ...noteRows.map(
      (r) => Math.ceil(String(r[10] ?? "").length / 65) * 16 + 12,
    ),
  );
  requests.push({
    updateDimensionProperties: {
      range: {
        sheetId: id("LenDen Lookup"),
        dimension: "ROWS",
        startIndex: 12,
        endIndex: 112,
      },
      properties: { pixelSize: lookupRowHeight },
      fields: "pixelSize",
    },
  });
  // Numeric dropdown text and pasted page sizes are normalized before validating or slicing.
  for (const request of requests) {
    const write = request.updateCells;
    if (
      !write ||
      ![id("LenDen Lookup"), id("Customer Statement")].includes(
        write.start?.sheetId!,
      )
    )
      continue;
    for (const row of write.rows ?? [])
      for (const cell of row.values ?? []) {
        const f = cell.userEnteredValue?.formulaValue;
        if (f)
          cell.userEnteredValue!.formulaValue = f
            .replace(/\$?E\$?7\b/g, "IFERROR(VALUE($E$7),0)")
            .replace(/\$?B\$?7\b/g, "IFERROR(VALUE($B$7),0)");
      }
  }
}
