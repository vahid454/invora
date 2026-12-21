import {isDateField,presentationDate} from "./date-presentation.js";
export const MIRROR_SCHEMA_VERSION = "3.20";
import { createHash, randomUUID } from "node:crypto";

export type Row = Record<string, any>;
export class Problem extends Error {
  constructor(
    public status: number,
    message: string,
  ) {
    super(message);
  }
}
export function check(
  value: unknown,
  message: string,
  status = 400,
): asserts value {
  if (!value) throw new Problem(status, message);
}
export function text(value: unknown, max = 200): string {
  check(
    typeof value === "string" && value.trim().length > 0 && value.length <= max,
    "A required text value is missing or too long.",
  );
  return value.trim();
}
export function date(value: unknown): string {
  const s = text(value, 10),
    parsed = new Date(s);
  check(
    /^\d{4}-\d{2}-\d{2}$/.test(s) &&
      !Number.isNaN(parsed.getTime()) &&
      parsed.toISOString().slice(0, 10) === s,
    "Enter a valid original date.",
  );
  return s;
}
export function money(value: unknown, signed = false): number {
  const s = String(value ?? "0");
  check(
    (signed ? /^-?\d{1,10}(\.\d{1,2})?$/ : /^\d{1,10}(\.\d{1,2})?$/).test(s),
    "Enter a nonnegative amount with at most two decimal places.",
  );
  const neg = s.startsWith("-"),
    [whole, frac = ""] = s.replace("-", "").split(".");
  const n = Number(whole) * 100 + Number(frac.padEnd(2, "0"));
  check(
    Number.isSafeInteger(n) && n <= 999999999999,
    "Amount is outside the supported range.",
  );
  return neg ? -n : n;
}
export function decimal(n: number): string {
  check(Number.isSafeInteger(n), "Invalid stored amount.", 500);
  return `${n < 0 ? "-" : ""}${Math.floor(Math.abs(n) / 100)}.${(Math.abs(n) % 100).toString().padStart(2, "0")}`;
}
export function ratio(n: number, a: number, b: number): number {
  check(
    b > 0 && [n, a, b].every(Number.isSafeInteger),
    "Invalid financial ratio.",
  );
  const x = BigInt(Math.abs(n)) * BigInt(a);
  return Math.sign(n) * Number((x + BigInt(Math.floor(b / 2))) / BigInt(b));
}
export function quantity(v: unknown): number {
  const n = Number(v);
  check(
    Number.isSafeInteger(n) && n > 0 && n <= 10000,
    "Quantity must be a whole number from 1 to 10,000.",
  );
  return n;
}
export function hash(value: unknown): string {
  return createHash("sha256").update(JSON.stringify(value)).digest("hex");
}
export const id = () => randomUUID();
export const now = () => new Date().toISOString();
export const today = () =>
  new Intl.DateTimeFormat("en-CA", { timeZone: "Asia/Kolkata" }).format(
    new Date(),
  );
export const PERMISSIONS = [
  "sales.view",
  "sales.create",
  "sales.discount",
  "sales.return",
  "inventory.view",
  "inventory.create",
  "inventory.adjust",
  "inventory.cost.view",
  "inventory.transfer",
  "customers.view",
  "customers.manage",
  "customers.credit.view",
  "payments.view",
  "payments.create",
  "lenden.collect",
  "lenden.create",
  "payments.reverse",
  "ledger.adjust",
  "purchase.create",
  "purchase.view",
  "supplier.view",
  "supplier.manage",
  "reports.view",
  "reports.export",
  "expenses.view",
  "expenses.create",
  "expenses.reverse",
  "branches.manage",
  "used-devices.manage",
  "business.settings",
  "users.manage",
  "audit.view",
  "repairs.view",
  "repairs.create",
  "repairs.manage",
  "shifts.use",
  "finance.settle",
];
export function quote(
  order: Row,
  products: Row[],
  settings: Row,
  purchase = false,
): Row {
  check(
    Array.isArray(order.items) &&
      order.items.length > 0 &&
      order.items.length <= 100,
    "Add between 1 and 100 bill items.",
  );
  date(order.businessDate);
  if (purchase)
    check(
      !order.purchaseTaxMode || ["Gst", "Flat"].includes(order.purchaseTaxMode),
      "Choose GST or flat supplier pricing.",
    );
  const flatPurchase = purchase && order.purchaseTaxMode === "Flat";
  const interstate =
    String(order.supplyStateCode ?? settings.stateCode) !==
    String(settings.stateCode);
  const discount = money(order.checkoutDiscount);
  const gross = order.items.map((item: Row) => {
    const p = products.find((p) => p.id === item.productVariantId);
    check(p, "A product is unavailable.");
    const qty = quantity(item.quantity),
      unit = money(item[purchase ? "unitCost" : "unitPrice"]);
    check(
      !item.stockUnitId || qty === 1,
      "Sell each identified device separately.",
    );
    const line = unit * qty - money(item.discount);
    check(
      Number.isSafeInteger(line) && line >= 0 && line <= 999999999999,
      "Line amount is outside the supported range.",
    );
    const rate =
      settings.gstRegistered && !settings.compositionDealer && !flatPurchase
        ? money(p.rate)
        : 0;
    return item.taxInclusive === false ? line + ratio(line, rate, 10000) : line;
  });
  const before = gross.reduce((a: number, b: number) => a + b, 0);
  check(discount <= before, "Checkout discount exceeds the bill.");
  const allocations = gross.map((g: number) =>
    before ? Number((BigInt(discount) * BigInt(g)) / BigInt(before)) : 0,
  );
  let extra = discount - allocations.reduce((a: number, b: number) => a + b, 0);
  const remainders = gross
    .map((g: number, i: number) => ({
      i,
      r: before ? (BigInt(discount) * BigInt(g)) % BigInt(before) : 0n,
    }))
    .sort((a: any, b: any) => (a.r === b.r ? a.i - b.i : a.r > b.r ? -1 : 1));
  for (const r of remainders) {
    if (extra === 0) break;
    allocations[r.i]++;
    extra--;
  }
  const lines = order.items.map((item: Row, i: number) => {
    const p = products.find((p) => p.id === item.productVariantId)!;
    const allocated = allocations[i];
    const net = gross[i] - allocated,
      rate =
        settings.gstRegistered && !settings.compositionDealer && !flatPurchase
          ? money(p.rate)
          : 0;
    const taxable = ratio(net, 10000, 10000 + rate),
      tax = net - taxable;
    const cgst = interstate ? 0 : Math.floor(tax / 2),
      sgst = interstate ? 0 : tax - cgst,
      igst = interstate ? tax : 0;
    return {
      ...item,
      id: item.id ?? id(),
      description: [p.brand, p.name, p.ram, p.storage, p.color]
        .filter(Boolean)
        .join(" "),
      hsn: p.hsn,
      brand: p.brand ?? "",
      category: p.category ?? "",
      rate: decimal(rate),
      taxable: decimal(taxable),
      cgst: decimal(cgst),
      sgst: decimal(sgst),
      igst: decimal(igst),
      tax: decimal(tax),
      total: decimal(taxable + tax),
      checkoutDiscount: decimal(allocated),
      returnedQuantity: 0,
    };
  });
  const sum = (key: string) =>
    lines.reduce((a: number, l: Row) => a + money(l[key]), 0);
  const total = sum("total");
  const received = (order.payments ?? []).reduce((a: number, p: Row) => {
    check(
      [1, 2, 3, 4, 5, 6].includes(p.method),
      "Select a valid payment method.",
    );
    return a + money(p.amount);
  }, 0);
  const exchange = money(order.exchange?.amount);
  let financed = 0;
  if (order.finance) {
    const down = money(order.finance.customerDownPayment);
    check(down <= before, "Customer down payment exceeds bill value.");
    check(
      ["BAJAJ", "HDBS", "TVS", "DMI", "HomeCredit", "Chola"].includes(
        order.finance.provider,
      ),
      "Choose an approved finance provider.",
    );
    // Exchange is a separate contribution; down is the agreed cash contribution.
    check(exchange <= total, "Exchange credit exceeds the discounted invoice.");
    financed = Math.min(
      total - exchange,
      Math.max(0, before - exchange - down),
    );
  }
  check(
    received + exchange + financed <= total,
    "Payment, exchange and finance exceed the discounted invoice.",
  );
  return {
    items: lines,
    taxable: decimal(sum("taxable")),
    tax: decimal(sum("tax")),
    cgst: decimal(sum("cgst")),
    sgst: decimal(sum("sgst")),
    igst: decimal(sum("igst")),
    total: decimal(total),
    paid: decimal(received),
    paymentsReceived: decimal(received),
    financeAssigned: decimal(financed),
    financeExpected: decimal(financed),
    customerOutstanding: decimal(total - received - exchange - financed),
    outstanding: decimal(total - received - exchange - financed),
    checkoutDiscount: decimal(discount),
    interstate,
  };
}
export function openOrigins(entries: Row[]): Row[] {
  const groups = new Map<string, Row[]>();
  for (const entry of entries) {
    const key = `${entry.partyId ?? ""}:${entry.branchId ?? ""}`;
    const group = groups.get(key);
    if (group) group.push(entry);
    else groups.set(key, [entry]);
  }
  if (groups.size > 1)
    return [...groups.values()].flatMap((group) => openOrigins(group));
  const reversed = new Set(
    entries.filter((e) => e.kind === "PaymentReversal").map((e) => e.sourceId),
  );
  const ordered = [...entries]
    .filter(
      (e) => !e.ignoreForOrigins && !e.reversed && !reversed.has(e.sourceId),
    )
    .sort(
      (a, b) =>
        a.businessDate.localeCompare(b.businessDate) ||
        Number(a.revision ?? 0) - Number(b.revision ?? 0) ||
        a.createdAtUtc.localeCompare(b.createdAtUtc) ||
        Number(a.recordedOrder ?? 0) - Number(b.recordedOrder ?? 0) ||
        a.id.localeCompare(b.id),
    );
  // Explicit receipts reserve the exact original entry, including backdated
  // receipts. Ordinary credits still replay FIFO against the unreserved balance.
  // If a target is later voided, its released receipt becomes ordinary credit.
  const requested = new Map<string, number>();
  for (const e of ordered) if (e.allocationMode === "Selected" && e.targetEntryId)
    requested.set(e.targetEntryId, (requested.get(e.targetEntryId) ?? 0) + money(e.credit));
  const reserved = new Map<string, number>();
  for (const e of ordered) if (money(e.debit) > 0)
    reserved.set(e.id, Math.min(money(e.debit), requested.get(e.id) ?? 0));
  const unused = new Map(reserved);
  const sources: Row[] = [];
  let credit = 0;
  for (const e of ordered) {
    const debit = money(e.debit) - (reserved.get(e.id) ?? 0);
    let received = money(e.originCredit ?? e.credit);
    if (e.allocationMode === "Selected" && e.targetEntryId) {
      const used = Math.min(received, unused.get(e.targetEntryId) ?? 0);
      unused.set(e.targetEntryId, (unused.get(e.targetEntryId) ?? 0) - used);
      received -= used;
    }
    if (debit > 0) {
      const used = Math.min(credit, debit);
      credit -= used;
      if (debit > used) sources.push({ ...e, remaining: debit - used });
    }
    if (!received) continue;
    let left = received;
    const target = e.targetSourceId
      ? sources.filter((s) => s.sourceId === e.targetSourceId)
      : [];
    const repaymentOrder = target.length
      ? [...target, ...sources.filter((s) => s.sourceId !== e.targetSourceId)]
      : sources;
    for (const s of repaymentOrder) {
      const used = Math.min(s.remaining, left);
      s.remaining -= used;
      left -= used;
      if (!left) break;
    }
    credit += left;
  }
  return sources.filter((s) => s.remaining > 0);
}
export function page(rows: Row[], q: Row): Row {
  const p = Math.max(1, Number(q.page) || 1),
    size = [20, 50, 100].includes(Number(q.pageSize)) ? Number(q.pageSize) : 20;
  return {
    items: rows.slice((p - 1) * size, p * size),
    page: p,
    pageSize: size,
    totalItems: rows.length,
  };
}
export function filtered(rows: Row[], q: Row): Row[] {
  const s = String(q.search ?? "")
    .trim()
    .toLowerCase();
  return rows.filter(
    (r) =>
      (!q.branchId || !r.branchId || r.branchId === q.branchId) &&
      (!s || JSON.stringify(r).toLowerCase().includes(s)) &&
      (!q.from || !r.businessDate || r.businessDate >= q.from) &&
      (!q.to || !r.businessDate || r.businessDate <= q.to),
  );
}
export function csv(rows: Row[], emptyColumns: string[] = []): Buffer {
  const columns = rows.length
    ? [...new Set(rows.flatMap((r) => Object.keys(r)))]
    : emptyColumns;
  const cell = (v: any) =>
    `"${String(v ?? "")
      .replace(/^[=+@-]/, "'$&")
      .replaceAll('"', '""')}"`;
  return Buffer.from(
    "\uFEFF" +
      [
        columns.map(cell).join(","),
        ...rows.map((r) =>
          columns
            .map((k) =>
              cell(r[k] != null && typeof r[k] === "object" ? JSON.stringify(r[k]) : isDateField(k) ? presentationDate(r[k]) : r[k]),
            )
            .join(","),
        ),
      ].join("\r\n"),
  );
}

export function catalogStock(row: Row, p?: Row): Row {
  if (!p) return row;
  const counted =
    typeof row.quantity === "number" &&
    !row.identifiers &&
    !row.imei1 &&
    !row.serial;
  return {
    ...row,
    name: p.name,
    brand: p.brand,
    category: p.category,
    itemType: p.itemType ?? "",
    modelCode: row.modelCode || p.modelCode || "",
    hsn: p.hsn,
    rate: p.rate,
    taxRateId: p.taxRateId,
    ...(counted ? { sellingPrice: p.sellingPrice } : {}),
    description: counted
      ? p.name
      : [
          p.brand,
          p.name,
          row.ram ?? p.ram,
          row.storage ?? p.storage,
          row.color ?? p.color,
        ]
          .filter(Boolean)
          .join(" "),
  };
}
