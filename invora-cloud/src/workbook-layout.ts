import {
  isDateField,
  sheetDateNumber,
  normalizedSheetDay,
  sheetDayColumn,
} from "./date-presentation.js";
import { enhanceWorkbook } from "./workbook-experience.js";
import { hash, check, type Row } from "./core.js";
import type { sheets_v4 } from "googleapis";
import type { Grid } from "./workbook-business.js";
export const WORKBOOK_INPUTS = [
  "B4",
  "B3",
  "H3",
  "B5",
  "E5",
  "H5",
  "K5",
  "B6",
  "E6",
  "H6",
  "B7",
  "E7",
  "H7",
];
export const VISIBLE_TABS = [
  "Dashboard",
  "LenDen Lookup",
  "Customer Statement",
  "Recovery Print",
  "Collections",
  "Customer Directory",
  "Stock Register",
  "Sales Register",
  "Purchase Register",
  "Money Register",
  "Operations",
];
export function assertWorkbookLink(
  shopId: string,
  cfg: Row,
  link: Row | undefined,
) {
  check(
    typeof cfg.spreadsheetId === "string" &&
      /^[\w-]{20,100}$/.test(cfg.spreadsheetId),
    "Invalid workbook link.",
  );
  check(link?.shopId === shopId, "Workbook is not assigned to this shop.", 409);
}
/** Explicit cell types keep merchant text such as =IMPORTXML(...) inert. */
export function literalCell(value: unknown): sheets_v4.Schema$CellData {
  return {
    userEnteredValue:
      typeof value === "number"
        ? { numberValue: value }
        : typeof value === "boolean"
          ? { boolValue: value }
          : { stringValue: String(value ?? "") },
  };
}
const formula = (value: string): sheets_v4.Schema$CellData => ({
  userEnteredValue: { formulaValue: value },
});
const teal = { red: 0.08, green: 0.25, blue: 0.27 },
  mint = { red: 0.91, green: 0.97, blue: 0.95 },
  gray = { red: 0.94, green: 0.95, blue: 0.95 };
const text = { red: 0.09, green: 0.14, blue: 0.2 },
  white = { red: 1, green: 1, blue: 1 };
export function lookupFormulas(lastRow: number) {
  const end = Math.max(2, lastRow),
    out = Math.max(1000, lastRow + 13);
  const r = (c: string) => `Receivables!${c}2:${c}${end}`;
  const normalized = normalizedSheetDay;
  const from = normalized("$B$5"),
    to = normalized("$E$5");
  const error = `=IFS(OR(${from}="INVALID",${to}="INVALID"),"Enter valid original dates",AND($B$5<>"",$E$5<>"",${from}>${to}),"From date must be before To date",OR(AND($H$5<>"",OR(NOT(ISNUMBER($H$5)),$H$5<0)),AND($K$5<>"",OR(NOT(ISNUMBER($K$5)),$K$5<0))),"Amounts must be nonnegative numbers",AND(ISNUMBER($H$5),ISNUMBER($K$5),$H$5>$K$5),"Minimum must not exceed maximum",OR(NOT(ISNUMBER($B$7)),$B$7<1,MOD($B$7,1)<>0),"Page must be a positive whole number",NOT(OR($E$7=20,$E$7=50,$E$7=100)),"Choose 20, 50 or 100 rows",TRUE,"")`;
  // All tokens must match literally. Numeric-only pastes normalize +91/spaces.
  const words = 'SPLIT(LOWER(TRIM($B$4))," ")';
  const textMatch = `BYROW(${r("S")},LAMBDA(searchLine,MIN(ARRAYFORMULA(N(ISNUMBER(FIND(${words},searchLine)))))))`;
  const digits =
    'REGEXREPLACE(REGEXREPLACE(TRIM($B$4),"[^0-9]",""),"^91([0-9]{10})$","$1")';
  const numericMatch = `(ISNUMBER(FIND(${digits},${r("T")}))*(LEN(${digits})>0))`;
  const search = `IF(TRIM($B$4)="",ROW(${r("A")})>0,IF(REGEXMATCH(TRIM($B$4),"^[+0-9 ().-]+$"),${numericMatch},${textMatch}))`;

  const safe = `((${r("M")}="Clear")*(LEN(REGEXREPLACE(${r("C")},"[^0-9]",""))>=10)*(LEN(REGEXREPLACE(${r("C")},"[^0-9]",""))<=15))`;
  const baseMatches = `=IF($A$8<>"","",IFNA(SORT(FILTER(Receivables!A2:R${end},${r("I")}>0,${search},IF($B$5="",ROW(${r("A")})>0,${r("A")}>=${from}),IF($E$5="",ROW(${r("A")})>0,${r("A")}<=${to}),IF($H$5="",ROW(${r("A")})>0,${r("I")}>=$H$5),IF($K$5="",ROW(${r("A")})>0,${r("I")}<=$K$5),IF($B$6="Safe to contact",${safe},IF($B$6="Flagged only",${r("M")}<>"Clear",ROW(${r("A")})>0)),IF(OR($H$7="",$H$7="All branches"),ROW(${r("A")})>0,${r("L")}=$H$7)),SWITCH($E$6,"Customer",2,"Remaining",9,1),$H$6<>"Descending"),""))`;
  const shown = `=IF($A$8<>"","Fix filters above",IF($I$10=0,"No matching dues",IF($B$7>$L$10,"Choose a page from 1 to "&$L$10,CHOOSECOLS(CHOOSEROWS($U$13:$AL$${out},SEQUENCE(MIN($E$7,$I$10-($B$7-1)*$E$7),1,($B$7-1)*$E$7+1)),1,2,3,4,7,8,9,10,11,6,12,13,5,14,15,16))))`;
  const helper = `'LenDen Lookup'!U13:AL${out}`;
  const rem = `'LenDen Lookup'!AC13:AC${out}`,
    status = `'LenDen Lookup'!AG13:AG${out}`;
  const phones = `'LenDen Lookup'!W13:W${out}`;
  const printable = `=IF('LenDen Lookup'!A8<>"","Fix filters on LenDen Lookup",IFNA(LET(printRows,FILTER(${helper},${rem}>0,${status}="Clear",LEN(REGEXREPLACE(${phones},"[^0-9]",""))>=10,LEN(REGEXREPLACE(${phones},"[^0-9]",""))<=15),HSTACK(${sheetDayColumn("CHOOSECOLS(printRows,1)")},CHOOSECOLS(printRows,2),ARRAYFORMULA(CHOOSECOLS(printRows,3)&IF(CHOOSECOLS(printRows,4)="",""," / "&CHOOSECOLS(printRows,4))),CHOOSECOLS(printRows,7,8,9,11))),"No eligible collection entries"))`;

  return { error, matches: baseMatches, shown, printable, out };
}

/** One atomic data/formula publication. Dashboard inputs are never included in refresh writes. */
export function workbookUpdate(
  grids: Record<string, Grid>,
  meta: sheets_v4.Schema$Sheet[],
  cfg: Row,
  snap: Row,
  interactive = true,
): sheets_v4.Schema$Request[] {
  const requests: sheets_v4.Schema$Request[] = [
      {
        updateSpreadsheetProperties: {
          properties: { timeZone: "Asia/Kolkata", locale: "en_GB" },
          fields: "timeZone,locale",
        },
      },
    ],
    props = new Map(meta.map((s) => [s.properties!.title!, s.properties!]));
  const ids = new Set(meta.map((s) => s.properties!.sheetId!));
  const names = [
    ...Object.keys(grids),
    ...(interactive
      ? ["Dashboard", "LenDen Lookup", "Customer Statement", "Recovery Print"]
      : []),
  ];
  for (const name of names)
    if (!props.has(name)) {
      let id = parseInt(hash(name).slice(0, 7), 16);
      while (ids.has(id)) id++;
      ids.add(id);
      const p = {
        sheetId: id,
        title: name,
        gridProperties: {
          rowCount: Math.max(1000, (grids[name]?.length ?? 0) + 20),
          columnCount: Math.max(
            40,
            ...(grids[name] ?? []).map((r) => r.length),
          ),
        },
      };
      requests.push({ addSheet: { properties: p } });
      props.set(name, p);
    }
  // Remove only generated dashboard merges before any legacy-layout writes.
  // This keeps subsequent refreshes safe after the compact dashboard has been published.
  if (interactive)
    requests.push({
      unmergeCells: {
        range: {
          sheetId: props.get("Dashboard")!.sheetId,
          startRowIndex: 0,
          endRowIndex: 100,
          startColumnIndex: 0,
          endColumnIndex: 12,
        },
      },
    });
  const write = (
    name: string,
    row: number,
    column: number,
    cells: sheets_v4.Schema$CellData[][],
  ) =>
    requests.push({
      updateCells: {
        start: {
          sheetId: props.get(name)!.sheetId,
          rowIndex: row,
          columnIndex: column,
        },
        rows: cells.map((values) => ({ values })),
        fields: "userEnteredValue",
      },
    });
  const literal = (name: string, row: number, column: number, values: Grid) =>
    write(
      name,
      row,
      column,
      values.map((r) => r.map(literalCell)),
    );
  const format = (
    name: string,
    rs: number,
    re: number,
    cs: number,
    ce: number,
    style: sheets_v4.Schema$CellFormat,
  ) =>
    requests.push({
      repeatCell: {
        range: {
          sheetId: props.get(name)!.sheetId,
          startRowIndex: rs,
          endRowIndex: re,
          startColumnIndex: cs,
          endColumnIndex: ce,
        },
        cell: { userEnteredFormat: style },
        fields: "userEnteredFormat",
      },
    });
  for (const [name, values] of Object.entries(grids)) {
    const p = props.get(name)!,
      rows = Math.max(p.gridProperties?.rowCount ?? 1000, values.length + 20),
      columns = Math.max(
        p.gridProperties?.columnCount ?? 26,
        ...values.map((r) => r.length),
      );
    requests.push({
      updateSheetProperties: {
        properties: {
          sheetId: p.sheetId,
          gridProperties: {
            rowCount: rows,
            columnCount: columns,
            frozenRowCount: 1,
            hideGridlines: true,
          },
        },
        fields: "gridProperties",
      },
    });
    // The remaining cells in this managed range are cleared by updateCells in the same atomic batch.
    requests.push({
      updateCells: {
        range: {
          sheetId: p.sheetId,
          startRowIndex: 0,
          endRowIndex: rows,
          startColumnIndex: 0,
          endColumnIndex: columns,
        },
        rows: values.map((r, ri) => ({
          values: r.map((value, ci) => {
            const daySerial =
              ri > 0 &&
              !["Receivables", "Ledger Trace"].includes(name) &&
              isDateField(String(values[0][ci]))
                ? sheetDateNumber(value)
                : undefined;
            return literalCell(daySerial ?? value);
          }),
        })),
        fields: "userEnteredValue",
      },
    });
    format(name, 0, 1, 0, values[0].length, {
      backgroundColor: gray,
      textFormat: {
        fontFamily: "Arial",
        fontSize: 11,
        bold: true,
        foregroundColor: text,
      },
      wrapStrategy: "WRAP",
      verticalAlignment: "MIDDLE",
    });
    format(name, 1, Math.max(2, values.length), 0, values[0].length, {
      textFormat: { fontFamily: "Arial", fontSize: 10, foregroundColor: text },
      verticalAlignment: "TOP",
      wrapStrategy: "WRAP",
    });
    if (!["Receivables", "Ledger Trace"].includes(name))
      for (const [i, h] of values[0].entries())
        if (isDateField(String(h)))
          format(name, 1, Math.max(2, values.length), i, i + 1, {
            numberFormat: {
              type: "DATE",
              pattern: /Utc|timestamp/i.test(String(h))
                ? "dd/mm/yyyy hh:mm"
                : "dd/mm/yyyy",
            },
            wrapStrategy: "WRAP",
            verticalAlignment: "TOP",
          });
    for (const [i, h] of values[0].entries())
      if (/INR$/.test(String(h)))
        format(name, 1, Math.max(2, values.length), i, i + 1, {
          numberFormat: { type: "NUMBER", pattern: "#,##0.00;[Red]-#,##0.00" },
          horizontalAlignment: "RIGHT",
          textFormat: { fontFamily: "Arial", fontSize: 10 },
        });
    requests.push({
      autoResizeDimensions: {
        dimensions: {
          sheetId: p.sheetId,
          dimension: "ROWS",
          startIndex: 0,
          endIndex: Math.max(2, values.length),
        },
      },
    });
    requests.push({
      setBasicFilter: {
        filter: {
          range: {
            sheetId: p.sheetId,
            startRowIndex: 0,
            endRowIndex: Math.max(2, values.length),
            startColumnIndex: 0,
            endColumnIndex: values[0].length,
          },
        },
      },
    });
    requests.push({
      updateDimensionProperties: {
        range: {
          sheetId: p.sheetId,
          dimension: "COLUMNS",
          startIndex: 0,
          endIndex: values[0].length,
        },
        properties: { pixelSize: 150 },
        fields: "pixelSize",
      },
    });
  }
  if (!interactive) return requests;
  const lookupRows = grids.Receivables.length,
    f = lookupFormulas(lookupRows);
  for (const name of ["Dashboard", "LenDen Lookup", "Recovery Print"]) {
    const p = props.get(name)!;
    requests.push({
      updateSheetProperties: {
        properties: {
          sheetId: p.sheetId,
          gridProperties: {
            rowCount: Math.max(p.gridProperties?.rowCount ?? 1000, f.out + 20),
            columnCount: Math.max(40, p.gridProperties?.columnCount ?? 0),
            frozenRowCount: name === "Recovery Print" ? 0 : 2,
            hideGridlines: true,
          },
        },
        fields: "gridProperties",
      },
    });
    format(
      name,
      0,
      100,
      0,
      name === "Dashboard" ? 12 : name === "Recovery Print" ? 8 : 16,
      {
        textFormat: {
          fontFamily: "Arial",
          fontSize: 11,
          foregroundColor: text,
        },
        verticalAlignment: "MIDDLE",
        wrapStrategy: "WRAP",
      },
    );
    format(name, 0, 1, 0, name === "Recovery Print" ? 8 : 12, {
      backgroundColor: teal,
      textFormat: {
        fontFamily: "Arial",
        fontSize: 18,
        bold: true,
        foregroundColor: white,
      },
      verticalAlignment: "MIDDLE",
    });
    requests.push({
      updateDimensionProperties: {
        range: {
          sheetId: p.sheetId,
          dimension: "COLUMNS",
          startIndex: 0,
          endIndex: name === "Recovery Print" ? 8 : 16,
        },
        properties: { pixelSize: name === "Recovery Print" ? 125 : 145 },
        fields: "pixelSize",
      },
    });
    requests.push({
      updateDimensionProperties: {
        range: {
          sheetId: p.sheetId,
          dimension: "ROWS",
          startIndex: 0,
          endIndex: 1,
        },
        properties: { pixelSize: 38 },
        fields: "pixelSize",
      },
    });
  }
  for (const name of ["Dashboard", "LenDen Lookup", "Recovery Print"]) {
    if (meta.some((s) => s.properties?.title === name)) continue;
    const sheetId = props.get(name)!.sheetId!,
      width = name === "Recovery Print" ? 8 : 12;
    const merge = (row: number, start: number, end: number) =>
      requests.push({
        mergeCells: {
          range: {
            sheetId,
            startRowIndex: row,
            endRowIndex: row + 1,
            startColumnIndex: start,
            endColumnIndex: end,
          },
          mergeType: "MERGE_ALL",
        },
      });
    merge(0, 0, width);
    merge(1, 0, width);
    if (name === "Dashboard") {
      merge(2, 0, 12);
      for (let r = 4; r <= 13; r += 3)
        for (const column of [0, 4, 8]) {
          merge(r, column, column + 3);
          merge(r + 1, column, column + 3);
        }
      for (let r = 18; r < 80; r++) if (r !== 28) merge(r, 1, 12);
      merge(28, 0, 12);
    }
    if (name === "LenDen Lookup") {
      merge(3, 1, 6);
      merge(7, 0, 12);
      merge(10, 0, 16);
    }
    if (name === "Recovery Print") merge(2, 0, 8);
  }
  for (const name of names) {
    const sheetId = props.get(name)!.sheetId!,
      description = "Invora generated report. Post business changes in Invora.";
    const old = (
      meta.find((s) => s.properties?.title === name)?.protectedRanges ?? []
    ).find((p) => p.description === description);
    const protection: sheets_v4.Schema$ProtectedRange = {
      range: { sheetId },
      description,
      warningOnly: false,
      editors: {
        users: ["invora-runtime@smartplaza-12656.iam.gserviceaccount.com"],
      },
      unprotectedRanges:
        name === "LenDen Lookup"
          ? WORKBOOK_INPUTS.map((a) => ({
              sheetId,
              startRowIndex: Number(a.slice(1)) - 1,
              endRowIndex: Number(a.slice(1)),
              startColumnIndex: a.charCodeAt(0) - 65,
              endColumnIndex: ["B3", "B4"].includes(a)
                ? 6
                : a === "H3"
                  ? 9
                  : a.charCodeAt(0) - 64,
            }))
          : name === "Customer Statement"
            ? ["B5", "E5", "B6", "H6", "B7", "E7"].map((a) => ({
                sheetId,
                startRowIndex: Number(a.slice(1)) - 1,
                endRowIndex: Number(a.slice(1)),
                startColumnIndex: a.charCodeAt(0) - 65,
                endColumnIndex: a === "B6" ? 6 : a.charCodeAt(0) - 64,
              }))
            : [],
    };
    if (old?.protectedRangeId != null)
      requests.push({
        updateProtectedRange: {
          protectedRange: {
            ...protection,
            protectedRangeId: old.protectedRangeId,
          },
          fields: "range,description,warningOnly,editors,unprotectedRanges",
        },
      });
    else requests.push({ addProtectedRange: { protectedRange: protection } });
  }
  const newLookup = !meta.some((s) => s.properties?.title === "LenDen Lookup");
  if (newLookup) {
    const defaults: Record<string, unknown> = {
      B4: "",
      B5: "",
      E5: "",
      H5: "",
      K5: "",
      B6: "All dues",
      E6: "Original date",
      H6: "Ascending",
      B7: 1,
      E7: 20,
      H7: "All branches",
    };
    for (const [a, v] of Object.entries(defaults)) {
      const m = a.match(/([A-Z]+)(\d+)/)!;
      literal("LenDen Lookup", Number(m[2]) - 1, m[1].charCodeAt(0) - 65, [
        [v as string],
      ]);
    }
  }
  for (const name of ["Dashboard", "LenDen Lookup", "Recovery Print"]) {
    requests.push({
      updateDimensionProperties: {
        range: {
          sheetId: props.get(name)!.sheetId,
          dimension: "ROWS",
          startIndex: 1,
          endIndex: name === "Dashboard" ? 80 : 12,
        },
        properties: { pixelSize: 32 },
        fields: "pixelSize",
      },
    });
  }
  const title = String(
    (snap.collections?.config ?? []).find((r: Row) => r.id === "business")
      ?.tradeName ??
      snap.shop?.name ??
      "Invora shop",
  );
  literal("LenDen Lookup", 0, 0, [[title + " · LenDen lookup"]]);
  literal("LenDen Lookup", 1, 0, [
    [
      "Edit the highlighted filters. Record Give / Receive in Invora; this workbook is a reporting copy.",
    ],
  ]);
  for (const [row, entries] of [
    [3, [[0, "Search name / phone / note / ID"]]],
    [
      4,
      [
        [0, "Original from"],
        [3, "To"],
        [6, "Minimum ₹"],
        [9, "Maximum ₹"],
      ],
    ],
    [
      5,
      [
        [0, "Show"],
        [3, "Sort"],
        [6, "Order"],
      ],
    ],
    [
      6,
      [
        [0, "Page"],
        [3, "Rows"],
        [6, "Branch"],
      ],
    ],
  ] as [number, [number, string][]][])
    for (const [column, label] of entries)
      literal("LenDen Lookup", row, column, [[label]]);
  write("LenDen Lookup", 7, 0, [[formula(f.error)]]);
  literal("LenDen Lookup", 8, 0, [
    [
      "Matching original ₹",
      "",
      "",
      "Received / adjusted ₹",
      "",
      "",
      "Remaining ₹",
      "",
      "Matches",
      "",
      "Pages",
    ],
  ]);
  write("LenDen Lookup", 9, 0, [[formula(`=SUM(AA13:AA${f.out})`)]]);
  write("LenDen Lookup", 9, 3, [[formula(`=SUM(AB13:AB${f.out})`)]]);
  write("LenDen Lookup", 9, 6, [[formula(`=SUM(AC13:AC${f.out})`)]]);
  write("LenDen Lookup", 9, 8, [[formula(`=COUNT(AC13:AC${f.out})`)]]);
  write("LenDen Lookup", 9, 11, [
    [formula("=IFERROR(MAX(1,ROUNDUP(I10/E7,0)),1)")],
  ]);
  literal("LenDen Lookup", 10, 0, [
    [
      "Results are current outstanding sources; payments are applied before date/search filters. Amounts are INR.",
    ],
  ]);
  literal("LenDen Lookup", 11, 0, [
    [
      "Original date",
      "Customer",
      "Phone",
      "Alternate phone",
      "Original ₹",
      "Received / adjusted ₹",
      "Remaining ₹",
      "Reference",
      "Notes",
      "Address",
      "Branch",
      "Safety status",
      "Supporting contact",
      "Promise date",
      "Next contact",
      "Last outcome",
    ],
  ]);
  write("LenDen Lookup", 12, 20, [[formula(f.matches)]]);
  write("LenDen Lookup", 12, 0, [[formula(f.shown)]]);
  requests.push({
    updateDimensionProperties: {
      range: {
        sheetId: props.get("LenDen Lookup")!.sheetId,
        dimension: "COLUMNS",
        startIndex: 20,
        endIndex: 40,
      },
      properties: { hiddenByUser: true },
      fields: "hiddenByUser",
    },
  });
  // Only the known, user-editable filter cells receive validation/colour. They are not rewritten on sync.
  const validations: Record<string, string[]> = {
    B6: ["All dues", "Safe to contact", "Flagged only"],
    E6: ["Original date", "Customer", "Remaining"],
    H6: ["Ascending", "Descending"],
    E7: ["20", "50", "100"],
    H7: [
      "All branches",
      ...new Set<string>(
        (snap.collections?.branches ?? []).map((b: Row) => String(b.name)),
      ),
    ],
  };
  for (const a of WORKBOOK_INPUTS) {
    const m = a.match(/([A-Z]+)(\d+)/)!,
      ri = Number(m[2]) - 1,
      ci = m[1].charCodeAt(0) - 65;
    format("LenDen Lookup", ri, ri + 1, ci, ci + 1, {
      backgroundColor: mint,
      textFormat: {
        fontFamily: "Arial",
        fontSize: 11,
        bold: true,
        foregroundColor: text,
      },
      numberFormat: {
        type:
          a === "B5" || a === "E5"
            ? "DATE"
            : ["B3", "B4"].includes(a)
              ? "TEXT"
              : "NUMBER",
        pattern:
          a === "B5" || a === "E5"
            ? "dd/mm/yyyy"
            : ["B3", "B4"].includes(a)
              ? "@"
              : "0.##",
      },
    });
    if (validations[a])
      requests.push({
        setDataValidation: {
          range: {
            sheetId: props.get("LenDen Lookup")!.sheetId,
            startRowIndex: ri,
            endRowIndex: ri + 1,
            startColumnIndex: ci,
            endColumnIndex: ci + 1,
          },
          rule: {
            condition: {
              type: "ONE_OF_LIST",
              values: validations[a].map((v) => ({
                userEnteredValue: String(v),
              })),
            },
            strict: true,
            showCustomUi: true,
          },
        },
      });
  }
  for (const name of ["LenDen Lookup", "Recovery Print"])
    format(
      name,
      name === "Recovery Print" ? 3 : 11,
      name === "Recovery Print" ? 4 : 12,
      0,
      name === "Recovery Print" ? 8 : 16,
      {
        backgroundColor: gray,
        textFormat: { fontFamily: "Arial", fontSize: 10, bold: true },
        wrapStrategy: "WRAP",
      },
    );
  format("LenDen Lookup", 9, 10, 0, 8, {
    numberFormat: { type: "NUMBER", pattern: "#,##0.00" },
    textFormat: {
      fontFamily: "Arial",
      fontSize: 16,
      bold: true,
      foregroundColor: teal,
    },
  });
  format("LenDen Lookup", 12, f.out, 4, 7, {
    numberFormat: { type: "NUMBER", pattern: "#,##0.00" },
    horizontalAlignment: "RIGHT",
  });
  requests.push({
    unmergeCells: {
      range: {
        sheetId: props.get("Recovery Print")!.sheetId,
        startRowIndex: 0,
        endRowIndex: 3,
        startColumnIndex: 0,
        endColumnIndex: 8,
      },
    },
  });
  for (let row = 0; row < 3; row++)
    requests.push({
      mergeCells: {
        range: {
          sheetId: props.get("Recovery Print")!.sheetId,
          startRowIndex: row,
          endRowIndex: row + 1,
          startColumnIndex: 0,
          endColumnIndex: 7,
        },
        mergeType: "MERGE_ALL",
      },
    });
  literal("Recovery Print", 0, 0, [[title + " · Collection sheet"]]);
  literal("Recovery Print", 1, 0, [
    [
      "Uses ALL matching LenDen Lookup entries across pages. Flagged/unusable contacts are excluded.",
    ],
  ]);
  write("Recovery Print", 2, 0, [
    [
      formula(
        `="Snapshot revision ${Number(snap.revision)} · Safe collection total ₹ "&TEXT(SUM(F5:F${f.out}),"#,##0.00")`,
      ),
    ],
  ]);
  literal("Recovery Print", 3, 0, [
    [
      "Original date",
      "Customer",
      "Phone",
      "Original ₹",
      "Received / adjusted ₹",
      "Remaining ₹",
      "Notes",
      "",
    ],
  ]);
  write("Recovery Print", 4, 0, [[formula(f.printable)]]);
  for (const [column, pixels] of [
    120, 225, 220, 120, 140, 130, 520, 30,
  ].entries())
    requests.push({
      updateDimensionProperties: {
        range: {
          sheetId: props.get("Recovery Print")!.sheetId,
          dimension: "COLUMNS",
          startIndex: column,
          endIndex: column + 1,
        },
        properties: { pixelSize: pixels },
        fields: "pixelSize",
      },
    });
  format("Recovery Print", 4, f.out, 3, 6, {
    numberFormat: { type: "NUMBER", pattern: "#,##0.00" },
    horizontalAlignment: "RIGHT",
  });
  literal("Dashboard", 0, 0, [[title + " · Shop dashboard"]]);
  literal("Dashboard", 1, 0, [
    [
      `Owner: ${cfg.linkedOwnerEmail ?? ""} · Snapshot revision ${snap.revision} · ${snap.exportedAtUtc} UTC`,
    ],
  ]);
  literal("Dashboard", 2, 0, [
    [
      "Current balances and stock · lifetime transaction totals below are separate from balances",
    ],
  ]);
  const metrics = [
    ["Customer Lena hai INR", "To collect ₹"],
    ["Customer Dena hai INR", "Credit held ₹"],
    ["Devices in stock", "Devices available"],
    ["Quantity items in stock", "Quantity available"],
    ["Sales net of returns INR", "Lifetime net sales ₹"],
    ["Finance remaining INR", "Finance remaining ₹"],
    ["Cash net movement INR", "Lifetime cash movement ₹"],
    ["UPI net movement INR", "Lifetime UPI movement ₹"],
    ["Card net movement INR", "Lifetime card movement ₹"],
    ["Expenses INR", "Lifetime expenses ₹"],
    ["Customers", "Customers"],
    ["Open repairs", "Open repairs"],
  ];
  metrics.forEach(([key, label], i) => {
    const row = 4 + Math.floor(i / 3) * 3,
      column = (i % 3) * 4;
    literal("Dashboard", row, column, [[label]]);
    write("Dashboard", row + 1, column, [
      [formula(`=IFNA(VLOOKUP("${key}",Overview!A1:B100,2,FALSE),0)`)],
    ]);
    format("Dashboard", row, row + 2, column, column + 3, {
      backgroundColor: mint,
      textFormat: {
        fontFamily: "Arial",
        fontSize: 12,
        bold: true,
        foregroundColor: teal,
      },
    });
    format("Dashboard", row + 1, row + 2, column, column + 3, {
      backgroundColor: mint,
      textFormat: {
        fontFamily: "Arial",
        fontSize: 18,
        bold: true,
        foregroundColor: teal,
      },
      numberFormat: {
        type: "NUMBER",
        pattern: key.endsWith("INR") ? "#,##0.00" : "0",
      },
    });
  });
  literal("Dashboard", 17, 0, [["Open a module", "Contains"]]);
  const modules = [
    [
      "LenDen Lookup",
      "Search, dates, amounts, notes and current source balances",
    ],
    ["Recovery Print", "Filtered safe collection sheet · all pages"],
    [
      "Customer Directory",
      "All customers, contacts, supporting persons and balances",
    ],
    [
      "Stock Register",
      "Devices, IMEI/serial, RAM → ROM, colours and quantities",
    ],
    ["Sales Register", "Invoices, GST, discounts, finance and customer dues"],
    ["Purchase Register", "Purchases and suppliers"],
    ["Money Register", "Payments, finance settlements and expenses"],
    ["Operations", "Repairs, quotations, shifts, returns and approvals"],
    ["Collections", "Complete safe outstanding collection register"],
  ];
  modules.forEach(([name, description], i) => {
    write("Dashboard", 18 + i, 0, [
      [formula(`=HYPERLINK("#gid=${props.get(name)!.sheetId}","${name}")`)],
    ]);
    literal("Dashboard", 18 + i, 1, [[description]]);
  });
  literal("Dashboard", 29, 0, [
    [
      "Full business records",
      "Detailed source tabs are retained. Hidden tabs simplify navigation; hiding is not access control.",
    ],
  ]);
  const technical = Object.keys(grids).filter((n) => !VISIBLE_TABS.includes(n));
  technical.forEach((name, i) => {
    write("Dashboard", 30 + i, 0, [
      [formula(`=HYPERLINK("#gid=${props.get(name)!.sheetId}","${name}")`)],
    ]);
    literal("Dashboard", 30 + i, 1, [
      ["Detailed reporting copy · use View → Hidden sheets if hidden"],
    ]);
  });
  write("Dashboard", 28, 0, [
    [
      formula(
        `=HYPERLINK("https://docs.google.com/spreadsheets/d/${cfg.spreadsheetId}/export?format=pdf&gid=${props.get("Recovery Print")!.sheetId}&size=A4&portrait=false&fitw=true&sheetnames=false&gridlines=false&fzr=false","Download filtered A4 collection PDF")`,
      ),
    ],
  ]);
  for (const [i, name] of VISIBLE_TABS.entries())
    requests.push({
      updateSheetProperties: {
        properties: {
          sheetId: props.get(name)!.sheetId,
          index: i,
          hidden: false,
        },
        fields: "index,hidden",
      },
    });
  for (const name of technical)
    requests.push({
      updateSheetProperties: {
        properties: { sheetId: props.get(name)!.sheetId, hidden: true },
        fields: "hidden",
      },
    });
  enhanceWorkbook(requests, props, meta, cfg, snap, grids, f);
  return requests;
}
