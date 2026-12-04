import { execFileSync } from "node:child_process";
import { randomUUID, randomBytes, createHash } from "node:crypto";
import fs from "node:fs/promises";
import { initializeApp, deleteApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";

// This checks a temporary, isolated deployment tenant. No email is sent, no bank
// payment is initiated, and every record/user created here is removed in finally.
const project = "smartplaza-12656",
  api = "https://asia-south1-smartplaza-12656.cloudfunctions.net/retail/api/v1";
execFileSync("firebase", ["projects:list", "--json"], {
  stdio: ["ignore", "pipe", "pipe"],
});
const accounts = JSON.parse(
  execFileSync("firebase", ["login:list", "--json"], {
    stdio: ["ignore", "pipe", "pipe"],
  }),
).result;
const token = accounts.find((a) => a.user.email === "vahidmansuri702@gmail.com")
  .tokens.access_token;
const app = initializeApp({
    projectId: project,
    credential: {
      getAccessToken: async () => ({ access_token: token, expires_in: 3600 }),
    },
  }),
  auth = getAuth(app);
const uid = "invora-smoke-" + randomUUID(),
  email = uid + "@example.invalid",
  password = randomBytes(30).toString("base64url");
const shopId = createHash("sha256")
  .update(JSON.stringify(["invora-shop", uid]))
  .digest("hex")
  .slice(0, 32);
const source = await fs.readFile(
  new URL("../../invora-app/lib/firebase_options.dart", import.meta.url),
  "utf8",
);
const webKey = source
  .split("static const FirebaseOptions web")[1]
  .match(/apiKey:\s*'([^']+)'/)[1];
let idToken;
let created = false;
const checks = [];
const assert = (value, message) => {
  if (!value) throw new Error(message);
  checks.push(message);
};
async function google(url, body, method) {
  const r = await fetch(url, {
    method: method ?? (body ? "POST" : "GET"),
    headers: {
      Authorization: "Bearer " + token,
      "Content-Type": "application/json",
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  if (!r.ok)
    throw new Error("Operator cleanup/API failed with HTTP " + r.status);
  return r.status === 204 ? {} : r.json();
}
async function request(
  path,
  body,
  method,
  stableKey = randomUUID(),
  binary = false,
) {
  const r = await fetch(api + path, {
    method: method ?? (body ? "POST" : "GET"),
    headers: {
      Authorization: "Bearer " + idToken,
      "Content-Type": "application/json",
      "Idempotency-Key": stableKey,
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  if (!r.ok) {
    const error = await r.json();
    throw new Error(
      "Invora HTTP " + r.status + ": " + (error.title ?? "request failed"),
    );
  }
  return binary ? Buffer.from(await r.arrayBuffer()) : r.json();
}
const db = `https://firestore.googleapis.com/v1/projects/${project}/databases/(default)/documents`;
async function descendants(parent) {
  let ids = [],
    page;
  do {
    const d = await google(parent + ":listCollectionIds", {
      pageSize: 1000,
      ...(page ? { pageToken: page } : {}),
    });
    ids.push(...(d.collectionIds ?? []));
    page = d.nextPageToken;
  } while (page);
  const result = [];
  for (const col of ids) {
    let page;
    do {
      const d = await google(
        parent +
          "/" +
          encodeURIComponent(col) +
          "?pageSize=1000&showMissing=true" +
          (page ? "&pageToken=" + encodeURIComponent(page) : ""),
      );
      for (const row of d.documents ?? []) {
        result.push(row);
        result.push(
          ...(await descendants(
            "https://firestore.googleapis.com/v1/" + row.name,
          )),
        );
      }
      page = d.nextPageToken;
    } while (page);
  }
  return result;
}
try {
  await auth.createUser({
    uid,
    email,
    password,
    emailVerified: true,
    displayName: "Deployment check",
  });
  created = true;
  const signed = await fetch(
    `https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=${webKey}`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    },
  );
  const session = await signed.json();
  if (!signed.ok)
    throw new Error("Firebase sign-in failed: " + session.error?.message);
  idToken = session.idToken;
  await request("/shops/register", {
    name: "Deployment check",
    shopName: "INVORA DEPLOYMENT CHECK",
    phone: "9999999999",
    address: "Temporary deployment test",
    stateCode: "23",
  });
  assert(
    (await request("/me")).isOwner === true,
    "Verified Firebase sign-in and shop isolation",
  );
  for (const route of [
    "/business/",
    "/branches/",
    "/billing-context",
    "/gst-states",
  ])
    await request(route);
  checks.push("All four workspace bootstrap endpoints");
  const startup=await request('/workspace/bootstrap'),catalog=await request('/catalog/lookups');
  assert(startup.branches.length>0 && startup.business.tradeName && startup.states.length>0,
    'Combined one-request workspace bootstrap');
  assert(catalog.categories.length>0 && catalog.taxes.length>0,'Combined one-request catalogue lookups');
  const settings = await request("/settings");
  await request(
    "/settings",
    {
      ...settings,
      address: "Temporary deployment test",
      stateCode: "23",
      gstRegistered: true,
      gstin: "23ABCDE1234F1Z5",
    },
    "PUT",
  );
  const customer = await request("/customers", {
    name: "Deployment test customer",
    phone: "9999999998",
    stateCode: "23",
    address: "Temporary test address",
  });
  const item = await request("/inventory/quick-accessories", {
    branchId: "main",
    quantity: 2,
    unitCost: "100.00",
    product: {
      name: "DEPLOYMENT TEST CABLE",
      brand: "Generic",
      category: "Accessories",
      hsn: "85444299",
      taxRateId: "tax18",
      sellingPrice: "118.00",
    },
  });
  const body = {
    branchId: "main",
    customerId: customer,
    businessDate: "2026-11-28",
    supplyStateCode: "23",
    items: [
      {
        productVariantId: item.product.id,
        quantity: 1,
        unitPrice: "118.00",
        taxInclusive: true,
      },
    ],
    payments: [{ method: 2, amount: "18.00" }],
  };
  const quote = await request("/sales/quote", body);
  assert(
    quote.total === "118.00" && quote.cgst === "9.00" && quote.sgst === "9.00",
    "Server GST calculation",
  );
  const draft = await request("/sales", {
    ...body,
    quoteToken: quote.quoteToken,
  });
  await request(`/sales/${draft.id}/complete`, {
    quoteToken: quote.quoteToken,
  });
  assert(
    (await request("/lenden/summary?branchId=main")).lenaHai === "100.00",
    "Invoice, stock and unified ledger posted together",
  );
  const key = randomUUID(),
    payment = {
      branchId: "main",
      partyId: customer,
      businessDate: "2026-11-28",
      amount: "100.00",
      method: 1,
    };
  await request("/payments", payment, "POST", key);
  await request("/payments", payment, "POST", key);
  assert(
    (await request("/lenden/summary?branchId=main")).lenaHai === "0.00",
    "Later payment and safe replay settle the same ledger",
  );
  assert(
    (await request(`/sales/${draft.id}`)).outstanding === "0.00",
    "Invoice remaining reflects later money receipts",
  );
  assert(
    (await request("/inventory/balances?branchId=main")).items[0].quantity ===
      1,
    "Quantity stock reduced once",
  );
  const received = await request("/inventory/receive", {
    branchId: "main",
    quantity: 2,
    unitCost: "100.00",
    product: {
      name: "DEPLOYMENT CHECK PHONE",
      category: "Mobile",
      brand: "Samsung",
      hsn: "85171300",
      taxRateId: "tax18",
      sellingPrice: "118.00",
    },
    deviceStock: [
      {
        device: { imei1: "359111111111111" },
        color: "Blue",
        ram: "8 GB",
        storage: "128 GB",
      },
      {
        device: { imei1: "359222222222222" },
        color: "Green",
        ram: "12 GB",
        storage: "256 GB",
        sellingPrice: "156.00",
      },
    ],
  });
  assert(
    received.units.length === 2 && received.units[1].sellingPrice === "156.00",
    "Unified category-driven receiving with per-device memory, colour and price",
  );
  assert(
    (await request("/inventory/stock?branchId=main")).totalItems === 3,
    "All stock combines tracked devices and quantity accessories",
  );
  await request(`/sales/${draft.id}/notes`, {
    note: "Deployment check: call after 6 PM",
  });
  assert(
    (await request(`/sales/${draft.id}`)).invoiceNotes.length === 1 &&
      (await request("/lenden/summary?branchId=main")).lenaHai === "0.00",
    "Later invoice notes append without changing money",
  );
  const bill = await request(
    `/invoices/${draft.id}/pdf`,
    null,
    "GET",
    randomUUID(),
    true,
  );
  assert(bill.subarray(0, 4).toString() === "%PDF", "Live invoice PDF");
  await request("/lenden/entries", {
    branchId: "main",
    customerId: customer,
    amount: "500.00",
    method: 1,
    businessDate: "2025-06-06",
    direction: "Out",
    note: "Deployment source-date check",
  });
  const sheet = await request(
    "/lenden/accounts/call-sheet/pdf?branchId=main&filter=owed",
    null,
    "GET",
    randomUUID(),
    true,
  );
  assert(
    sheet.subarray(0, 4).toString() === "%PDF",
    "Live A4 collection report",
  );
  await fs.mkdir(
    new URL("../../artifacts/mobile-release/invora-3.8.0/", import.meta.url),
    { recursive: true },
  );
  await fs.writeFile(
    new URL(
      "../../artifacts/mobile-release/invora-3.8.0/TEST-invoice.pdf",
      import.meta.url,
    ),
    bill,
  );
  await fs.writeFile(
    new URL(
      "../../artifacts/mobile-release/invora-3.8.0/TEST-collection.pdf",
      import.meta.url,
    ),
    sheet,
  );
  const searched = await request('/lenden/accounts?branchId=main&search=Deployment%20source-date&originalFrom=2025-06-06&originalTo=2025-06-06');
  assert(searched.totalItems === 1 && searched.items[0].origins.every(o => o.businessDate === '2025-06-06'), 'Live note search and per-source original date range');
  assert(searched.items[0].origins[0].originalAmount === '500.00', 'Live ledger original amount is preserved after partial repayment');
  const businessPdf = await request('/reports/business/pdf?branchId=main&from=2026-11-01&to=2026-11-30&finance=BAJAJ', null, 'GET', randomUUID(), true);
  assert(businessPdf.subarray(0,4).toString() === '%PDF', 'Filtered A4 business summary');
  await fs.writeFile(new URL('../../artifacts/mobile-release/invora-3.8.0/TEST-business.pdf',import.meta.url),businessPdf);
  const ledgerCsv = await request('/lenden/accounts/export?branchId=main&filter=owed', null, 'GET', randomUUID(), true);
  assert(ledgerCsv.toString().includes('Original date') && ledgerCsv.toString().includes('Remaining for this entry INR'), 'Readable per-source collection CSV');
  await fs.writeFile(new URL('../../artifacts/mobile-release/invora-3.8.0/TEST-collection.csv',import.meta.url),ledgerCsv);
  const beforeQuote = await request("/lenden/summary?branchId=main");
  const qb = {
    branchId: "main",
    customerId: customer,
    businessDate: "2026-11-28",
    supplyStateCode: "23",
    note: "Deployment quotation check",
    items: [
      {
        productVariantId: item.product.id,
        quantity: 1,
        unitPrice: "118",
        taxInclusive: true,
      },
    ],
  };
  const qr = await request("/sales/quote", qb),
    saved = await request("/quotations", { ...qb, quoteToken: qr.quoteToken });
  assert(
    (await request("/lenden/summary?branchId=main")).lenaHai ===
      beforeQuote.lenaHai,
    "Quotation preserves current money balance",
  );
  const qp = await request(
    `/quotations/${saved.id}/pdf`,
    null,
    "GET",
    randomUUID(),
    true,
  );
  assert(qp.subarray(0, 4).toString() === "%PDF", "Live quotation A4 PDF");
  const traded = {
    branchId: "main",
    customerId: customer,
    businessDate: "2026-11-28",
    supplyStateCode: "23",
    items: [
      {
        productVariantId: received.product.id,
        stockUnitId: received.units[0].id,
        quantity: 1,
        unitPrice: "25500",
        taxInclusive: true,
      },
    ],
    exchange: {
      amount: "5000",
      oldDevice: { name: "DEPLOYMENT OLD PHONE", brand: "" },
      device: {},
    },
    finance: { provider: "BAJAJ", customerDownPayment: "2400" },
    payments: [{ method: 1, amount: "1100" }],
    checkoutDiscount: "300",
  };
  const tq = await request("/sales/quote", traded),
    td = await request("/sales", { ...traded, quoteToken: tq.quoteToken });
  await request(`/sales/${td.id}/complete`, { quoteToken: tq.quoteToken });
  assert(
    tq.financeAssigned === "18100.00" &&
      (await request(`/sales/${td.id}`)).outstanding === "1000.00",
    "Live exchange with optional brand, finance, split contribution and discount posts correctly",
  );
  const pulse = await request(
    "/reports/business?branchId=main&from=2026-11-28&to=2026-11-28",
  );
  assert(
    pulse.phonesSold === 1 &&
      pulse.downPaymentReceived === "1100.00" &&
      pulse.financeProviders[0].assigned === "18100.00",
    "Live business report separates actual cash, phones and finance providers",
  );
  await fs.writeFile(
    new URL(
      "../../artifacts/mobile-release/invora-3.8.0/TEST-quotation.pdf",
      import.meta.url,
    ),
    qp,
  );
  const grouped = await request("/inventory/groups?branchId=main");
  assert(grouped.totalItems >= 2, "Live grouped stock with model quantities");
  const job = await request("/repairs", {
    branchId: "main",
    customerId: customer,
    model: "DEPLOYMENT TEST REPAIR",
    reportedIssue: "Test charging inspection",
    estimate: "236",
    businessDate: "2026-11-29",
  });
  const repairAction = async (action, body = {}) => {
    const current = await request(`/repairs/${job.id}`);
    return request(`/repairs/${job.id}/${action}`, {
      expectedRevision: current.revision,
      ...body,
    });
  };
  await repairAction("approve-estimate", {
    customerName: "Deployment test customer",
    channel: "In person",
  });
  await repairAction("parts", {
    productVariantId: item.product.id,
    quantity: 1,
  });
  assert(
    (await request("/inventory/balances?branchId=main")).items.find(
      (r) => r.productVariantId === item.product.id,
    ).quantity === 0,
    "Live repair consumes parts exactly once",
  );
  await repairAction("status", { status: "Repairing" });
  await repairAction("status", { status: "Ready" });
  const service = await repairAction("prepare-invoice");
  const repairBody = {
    branchId: "main",
    customerId: customer,
    businessDate: "2026-11-29",
    supplyStateCode: "23",
    repairJobId: job.id,
    items: [
      {
        productVariantId: service.product.id,
        quantity: 1,
        unitPrice: "236",
        taxInclusive: true,
      },
    ],
    payments: [{ method: 1, amount: "236" }],
  };
  const rq = await request("/sales/quote", repairBody),
    rd = await request("/sales", { ...repairBody, quoteToken: rq.quoteToken });
  await request(`/sales/${rd.id}/complete`, {});
  assert(
    (await request(`/sales/${rd.id}`)).outstanding === "0.00",
    "Live paid repair invoice creates no customer debt",
  );
  await repairAction("status", {
    status: "Delivered",
    customerName: "Deployment test customer",
  });
  assert(
    (await request(`/repairs/${job.id}`)).status === "Delivered",
    "Live repair delivery acknowledgement",
  );
  const opened = await request("/shifts", {
      branchId: "main",
      openingCash: "0",
    }),
    shift = await request(`/shifts/${opened.id}`);
  await request(`/shifts/${opened.id}/close`, {
    expectedRevision: shift.revision,
    actualCash: "0",
  });
  assert(
    (await request(`/shifts/${opened.id}`)).status === "Closed",
    "Live cash shift closing",
  );
  const repairPdf = await request(
    `/invoices/${rd.id}/pdf`,
    null,
    "GET",
    randomUUID(),
    true,
  );
  await fs.writeFile(
    new URL(
      "../../artifacts/mobile-release/invora-3.8.0/TEST-repair-invoice.pdf",
      import.meta.url,
    ),
    repairPdf,
  );
  const stockDetail = await request(
    `/inventory/${received.units[1].id}/details`,
  );
  assert(
    stockDetail.unit.id === received.units[1].id &&
      stockDetail.model.id === received.product.id,
    "Live item details load the correct device and model",
  );
  const model = await request(`/products/${received.product.id}`);
  await request(
    `/products/${model.id}`,
    {
      ...model,
      expectedRevision: model.revision,
      name: "DEPLOYMENT EDITED PHONE",
      itemType: "Smartphone",
      brand: "Generic",
    },
    "PUT",
  );
  assert(
    (await request(`/inventory/${received.units[1].id}/details`)).current
      .brand === "Generic",
    "Live model editing updates current stock metadata",
  );
  const supplier = await request("/suppliers", {
    name: "Deployment flat supplier",
    phone: "9999999901",
    stateCode: "23",
  });
  const flatPurchase = {
    branchId: "main",
    supplierId: supplier.id ?? supplier,
    supplierInvoice: "DEPLOY-FLAT-1",
    businessDate: "2026-11-29",
    purchaseTaxMode: "Flat",
    items: [
      {
        productVariantId: item.product.id,
        quantity: 1,
        unitCost: "100",
        taxInclusive: true,
      },
    ],
  };
  const pq = await request("/purchases/quote", flatPurchase),
    pd = await request("/purchases", {
      ...flatPurchase,
      quoteToken: pq.quoteToken,
    });
  await request(`/purchases/${pd.id}/complete`, {});
  const purchaseStats = await request('/dashboard/summary?branchId=main&from=2026-11-29&to=2026-11-29');
  assert(purchaseStats.purchaseInvoices === 1 && purchaseStats.purchaseValue === '100.00',
    'Live dashboard totals only completed purchases in selected period');
  const otherDayStats = await request('/dashboard/summary?branchId=main&from=2026-11-30&to=2026-11-30');
  assert(otherDayStats.purchaseValue === '0.00', 'Live dashboard purchase date filters exclude other days');

  const afterFlat = await request("/sales/quote", {
    ...body,
    items: [
      {
        productVariantId: item.product.id,
        quantity: 1,
        unitPrice: "118",
        taxInclusive: true,
      },
    ],
  });
  assert(
    pq.tax === "0.00" && afterFlat.cgst === "9.00" && afterFlat.sgst === "9.00",
    "Live flat purchase and later sale keep supplier tax separate from sales GST",
  );
  const timings=[];
  for (const path of ['/workspace/bootstrap','/catalog/lookups','/dashboard/summary?branchId=main',
    '/inventory/groups?branchId=main','/sales?branchId=main','/customers','/lenden/accounts?branchId=main',
    '/reports/business?branchId=main','/purchases?branchId=main','/repairs?branchId=main','/expenses?branchId=main']) {
    const samples=[];
    for(let i=0;i<3;i++){const begin=performance.now();await request(path);samples.push(Math.round(performance.now()-begin));}
    timings.push({route:path.split('?')[0],milliseconds:samples});
  }
  await fs.writeFile(new URL('../../artifacts/mobile-release/invora-3.8.0/performance-live.json',import.meta.url),
    JSON.stringify({environment:'isolated live test shop; small synthetic dataset',timings},null,2));
  console.log(
    JSON.stringify({
      liveChecksPassed: checks,
      temporaryTenant: true,
      realMoneyTransferred: false,
    }),
  );
} finally {
  if (created) {
    const children = await descendants(db + "/shops/" + shopId);
    const paths = [
      ...children.map((d) => d.name),
      `projects/${project}/databases/(default)/documents/shops/${shopId}`,
      `projects/${project}/databases/(default)/documents/profiles/${uid}`,
    ];
    for (let i = 0; i < paths.length; i += 250)
      await google(db + ":commit", {
        writes: paths.slice(i, i + 250).map((name) => ({ delete: name })),
      });
    await auth.deleteUser(uid);
    console.log(
      "Removed temporary deployment shop and test login. No owner shop was touched.",
    );
  }
  await deleteApp(app);
}
