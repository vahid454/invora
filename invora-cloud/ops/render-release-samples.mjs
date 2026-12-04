// Fictional release documents; never reads or changes a shop database.
import { mkdir, writeFile } from "node:fs/promises";
import { quote } from "../lib/core.js";
import { pdf } from "../lib/documents.js";
import { invoiceDocument } from "../lib/invoice-document.js";
const out = new URL(
  "../../artifacts/mobile-release/invora-3.4.0/",
  import.meta.url,
);
await mkdir(out, { recursive: true });
const shop = {
  tradeName: "SMART PLAZA — SAMPLE",
  legalName: "Smart Plaza",
  address: "Main Road, Sarangpur, Madhya Pradesh 465697",
  phone: "9876543210",
  email: "shop@example.invalid",
  gstRegistered: true,
  gstin: "23ABCDE1234F1Z5",
  stateCode: "23",
};
for (const count of [3, 28]) {
  const products = Array.from({ length: count }, (_, i) => ({
    id: "p" + i,
    name: i % 2 ? "Samsung Galaxy S25 FE" : "OPPO A6X 5G",
    brand: "",
    ram: "8 GB",
    storage: "128 GB",
    color: i % 2 ? "Graphite" : "Green",
    hsn: "85171300",
    rate: "18.00",
  }));
  const b = {
    businessDate: "2026-11-28",
    supplyStateCode: "23",
    items: products.map((p) => ({
      productVariantId: p.id,
      quantity: 1,
      unitPrice: "25500",
      taxInclusive: true,
    })),
    finance: { provider: "BAJAJ", customerDownPayment: "3400" },
    checkoutDiscount: "300",
  };
  const q = quote(b, products, shop);
  const bill = {
    ...q,
    number: "INV-SP-MAIN-28Nov26-000001",
    businessDate: b.businessDate,
    supplyStateName: "Madhya Pradesh",
    customerSnapshot: {
      name: "SAMPLE CUSTOMER",
      phone: "9876500001",
      address: "Main Market, Sarangpur",
    },
    finance: { provider: "BAJAJ", reference: "SAMPLE-REF" },
    note: "Customer asked for Saturday collection. Call after 6 PM.",
    items: q.items.map((l, i) => ({
      ...l,
      identifiers: ["IMEI: " + String(356789012340000 + i)],
    })),
  };
  await writeFile(
    new URL(`Invoice-${count}-items-SAMPLE.pdf`, out),
    await invoiceDocument(
      "Tax Invoice",
      { ...shop, printPaymentInfo: true },
      {
        ...bill,
        request: {
          payments: [
            { method: 1, amount: "1100" },
            { method: 2, amount: "1000" },
          ],
        },
      },
    ),
  );
  if (count === 3)
    await writeFile(
      new URL("Quotation-SAMPLE.pdf", out),
      await invoiceDocument("QUOTATION", shop, {
        ...bill,
        number: "Q-SP-MAIN-28Nov26-000001",
        validUntil: "2026-12-05",
        isQuotation: true,
      }),
    );
}
const repairBill = {
  number: "INV-SAMPLE-REPAIR-1",
  businessDate: "2026-11-29",
  supplyStateName: "Madhya Pradesh",
  customerSnapshot: { name: "SAMPLE CUSTOMER", phone: "9876500001" },
  total: "590.00",
  taxable: "500.00",
  cgst: "45.00",
  sgst: "45.00",
  igst: "0.00",
  taxTotal: "90.00",
  checkoutDiscount: "0.00",
  items: [
    {
      id: "r1",
      description: "Repair R-SAMPLE-1 · Galaxy S24 FE",
      name: "Charging port service",
      quantity: 1,
      unitPrice: "590.00",
      taxInclusive: true,
      hsn: "9987",
      rate: "18.00",
      taxable: "500.00",
      cgst: "45.00",
      sgst: "45.00",
      igst: "0.00",
      total: "590.00",
      repairServiceJobId: "sample-job",
    },
  ],
  request: { payments: [{ method: 2, amount: "590.00" }] },
};
await writeFile(
  new URL("Repair-service-invoice-SAMPLE.pdf", out),
  await invoiceDocument(
    "Tax Invoice",
    { ...shop, printPaymentInfo: true },
    repairBill,
  ),
);
await writeFile(
  new URL("Compact-invoice-SAMPLE.pdf", out),
  await invoiceDocument(
    "Tax Invoice",
    { ...shop, invoiceLayout: "compact", printPaymentInfo: true },
    repairBill,
  ),
);
await writeFile(
  new URL("Repair-intake-SAMPLE.pdf", out),
  await pdf(
    "Repair intake / estimate — not a tax invoice",
    shop,
    [
      {
        number: "R-SAMPLE-1 / 29 Nov 2026",
        customer: "SAMPLE CUSTOMER",
        device: "Galaxy S24 FE\nCharging fault; case received",
        estimate: "INR 590.00\nAwaiting customer approval",
      },
    ],
    [
      { key: "number", label: "Job / date", width: 100 },
      { key: "customer", label: "Customer", width: 115 },
      { key: "device", label: "Device / condition / issue", width: 205 },
      { key: "estimate", label: "Estimate / status", width: 107 },
    ],
  ),
);
console.log("Created fictional invoice, quotation and repair samples.");
