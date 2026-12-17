import { test } from "node:test";
import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import {
  money,
  decimal,
  quote,
  openOrigins,
  csv,
  MIRROR_SCHEMA_VERSION,
} from "../src/core.js";
import {
  seal,
  mirrorIsCurrent,
  unseal,
  passwordBackup,
  openPasswordBackup,
  deriveBackupKey,
  forEachShop,
} from "../src/sync.js";
import { validateImport } from "../src/imports.js";
import { amountWords, invoiceDocument, thermalInvoice } from "../src/invoice-document.js";
import { pdf } from "../src/documents.js";

test("invoice and report footers never create blank pages", async () => {
  const body = quote(order(), products, settings);
  const bill = {
    ...body,
    number: "IMAIN26112800001",
    businessDate: "2026-11-28",
    customerSnapshot: { name: "Test customer" },
    items: body.items.map((l: any) => ({
      ...l,
      identifiers: ["356789012345678"],
    })),
  };
  const invoice = await invoiceDocument(
    "Tax Invoice",
    { tradeName: "Test shop", gstRegistered: true, stateCode: "23" },
    bill,
  );
  assert.equal(
    (invoice.toString("latin1").match(/\/Type \/Page\b/g) ?? []).length,
    1,
  );
  const roll = (await thermalInvoice(
    "Tax Invoice",
    { tradeName: "Test shop", gstRegistered: true, stateCode: "23" },
    bill,
  )).toString("latin1");
  assert.equal((roll.match(/\/Type \/Page\b/g) ?? []).length, 1);
  assert.match(roll, /\/MediaBox \[0 0 226\.77\d+ \d+\]/);
  const report = await pdf(
    "A4 collection sheet",
    { tradeName: "Test shop" },
    [{ name: "Test customer" }],
    [{ key: "name", label: "Customer", width: 527 }],
  );
  assert.equal(
    (report.toString("latin1").match(/\/Type \/Page\b/g) ?? []).length,
    1,
  );
});

test("one failed backup does not prevent other shops being processed", async () => {
  const attempted: string[] = [];
  await assert.rejects(
    () =>
      forEachShop(["one", "two", "three"], async (id) => {
        attempted.push(id);
        if (id === "two") throw Error("storage failure");
      }),
    /1 shop/,
  );
  assert.deepEqual(attempted, ["one", "two", "three"]);
});
test("cloud backup keys are isolated by shop and amount words include paise", () => {
  const master = randomBytes(32).toString("base64");
  assert.notEqual(
    deriveBackupKey(master, "one"),
    deriveBackupKey(master, "two"),
  );
  assert.equal(
    amountWords(1970000),
    "INR Nineteen Thousand Seven Hundred Only",
  );
  assert.equal(
    amountWords(300508),
    "INR Three Thousand Five and Eight Paise Only",
  );
});

const settings = { gstRegistered: true, stateCode: "23" };
const products = [
  { id: "p", name: "Phone", brand: "Samsung", rate: "18.00", hsn: "85171300" },
];
const order = (extra = {}) => ({
  branchId: "main",
  businessDate: "2026-11-28",
  supplyStateCode: "23",
  items: [
    {
      productVariantId: "p",
      quantity: 1,
      unitPrice: "25500.00",
      taxInclusive: true,
    },
  ],
  ...extra,
});
test("money rejects negative, fractional paise, exponential and unsafe values", () => {
  for (const s of ["-1", "1.001", "1e3", "Infinity", "100000000000"])
    assert.throws(() => money(s));
  assert.equal(decimal(money("84999")), "84999.00");
  assert.equal(decimal(money("-10.05", true)), "-10.05");
});
test("inclusive purchase worth stays 84999 while GST is split exactly", () => {
  const q = quote(
    order({
      items: [
        {
          productVariantId: "p",
          quantity: 1,
          unitPrice: "84999",
          taxInclusive: true,
        },
      ],
    }),
    products,
    settings,
  );
  assert.equal(q.total, "84999.00");
  assert.equal(money(q.taxable) + money(q.cgst) + money(q.sgst), 8499900);
  assert.equal(q.igst, "0.00");
});
test("interstate supply produces only IGST", () => {
  const q = quote(order({ supplyStateCode: "27" }), products, settings);
  assert.equal(q.cgst, "0.00");
  assert.equal(q.sgst, "0.00");
  assert.equal(q.igst, q.tax);
});
test("finance uses the GST-inclusive bill value even for tax-exclusive item entry", () => {
  const q = quote(
    order({
      items: [
        {
          productVariantId: "p",
          quantity: 1,
          unitPrice: "10000",
          taxInclusive: false,
        },
      ],
      finance: { provider: "BAJAJ", customerDownPayment: "2000" },
    }),
    products,
    settings,
  );
  assert.equal(q.total, "11800.00");
  assert.equal(q.financeAssigned, "9800.00");
  assert.equal(q.outstanding, "2000.00");
});
test("finance 2400 down, 2100 received, 300 discount leaves no customer debt", () => {
  const q = quote(
    order({
      finance: { provider: "BAJAJ", customerDownPayment: "2400" },
      payments: [{ method: 1, amount: "2100" }],
      checkoutDiscount: "300",
    }),
    products,
    settings,
  );
  assert.equal(q.financeAssigned, "23100.00");
  assert.equal(q.outstanding, "0.00");
  assert.equal(q.total, "25200.00");
});
test("finance unpaid customer share remains due", () => {
  const q = quote(
    order({
      finance: { provider: "BAJAJ", customerDownPayment: "2400" },
      payments: [{ method: 2, amount: "1000" }],
    }),
    products,
    settings,
  );
  assert.equal(q.outstanding, "1400.00");
  assert.equal(q.financeAssigned, "23100.00");
});
test("overpayment, excessive discount and invalid methods are rejected", () => {
  assert.throws(() =>
    quote(
      order({ payments: [{ method: 1, amount: "30000" }] }),
      products,
      settings,
    ),
  );
  assert.throws(() =>
    quote(order({ checkoutDiscount: "30000" }), products, settings),
  );
  assert.throws(() =>
    quote(
      order({ payments: [{ method: 99, amount: "1" }] }),
      products,
      settings,
    ),
  );
});
test("penny discount allocation is nonnegative and conserves every paisa", () => {
  const items = Array.from({ length: 4 }, () => ({
    productVariantId: "p",
    quantity: 1,
    unitPrice: "0.01",
    taxInclusive: true,
  }));
  const q = quote(
    order({ items, checkoutDiscount: "0.02" }),
    products,
    settings,
  );
  assert.equal(q.total, "0.02");
  assert(q.items.every((l: any) => money(l.total) >= 0));
  assert.equal(
    q.items.reduce((a: number, l: any) => a + money(l.checkoutDiscount), 0),
    2,
  );
});
test("settled old loan does not age a new borrowing", () => {
  const entries = [
    {
      id: "a",
      businessDate: "2024-01-01",
      createdAtUtc: "a",
      debit: "5000",
      credit: "0",
    },
    {
      id: "b",
      businessDate: "2025-01-01",
      createdAtUtc: "b",
      debit: "0",
      credit: "5000",
    },
    {
      id: "c",
      businessDate: "2025-06-06",
      createdAtUtc: "c",
      debit: "1500",
      credit: "0",
    },
  ];
  const origins = openOrigins(entries);
  assert.equal(origins.length, 1);
  assert.equal(origins[0].businessDate, "2025-06-06");
  assert.equal(origins[0].remaining, 150000);
});
test("partial repayment is applied oldest first with all source dates retained", () => {
  const e = (id: string, d: string, debit: string, credit = "0") => ({
    id,
    businessDate: d,
    createdAtUtc: id,
    debit,
    credit,
  });
  const origins = openOrigins([
    e("a", "2024-01-01", "2000"),
    e("b", "2025-06-06", "1500"),
    e("c", "2025-07-01", "0", "1000"),
  ]);
  assert.deepEqual(
    origins.map((s) => s.remaining),
    [100000, 150000],
  );
});
test("customer credits never settle another customer or branch", () => {
  const base = {
    businessDate: "2025-01-01",
    createdAtUtc: "a",
    branchId: "main",
  };
  const rows = openOrigins([
    { ...base, id: "1", partyId: "a", debit: "0", credit: "1000" },
    { ...base, id: "2", partyId: "b", debit: "500", credit: "0" },
  ]);
  assert.equal(rows[0].partyId, "b");
  assert.equal(rows[0].remaining, 50000);
});
test("reversing a receipt restores its original source rather than inventing new borrowing", () => {
  const base = { partyId: "a", branchId: "main", createdAtUtc: "a" };
  const rows = openOrigins([
    {
      ...base,
      id: "1",
      businessDate: "2024-01-01",
      sourceId: "loan",
      debit: "500",
      credit: "0",
    },
    {
      ...base,
      id: "2",
      businessDate: "2025-01-01",
      sourceId: "receipt",
      debit: "0",
      credit: "200",
    },
    {
      ...base,
      id: "3",
      businessDate: "2026-01-01",
      sourceId: "receipt",
      kind: "PaymentReversal",
      debit: "200",
      credit: "0",
    },
  ]);
  assert.equal(rows.length, 1);
  assert.equal(rows[0].remaining, 50000);
  assert.equal(rows[0].businessDate, "2024-01-01");
});
test("CSV export neutralises spreadsheet formulas and quotes user text", () => {
  const text = csv([{ name: '=HYPERLINK("evil")', note: "a,b\nc" }]).toString();
  assert(text.includes("'=HYPERLINK"));
  assert(text.includes('"a,b\nc"'));
});
test("register CSV supports quoted names, original dates, optional promises and repeated customers", () => {
  const p = validateImport(
    'name,phone,amount,originalDate,address\n"Vahid, Mansuri",9876500001,1500,2025-06-06,"Main, road"\n"Vahid, Mansuri",9876500001,500,2025-08-01,"Main, road"',
  );
  assert.equal(p.rowCount, 2);
  assert.equal(p.totalAmount, "2000.00");
  assert.deepEqual(p.errors, []);
});
test("register import reports original row validation errors", () => {
  const p = validateImport(
    "name,phone,amount,originalDate\nTest,123,1500,2025-06-06",
  );
  assert.equal(p.errors[0].row, 2);
  assert.throws(() => validateImport("name,phone,amount\nTest,9876500001,100"));
});
test("one-file backup encrypts, restores, and detects tampering or wrong keys", () => {
  const key = randomBytes(32).toString("base64"),
    snapshot = {
      format: "invora-shop-v1",
      shopId: "shop",
      collections: { ledger: [{ amount: "1000" }] },
    };
  const bytes = seal(snapshot, key);
  assert(!bytes.toString().includes("ledger"));
  assert.deepEqual(unseal(bytes, key), snapshot);
  assert.throws(() => unseal(bytes, randomBytes(32).toString("base64")));
  const changed = JSON.parse(bytes.toString());
  changed.tag = randomBytes(16).toString("base64");
  assert.throws(() => unseal(Buffer.from(JSON.stringify(changed)), key));
});
test("portable password recovery is independent of a vendor key", () => {
  const snapshot = {
      format: "invora-shop-v1",
      shopId: "one-shop",
      collections: { ledger: [{ debit: "1500.00" }] },
    },
    bytes = passwordBackup(snapshot, "Recovery-password-very-long");
  assert.deepEqual(
    openPasswordBackup(bytes, "Recovery-password-very-long"),
    snapshot,
  );
  assert.throws(() => openPasswordBackup(bytes, "Wrong-password-very-long"));
  assert.throws(() => passwordBackup(snapshot, "short"));
});

test("exchange and finance preserve cash down payment without creating exchange debt", () => {
  const q = quote(
    order({
      exchange: { amount: "5000" },
      finance: { provider: "BAJAJ", customerDownPayment: "2400" },
      payments: [{ method: 1, amount: "2100" }],
      checkoutDiscount: "300",
    }),
    products,
    settings,
  );
  assert.equal(q.financeAssigned, "18100.00");
  assert.equal(q.outstanding, "0.00");
  assert.equal(q.total, "25200.00");
  const partial = quote(
    order({
      exchange: { amount: "5000" },
      finance: { provider: "BAJAJ", customerDownPayment: "2400" },
      payments: [{ method: 2, amount: "1000" }],
    }),
    products,
    settings,
  );
  assert.equal(partial.outstanding, "1400.00");
});

test("a matching financial revision still refreshes an outdated reporting schema", () => {
  assert.equal(
    mirrorIsCurrent({ sheets: "synced", lastMirroredRevision: 10 }, 10),
    false,
  );
  assert.equal(
    mirrorIsCurrent(
      {
        sheets: "synced",
        lastMirroredRevision: 10,
        mirrorSchemaVersion: MIRROR_SCHEMA_VERSION,
      },
      10,
    ),
    true,
  );
  assert.equal(
    mirrorIsCurrent(
      {
        sheets: "failed",
        lastMirroredRevision: 10,
        mirrorSchemaVersion: MIRROR_SCHEMA_VERSION,
      },
      10,
    ),
    false,
  );
  assert.equal(
    mirrorIsCurrent(
      {
        sheets: "synced",
        lastMirroredRevision: 9,
        mirrorSchemaVersion: MIRROR_SCHEMA_VERSION,
      },
      10,
    ),
    false,
  );
});

test("flat purchasing never disables GST on the later sale, inclusive or exclusive", () => {
  const purchase = {
    ...order(),
    purchaseTaxMode: "Flat",
    items: [
      {
        productVariantId: "p",
        quantity: 1,
        unitCost: "10000",
        taxInclusive: true,
      },
    ],
  };
  const bought = quote(purchase, products, settings, true);
  assert.equal(bought.total, "10000.00");
  assert.equal(bought.tax, "0.00");
  const inclusive = quote(
    order({
      purchaseTaxMode: "Flat",
      items: [
        {
          productVariantId: "p",
          quantity: 1,
          unitPrice: "11800",
          taxInclusive: true,
        },
      ],
    }),
    products,
    settings,
  );
  assert.equal(inclusive.taxable, "10000.00");
  assert.equal(inclusive.cgst, "900.00");
  assert.equal(inclusive.sgst, "900.00");
  const exclusive = quote(
    order({
      supplyStateCode: "27",
      items: [
        {
          productVariantId: "p",
          quantity: 1,
          unitPrice: "10000",
          taxInclusive: false,
        },
      ],
    }),
    products,
    settings,
  );
  assert.equal(exclusive.total, "11800.00");
  assert.equal(exclusive.igst, "1800.00");
});
