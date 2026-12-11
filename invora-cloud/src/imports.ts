import {normalizeDateFields} from "./date-presentation.js";
import { check, date, decimal, money, type Row } from "./core.js";

export function parseCsv(source: string): Row[] {
  check(
    typeof source === "string" && source.length <= 500000,
    "Use a CSV under 500 KB.",
  );
  const rows: string[][] = [];
  let row: string[] = [],
    cell = "",
    quoted = false;
  for (let i = 0; i < source.length; i++) {
    const c = source[i];
    if (c === '"') {
      if (quoted && source[i + 1] === '"') {
        cell += '"';
        i++;
      } else quoted = !quoted;
    } else if (c === "," && !quoted) {
      row.push(cell);
      cell = "";
    } else if ((c === "\n" || c === "\r") && !quoted) {
      if (c === "\r" && source[i + 1] === "\n") i++;
      row.push(cell);
      if (row.some((v) => v.trim())) rows.push(row);
      row = [];
      cell = "";
    } else cell += c;
  }
  check(!quoted, "The CSV contains an unclosed quoted field.");
  row.push(cell);
  if (row.some((v) => v.trim())) rows.push(row);
  check(
    rows.length >= 2 && rows.length <= 51,
    "Import 1–50 entries per reviewed batch.",
  );
  const keys = rows.shift()!.map((k) => k.replace(/^\uFEFF/, "").trim());
  check(new Set(keys).size === keys.length, "CSV headers must be unique.");
  check(
    ["name", "phone", "amount", "originalDate"].every((k) => keys.includes(k)),
    "CSV needs name, phone, amount and originalDate headers.",
  );
  return rows.map((cells, i) => {
    check(
      cells.length === keys.length,
      `Row ${i + 2} has the wrong number of columns.`,
    );
    return Object.fromEntries(keys.map((k, j) => [k, cells[j].trim()]));
  });
}
export function validateImport(source: string): Row {
  const raw = parseCsv(source),
    rows: Row[] = [],
    errors: Row[] = [];
  let total = 0;
  for (const [i, r] of raw.entries()) {
    try {
      check(
        r.name.length > 1 && r.name.length <= 120,
        "Enter the customer name.",
      );
      r.phone = r.phone.replace(/\D/g, "");
      check(/^\d{10,15}$/.test(r.phone), "Enter a valid phone.");
      const amount = money(r.amount);
      check(amount > 0, "Amount must be greater than zero.");
      const original = date(normalizeDateFields(r).originalDate);
      if (r.dueDate) r.dueDate = date(normalizeDateFields(r).dueDate);
      if (r.promiseDate) r.promiseDate = date(normalizeDateFields(r).promiseDate);
      rows.push({ ...r, amount: decimal(amount), businessDate: original });
      total += amount;
    } catch (e: any) {
      errors.push({ row: i + 2, message: e.message });
    }
  }
  return {
    rows,
    rowCount: raw.length,
    totalAmount: decimal(total),
    errors,
    preview: rows,
  };
}
