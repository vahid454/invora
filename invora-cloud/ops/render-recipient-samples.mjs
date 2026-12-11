// Fictional regression samples. Does not connect to Firebase or read shop data.
import { mkdir, writeFile } from "node:fs/promises";
import { quote } from "../lib/core.js";
import { invoiceDocument } from "../lib/invoice-document.js";
const out = new URL(
  "../../artifacts/mobile-release/invora-3.13.0/",
  import.meta.url,
);
await mkdir(out, { recursive: true });
const shop = {
  tradeName: "INVORA SAMPLE MOBILE SHOP",
  legalName: "Sample Mobile Shop",
  address: "Main Market, Bhopal, Madhya Pradesh",
  phone: "9876500000",
  gstRegistered: true,
  gstin: "23ABCDE1234F1Z5",
  stateCode: "23",
};
const q = quote(
  {
    businessDate: "2026-12-06",
    supplyStateCode: "23",
    items: [
      {
        productVariantId: "p",
        quantity: 1,
        unitPrice: "23600",
        taxInclusive: true,
      },
    ],
    payments: [{ method: 1, amount: "2100" }],
    finance: { provider: "BAJAJ", customerDownPayment: "2400" },
    checkoutDiscount: "300",
  },
  [
    {
      id: "p",
      name: "Sample Phone",
      ram: "8 GB",
      storage: "128 GB",
      color: "Black",
      hsn: "85171300",
      rate: "18.00",
    },
  ],
  shop,
);
const bill = {
  ...q,
  number: "SAMPLE-2026-0001",
  businessDate: "2026-12-06",
  supplyStateName: "Madhya Pradesh",
  customerSnapshot: {
    name: "Account customer",
    phone: "9876500001",
    address: "Account address",
  },
  billToSnapshot: {
    name: "Family recipient",
    businessName: "Recipient Electronics Private Limited",
    phone: "9876500002",
    alternatePhone: "9876500003",
    address: "Shop 12, First Floor, Main Market, Bhopal, Madhya Pradesh 462001",
    gstin: "23ABCDE1234F1Z5",
    stateCode: "23",
  },
  finance: { provider: "BAJAJ", reference: "SAMPLE-ONLY" },
  request: { payments: [{ method: 1, amount: "2100" }] },
  items: q.items.map((l) => ({ ...l, identifiers: ["IMEI: 356789012345678"] })),
  note: "Collection note remains on the customer account. Fictional sample.",
};
for (const [file, title, doc] of [
  ["Invoice-alternate-recipient-SAMPLE.pdf", "Tax Invoice", bill],
  [
    "Credit-note-alternate-recipient-SAMPLE.pdf",
    "Credit Note",
    { ...bill, number: "SAMPLE-CN-0001", originalInvoice: bill.number },
  ],
])
  await writeFile(new URL(file, out), await invoiceDocument(title, shop, doc));
console.log("Fictional invoice and credit note samples rendered.");
