import {FieldValue} from 'firebase-admin/firestore';
import { test, before, after } from "node:test";
import assert from "node:assert/strict";
import { initializeApp, deleteApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { randomUUID } from "node:crypto";
import { command, context, db, provision, read } from "../../src/store.js";
import { getRoute, postRoute, exportRows } from "../../src/retail.js";
import { hash, type Row } from "../../src/core.js";
import { app } from "../../src/http.js";
import { pdf, collectionRows, collectionColumns } from "../../src/documents.js";
import { snapshot, seal, unseal } from "../../src/sync.js";
import { restoreToEmulator } from "../../src/recovery.js";
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
  type RulesTestEnvironment,
} from "@firebase/rules-unit-testing";
import { doc, getDoc, setDoc } from "firebase/firestore";
import { readFileSync } from "node:fs";

assert(
  process.env.FIRESTORE_EMULATOR_HOST &&
    process.env.FIREBASE_AUTH_EMULATOR_HOST,
  "Use the isolated Firebase emulators.",
);
const admin = initializeApp({ projectId: "demo-invora" });
let rules: RulesTestEnvironment;
before(async () => {
  rules = await initializeTestEnvironment({
    projectId: "demo-invora",
    firestore: {
      rules: readFileSync("firestore.rules", "utf8"),
      host: "127.0.0.1",
      port: 8085,
    },
  });
});
after(async () => {
  await rules.cleanup();
  await deleteApp(admin);
});
test("a changed reviewed quote cannot post until explicitly reviewed again", async () => {
  const f = await fixture(),
    pid = await customer(f),
    added = await quick(f);
  const body = {
    branchId: "main",
    customerId: pid,
    businessDate: "2026-11-28",
    supplyStateCode: "23",
    items: [
      {
        productVariantId: added.product.id,
        quantity: 1,
        unitPrice: "118",
        taxInclusive: true,
      },
    ],
  };
  const draft = await f.post("/sales", body);
  const current = await f.get(`/products/${added.product.id}`);
  await f.post(`/products/${added.product.id}`, {
    ...current,
    sellingPrice: "120",
  });
  await assert.rejects(
    () => f.post(`/sales/${draft.id}/complete`, {}),
    /changed/,
  );
  assert.equal((await f.get("/inventory/balances")).items[0].quantity, 10);
  const fresh = await read(f.actor, (u) => postRoute(u, "/sales/quote", body));
  await f.post(`/sales/${draft.id}/complete`, { quoteToken: fresh.quoteToken });
  assert.equal((await f.get("/inventory/balances")).items[0].quantity, 9);
});
test("invoice remaining updates after later receipts without settling another customer", async () => {
  const f = await fixture(),
    a = await customer(f),
    b = await customer(f, { name: "Other customer", phone: "9876500002" }),
    added = await quick(f);
  const first = await sell(f, a, added.product.id),
    second = await sell(f, b, added.product.id);
  await f.post("/payments", {
    branchId: "main",
    partyId: a,
    amount: "118",
    method: 2,
    businessDate: "2026-11-28",
  });
  assert.equal((await f.get(`/sales/${first.id}`)).outstanding, "0.00");
  const list = (await f.get("/sales")).items;
  assert.equal(list.find((s: Row) => s.id === second.id).outstanding, "118.00");
});
test("a fully paid return and refund do not re-age an unrelated old loan", async () => {
  const f = await fixture(),
    pid = await customer(f),
    added = await quick(f);
  await f.post("/lenden/entries", {
    branchId: "main",
    customerId: pid,
    direction: "Out",
    amount: "500",
    businessDate: "2024-01-01",
  });
  const sale = await sell(f, pid, added.product.id, {
    payments: [{ method: 1, amount: "118" }],
  });
  await f.post(`/sales/${sale.id}/returns`, {
    businessDate: "2026-11-28",
    reason: "Return",
    items: [
      { saleItemId: sale.items[0].id, quantity: 1, disposition: "Restock" },
    ],
    refund: { amount: "118", method: 1 },
  });
  const row = (await f.get("/lenden/accounts")).items[0];
  assert.equal(row.netBalance, "500.00");
  assert.equal(row.origins.length, 1);
  assert.equal(row.origins[0].businessDate, "2024-01-01");
  assert.equal(row.origins[0].remaining, "500.00");
});
test("supplier duplicate invoices cannot receive stock twice under a different request key", async () => {
  const f = await fixture(),
    supplier = await f.post("/suppliers", {
      name: "Supplier",
      phone: "9876500010",
      stateCode: "23",
    }),
    added = await quick(f),
    body = {
      branchId: "main",
      supplierId: supplier,
      supplierInvoice: "SUP/001",
      businessDate: "2026-11-28",
      items: [
        {
          productVariantId: added.product.id,
          quantity: 1,
          unitCost: "100",
          taxInclusive: true,
        },
      ],
    };
  const a = await f.post("/purchases", body),
    b = await f.post("/purchases", body);
  await f.post(`/purchases/${a.id}/complete`, {});
  await assert.rejects(
    () => f.post(`/purchases/${b.id}/complete`, {}),
    /already received/,
  );
  assert.equal((await f.get("/inventory/balances")).items[0].quantity, 11);
});
async function fixture() {
  const uid = randomUUID();
  await provision(uid, `${uid}@example.test`, {
    name: "Owner",
    shopName: "Test Mobile Shop",
    phone: "9876500000",
  });
  const actor = await context(uid);
  return {
    actor,
    post: async (path: string, b: Row, key = randomUUID()) => {
      if (path === "/sales" || path === "/purchases") {
        const q = await read(actor, (u) => postRoute(u, path + "/quote", b));
        b = { ...b, quoteToken: q.quoteToken };
      }
      return command(actor, key, path, b, (u) => postRoute(u, path, b));
    },
    get: (path: string, q: Row = {}) =>
      read(actor, (u) => getRoute(u, path, q)),
  };
}
async function customer(
  f: Awaited<ReturnType<typeof fixture>>,
  extra: Row = {},
) {
  return f.post("/customers", {
    name: "Customer",
    phone: "9876500001",
    stateCode: "23",
    address: "Main road",
    ...extra,
  });
}
async function stock(
  f: Awaited<ReturnType<typeof fixture>>,
  serialized = false,
) {
  return f.post("/products/with-stock", {
    branchId: "main",
    quantity: serialized ? 1 : 10,
    unitCost: "100.00",
    product: {
      name: "Phone or charger",
      category: serialized ? "Mobile" : "Accessories",
      brand: "Samsung",
      taxRateId: "tax18",
      hsn: serialized ? "85171300" : "85044090",
      sellingPrice: "118.00",
      serialized,
    },
    deviceStock: serialized
      ? [
          {
            device: { imei1: "356789012345678" },
            color: "Blue",
            ram: "8 GB",
            storage: "128 GB",
          },
        ]
      : [],
  });
}
async function quick(f: Awaited<ReturnType<typeof fixture>>) {
  return f.post("/inventory/quick-accessories", {
    branchId: "main",
    quantity: 10,
    unitCost: "100",
    product: {
      name: "Cable",
      category: "Accessories",
      brand: "Generic",
      taxRateId: "tax18",
      hsn: "85444299",
      sellingPrice: "118",
    },
  });
}
async function sell(
  f: Awaited<ReturnType<typeof fixture>>,
  partyId: string,
  pid: string,
  extra: Row = {},
) {
  const draft = await f.post("/sales", {
    branchId: "main",
    customerId: partyId,
    businessDate: "2026-11-28",
    supplyStateCode: "23",
    items: [
      {
        productVariantId: pid,
        quantity: 1,
        unitPrice: "118",
        taxInclusive: true,
      },
    ],
    ...extra,
  });
  await f.post(`/sales/${draft.id}/complete`, {});
  return f.get(`/sales/${draft.id}`);
}

test("owner registration is idempotent and creates isolated blank categories, not demo money", async () => {
  const f = await fixture();
  assert.equal((await f.get("/categories")).length, 3);
  assert.equal((await f.get("/lenden/accounts")).totalItems, 0);
  assert.equal((await f.get("/inventory")).totalItems, 0);
  const x = await provision(f.actor.id, f.actor.email, {
    name: "Owner",
    shopName: "Test Mobile Shop",
  });
  assert.equal(x.id, f.actor.shopId);
});
test("cross-shop document IDs never access another shop", async () => {
  const a = await fixture(),
    b = await fixture();
  const pid = await customer(a);
  await assert.rejects(() => b.get(`/customers/${pid}`), /not found/);
});
test("direct clients cannot self-grant ownership, edit stock or rewrite a ledger", async () => {
  const f = await fixture();
  const client = rules
    .authenticatedContext(f.actor.id, { email_verified: true })
    .firestore();
  await assertFails(
    setDoc(doc(client, `shops/${f.actor.shopId}/members/${f.actor.id}`), {
      isOwner: true,
    }),
  );
  await assertFails(
    setDoc(doc(client, `shops/${f.actor.shopId}/ledger/forged`), {
      amount: "10000",
    }),
  );
  await assertFails(getDoc(doc(client, `shops/${f.actor.shopId}/parties/any`)));
  await assertSucceeds(getDoc(doc(client, `profiles/${f.actor.id}`)));
});
test("unverified email cannot read even its profile", async () => {
  const f = await fixture(),
    client = rules
      .authenticatedContext(f.actor.id, { email_verified: false })
      .firestore();
  await assertFails(getDoc(doc(client, `profiles/${f.actor.id}`)));
});
test("staff permission and branch restrictions are enforced on the server", async () => {
  const f = await fixture(),
    uid = randomUUID();
  await db().doc(`profiles/${uid}`).set({ shopId: f.actor.shopId });
  await db()
    .doc(`shops/${f.actor.shopId}/members/${uid}`)
    .set({
      isOwner: false,
      isActive: true,
      displayName: "Cashier",
      permissions: ["sales.view"],
      branchIds: ["main"],
    });
  const staff = await context(uid);
  await assert.rejects(
    () =>
      command(staff, randomUUID(), "/lenden/entries", {}, (u) =>
        postRoute(u, "/lenden/entries", {}),
      ),
    /role/,
  );
  await assert.rejects(
    () => read(staff, async (u) => u.branch("other")),
    /branch/,
  );
});
test("idempotent receipt retries produce one movement and reject changed payload", async () => {
  const f = await fixture(),
    pid = await customer(f),
    key = randomUUID(),
    body = {
      branchId: "main",
      partyId: pid,
      amount: "1000",
      method: 1,
      businessDate: "2026-11-28",
    };
  const first = await f.post("/payments", body, key),
    second = await f.post("/payments", body, key);
  assert.equal(first.id, second.id);
  await assert.rejects(
    () => f.post("/payments", { ...body, amount: "2000" }, key),
    /different values/,
  );
  assert.equal((await f.get("/payments")).totalItems, 1);
  assert.equal(
    (await f.get("/lenden/accounts")).items[0].netBalance,
    "-1000.00",
  );
});
test("opening stock and scan return full model and identity", async () => {
  const f = await fixture();
  await stock(f, true);
  const scan = await f.get("/inventory/scan", {
    value: "356789012345678",
    branchId: "main",
  });
  assert.equal(scan.kind, "unit");
  assert.equal(scan.product.id, scan.productVariantId);
  assert.equal(scan.product.name, "Phone or charger");
  const detail = await f.get(`/inventory/${scan.stockUnitId}/details`, {
    branchId: "main",
  });
  assert.equal(detail.unit.color, "Blue");
  assert.equal(detail.unit.storage, "128 GB");
});
test("duplicate IMEI fails atomically and leaves no second stock item", async () => {
  const f = await fixture();
  await stock(f, true);
  await assert.rejects(() => stock(f, true), /already exists/);
  assert.equal((await f.get("/inventory")).totalItems, 1);
});
test("counted stock is sold and actual receipt reduces the unified balance", async () => {
  const f = await fixture(),
    pid = await customer(f),
    added = await quick(f);
  const sale = await sell(f, pid, added.product.id, {
    payments: [{ method: 2, amount: "18" }],
  });
  assert.equal(sale.outstanding, "100.00");
  assert.equal((await f.get("/lenden/accounts")).items[0].netBalance, "100.00");
  assert.equal((await f.get("/inventory/balances")).items[0].quantity, 9);
});
test("finance 2400 down, 2100 paid and 300 discount creates no LenDen debt", async () => {
  const f = await fixture(),
    pid = await customer(f),
    added = await quick(f);
  const sale = await sell(f, pid, added.product.id, {
    items: [
      {
        productVariantId: added.product.id,
        quantity: 1,
        unitPrice: "25500",
        taxInclusive: true,
      },
    ],
    finance: { provider: "BAJAJ", customerDownPayment: "2400" },
    payments: [{ method: 1, amount: "2100" }],
    checkoutDiscount: "300",
  });
  assert.equal(sale.financeAssigned, "23100.00");
  assert.equal(sale.outstanding, "0.00");
  assert.equal((await f.get("/lenden/accounts")).totalItems, 0);
});
test("two concurrent sales cannot sell the same IMEI twice", async () => {
  const f = await fixture(),
    pid = await customer(f);
  await stock(f, true);
  const unit = (await f.get("/inventory")).items[0];
  const make = () =>
    f.post("/sales", {
      branchId: "main",
      customerId: pid,
      businessDate: "2026-11-28",
      supplyStateCode: "23",
      items: [
        {
          productVariantId: unit.productVariantId,
          stockUnitId: unit.id,
          quantity: 1,
          unitPrice: "118",
          taxInclusive: true,
        },
      ],
    });
  const a = await make(),
    b = await make();
  const results = await Promise.allSettled([
    f.post(`/sales/${a.id}/complete`, {}),
    f.post(`/sales/${b.id}/complete`, {}),
  ]);
  assert.equal(results.filter((r) => r.status === "fulfilled").length, 1);
  assert.equal((await f.get("/lenden/accounts")).items[0].netBalance, "118.00");
});
test("settled old loan and later borrowing report the remaining original date", async () => {
  const f = await fixture(),
    pid = await customer(f);
  await f.post("/lenden/entries", {
    branchId: "main",
    customerId: pid,
    direction: "Out",
    amount: "2000",
    businessDate: "2024-01-01",
  });
  await f.post("/payments", {
    branchId: "main",
    partyId: pid,
    method: 1,
    amount: "2000",
    businessDate: "2025-01-01",
  });
  await f.post("/lenden/entries", {
    branchId: "main",
    customerId: pid,
    direction: "Out",
    amount: "1500",
    businessDate: "2025-06-06",
  });
  const row = (await f.get("/lenden/accounts")).items[0];
  assert.equal(row.originalDate, "2025-06-06");
  assert.equal(row.lenaHai, "1500.00");
  assert.equal(
    (await f.get("/lenden/accounts", { originalTo: "2024-12-31" })).totalItems,
    0,
  );
  const exported = await read(f.actor, (u) =>
    exportRows(u, "/lenden/accounts/export", { originalFrom: "2025-01-01" }),
  );
  assert.equal(exported[0].originalDate, row.originalDate);
});
test("same customer multiple CSV rows creates one customer and preserves both origins", async () => {
  const f = await fixture(),
    csv =
      "name,phone,amount,originalDate,address\nCustomer,9876500001,1500,2025-06-06,Main road\nCustomer,9876500001,500,2025-08-01,Main road";
  const preview = await f.post("/lenden/imports/validate", {
    branchId: "main",
    csv,
  });
  assert.equal(preview.errors.length, 0);
  const key = randomUUID();
  await f.post(`/lenden/imports/${preview.id}/commit`, {}, key);
  await f.post(`/lenden/imports/${preview.id}/commit`, {}, key);
  assert.equal((await f.get("/customers")).totalItems, 1);
  const row = (await f.get("/lenden/accounts")).items[0];
  assert.equal(row.netBalance, "2000.00");
  assert.equal(row.origins.length, 2);
});
test("promise is optional for notes and money, but required for an actual Promise", async () => {
  const f = await fixture(),
    pid = await customer(f);
  await f.post("/lenden/followups", {
    branchId: "main",
    customerId: pid,
    kind: "Note",
    note: "Customer called",
  });
  await assert.rejects(() =>
    f.post("/lenden/followups", {
      branchId: "main",
      customerId: pid,
      kind: "Promise",
      note: "Will pay",
    }),
  );
});
test("internally flagged customer cannot be queued for reminder", async () => {
  const f = await fixture(),
    pid = await customer(f);
  await f.post("/lenden/entries", {
    branchId: "main",
    customerId: pid,
    direction: "Out",
    amount: "500",
    businessDate: "2026-11-01",
  });
  await f.post(`/customers/${pid}/safety`, {
    status: "Fraud",
    reason: "Internal review",
  });
  await assert.rejects(
    () => f.get(`/lenden/accounts/${pid}/reminder`),
    /disabled/,
  );
});
test('LenDen contact statuses exclude reminders and collection PDFs, preserve debt and permit repayments',async()=>{
 for(const status of ['DoNotContact','Blocked','Defaulter']){
  const f=await fixture(),pid=await customer(f),added=await quick(f);
  await f.post('/lenden/entries',{branchId:'main',customerId:pid,direction:'Out',amount:'500',businessDate:'2026-12-01'});
  const before=(await snapshot(f.actor.shopId)).collections.ledger;
  await f.post(`/customers/${pid}/safety`,{status,reason:'Owner reviewed',expectedStatus:'Clear'});
  const after=await snapshot(f.actor.shopId);
  assert.deepEqual(after.collections.ledger,before);
  const p=after.collections.parties.find((p:Row)=>p.id===pid);
  assert.equal(p.safetyUpdatedById,f.actor.id);assert.equal(p.safetyNote,'Owner reviewed');
  assert.equal((await f.get('/lenden/accounts')).items[0].netBalance,'500.00');
  await assert.rejects(()=>f.get(`/lenden/accounts/${pid}/reminder`),/disabled/);
  const callSheet=await read(f.actor,u=>exportRows(u,'/lenden/accounts/call-sheet/pdf',{}));assert.equal(callSheet.length,0);
  const sale={branchId:'main',customerId:pid,businessDate:'2026-12-01',supplyStateCode:'23',items:[{productVariantId:added.product.id,quantity:1,unitPrice:'118',taxInclusive:true}]};
  if(status==='DoNotContact')await read(f.actor,u=>postRoute(u,'/sales/quote',sale));
  else{
   await assert.rejects(()=>read(f.actor,u=>postRoute(u,'/sales/quote',sale)),/blocked/);
   await assert.rejects(()=>f.post('/lenden/entries',{branchId:'main',customerId:pid,direction:'Out',amount:'10',businessDate:'2026-12-01'}),/blocked/);
  }
  await f.post('/lenden/entries',{branchId:'main',customerId:pid,direction:'In',amount:'100',businessDate:'2026-12-02',method:1});
  assert.equal((await f.get('/lenden/accounts')).items[0].netBalance,'400.00');
  await f.post(`/customers/${pid}/safety`,{status:'Clear',reason:'Owner reviewed again',expectedStatus:status});
  const reminder = await f.get(`/lenden/accounts/${pid}/reminder`);
  assert.equal(reminder.phone, '9876500001');
  assert.equal(reminder.message, 'नमस्ते Customer जी,\n\nTest Mobile Shop पर आपका कुल ₹400.00 भुगतान बाकी है।\n\nबकाया विवरण:\n01/12/2026 से — ₹400.00 बाकी\n\nकृपया जल्द भुगतान करें ताकि दुकान के रिकॉर्ड में डिफॉल्टर की स्थिति से बचा जा सके। यदि आपको और समय चाहिए, तो कृपया हमसे संपर्क करके बात करें।\n\nधन्यवाद,\nTest Mobile Shop');
  await f.post('/lenden/entries',{branchId:'main',customerId:pid,direction:'Out',amount:'200',businessDate:'2026-12-03'});
  const multiple = await f.get(`/lenden/accounts/${pid}/reminder`);
  assert.match(multiple.message, /कुल ₹600.00/);
  assert(multiple.message.includes('01/12/2026 से — ₹400.00 बाकी\n03/12/2026 से — ₹200.00 बाकी'));
 }
});
test('contact-status edits enforce permissions, tenant ownership, reasons and stale-state checks',async()=>{
 const f=await fixture(),g=await fixture(),pid=await customer(f);
 await assert.rejects(()=>g.post(`/customers/${pid}/safety`,{status:'Blocked',reason:'Other shop'}),/not found/);
 await read(f.actor,async u=>{
  u.actor.isOwner=false;u.actor.permissions=['customers.view','customers.credit.view'];
  await assert.rejects(()=>postRoute(u,`/customers/${pid}/safety`,{status:'Blocked',reason:'Staff'}),/owner|role/);
 });
 await assert.rejects(()=>f.post(`/customers/${pid}/safety`,{status:'Defaulter',reason:''}));
 await f.post(`/customers/${pid}/safety`,{status:'Blocked',reason:'Owner reviewed',expectedStatus:'Clear'});
 await assert.rejects(()=>f.post(`/customers/${pid}/safety`,{status:'Clear',reason:'Stale browser',expectedStatus:'Clear'}),/changed/);
 assert.equal((await f.get(`/customers/${pid}`)).party.safetyStatus,'Blocked');
});
test("return uses discounted original amount and refund is atomic", async () => {
  const f = await fixture(),
    pid = await customer(f),
    added = await quick(f),
    sale = await sell(f, pid, added.product.id, {
      checkoutDiscount: "18",
      payments: [{ method: 1, amount: "100" }],
    });
  const bad = {
    businessDate: "2026-11-28",
    reason: "Customer return",
    items: [
      { saleItemId: sale.items[0].id, quantity: 1, disposition: "Restock" },
    ],
    refund: { amount: "118", method: 1 },
  };
  await assert.rejects(
    () => f.post(`/sales/${sale.id}/returns`, bad),
    /Refund/,
  );
  assert.equal((await f.get("/inventory/balances")).items[0].quantity, 9);
  const result = await f.post(`/sales/${sale.id}/returns`, {
    ...bad,
    refund: { amount: "100", method: 1 },
  });
  assert(result.id);
  assert.equal((await f.get("/inventory/balances")).items[0].quantity, 10);
  assert.equal((await f.get("/lenden/accounts")).totalItems, 0);
});
test("A4 collection PDF is generated from filtered original-date sources", async () => {
  const f = await fixture(),
    pid = await customer(f);
  await f.post("/lenden/entries", {
    branchId: "main",
    customerId: pid,
    direction: "Out",
    amount: "500",
    businessDate: "2025-01-01",
  });
  const rows = await read(f.actor, (u) =>
    exportRows(u, "/lenden/accounts/call-sheet/pdf", { filter: "owed" }),
  );
  const bytes = await pdf(
    "A4 collection sheet",
    { tradeName: "Test shop" },
    collectionRows(rows),
    collectionColumns,
  );
  assert.equal(bytes.subarray(0, 4).toString(), "%PDF");
  assert(bytes.length > 5000);
});
test("backup captures one shop and preserves replay receipts without other shops", async () => {
  const a = await fixture(),
    b = await fixture();
  await customer(a);
  await customer(b, { name: "Private other shop" });
  const data = await snapshot(a.actor.shopId);
  assert.equal(data.shopId, a.actor.shopId);
  assert(!JSON.stringify(data).includes("Private other shop"));
  assert(data.collections.commands.length > 0);
  assert(data.collections.commands.every((r: Row) => !r.password && !r.body));
  assert.equal(data.collections.parties.length, 1);
});
test("HTTP endpoint rejects missing auth and unverified email", async () => {
  const server = app.listen(0);
  try {
    const address = server.address() as any,
      base = `http://127.0.0.1:${address.port}/api/v1`;
    assert.equal((await fetch(`${base}/me`)).status, 401);
    const uid = randomUUID();
    await getAuth().createUser({
      uid,
      email: `${uid}@test.example`,
      password: "temporary-Password-123",
      emailVerified: false,
    });
    const custom = await getAuth().createCustomToken(uid);
    const login = await fetch(
      `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=fake`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ token: custom, returnSecureToken: true }),
      },
    );
    const auth = (await login.json()) as Row;
    assert.equal(
      (
        await fetch(`${base}/me`, {
          headers: { Authorization: `Bearer ${auth.idToken}` },
        })
      ).status,
      403,
    );
  } finally {
    server.close();
  }
});
test("purchase receives mixed identified variants and preserves tax-inclusive stock investment", async () => {
  const f = await fixture();
  const supplier = await f.post("/suppliers", {
    name: "Distributor",
    phone: "9876500010",
    stateCode: "23",
  });
  const staged = await f.post("/products/for-purchase", {
    product: {
      name: "Galaxy",
      brand: "Samsung",
      category: "Mobile",
      hsn: "85171300",
      taxRateId: "tax18",
      sellingPrice: "29999",
      serialized: true,
    },
    quantity: 2,
    unitCost: "20000",
    deviceStock: [
      {
        device: { imei1: "356789012345671" },
        color: "Blue",
        ram: "8 GB",
        storage: "128 GB",
      },
      {
        device: { imei1: "356789012345672" },
        color: "Green",
        ram: "12 GB",
        storage: "256 GB",
      },
    ],
  });
  const draft = await f.post("/purchases", {
    branchId: "main",
    supplierId: supplier,
    supplierInvoice: "SUP-2026-1",
    businessDate: "2026-11-28",
    items: staged.map((s: Row) => ({
      productVariantId: s.product.id,
      quantity: s.quantity,
      unitCost: "20000",
      taxInclusive: true,
      devices: s.devices,
    })),
  });
  await f.post(`/purchases/${draft.id}/complete`, {});
  const units = (await f.get("/inventory")).items;
  assert.equal(units.length, 2);
  const posted = await f.get(`/purchases/${draft.id}`);
  assert.equal(
    units.reduce(
      (n: number, u: Row) => n + Math.round(Number(u.cost) * 100),
      0,
    ),
    Math.round(Number(posted.taxable) * 100),
  );
  assert.deepEqual(units.map((u: Row) => u.color).sort(), ["Blue", "Green"]);
  assert.equal(
    (await f.get("/dashboard/summary")).stockPurchaseValue,
    "40000.00",
  );
  assert.equal((await f.get("/dashboard/summary")).supplierPayable, "40000.00");
});
test("financed return separates provider credit from the customer refund", async () => {
  const f = await fixture(),
    pid = await customer(f),
    added = await quick(f);
  const sale = await sell(f, pid, added.product.id, {
    items: [
      {
        productVariantId: added.product.id,
        quantity: 1,
        unitPrice: "10000",
        taxInclusive: true,
      },
    ],
    finance: { provider: "BAJAJ", customerDownPayment: "2000" },
    payments: [{ method: 1, amount: "2000" }],
  });
  await f.post(`/sales/${sale.id}/returns`, {
    businessDate: "2026-11-28",
    reason: "Returned phone",
    items: [
      { saleItemId: sale.items[0].id, quantity: 1, disposition: "Restock" },
    ],
    refund: { amount: "2000", method: 1 },
  });
  assert.equal((await f.get("/lenden/accounts")).totalItems, 0);
  const summary = await f.get("/dashboard/summary");
  assert.equal(summary.financeAssigned, "0.00");
  assert.equal(summary.netSales, "0.00");
  assert.equal(summary.paymentsReceived, "0.00");
});
test("payment reversal restores the original amount and audit history", async () => {
  const f = await fixture(),
    pid = await customer(f);
  await f.post("/lenden/entries", {
    branchId: "main",
    customerId: pid,
    direction: "Out",
    amount: "500",
    businessDate: "2025-01-01",
  });
  const payment = await f.post("/payments", {
    branchId: "main",
    partyId: pid,
    amount: "200",
    method: 1,
    businessDate: "2026-11-28",
  });
  await f.post(`/payments/${payment.id}/reverse`, { reason: "Recorded twice" });
  assert.equal((await f.get("/lenden/accounts")).items[0].lenaHai, "500.00");
  await assert.rejects(
    () => f.post(`/payments/${payment.id}/reverse`, { reason: "Again" }),
    /already reversed/,
  );
});
test("old phone acquisition keeps optional identity and records actual payout", async () => {
  const f = await fixture(),
    pid = await customer(f);
  await f.post("/device-acquisitions", {
    branchId: "main",
    customerId: pid,
    amount: "2500",
    method: 1,
    oldDevice: {
      name: "Old phone",
      brand: "Samsung",
      ram: "4 GB",
      storage: "64 GB",
      color: "Black",
    },
    device: {},
    batteryHealth: 85,
    notes: "Screen worn",
    aadhaarLastFour: "1234",
  });
  const row = (await f.get("/used-devices/page")).items[0];
  assert.equal(row.batteryHealth, 85);
  assert.equal(row.condition, "Used");
  assert.equal((await f.get("/lenden/accounts")).totalItems, 0);
  assert.equal((await f.get("/payments")).items[0].direction, "Out");
});
test("stock correction guards revision and preserves immutable identifiers", async () => {
  const f = await fixture();
  await stock(f, true);
  const row = (await f.get("/inventory")).items[0],
    details = await f.get(`/inventory/${row.id}/details`);
  await assert.rejects(
    () =>
      f.post(`/inventory/${row.id}/corrections`, {
        revision: -1,
        color: "Green",
        reason: "Wrong color",
      }),
    /changed/,
  );
  await f.post(`/inventory/${row.id}/corrections`, {
    revision: details.revision,
    color: "Green",
    imei1: "forged",
    reason: "Wrong color",
  });
  const fixed = (await f.get(`/inventory/${row.id}/details`)).unit;
  assert.equal(fixed.color, "Green");
  assert.equal(fixed.imei1, "356789012345678");
});
test("branch transfer moves identified stock only after receipt", async () => {
  const f = await fixture();
  await stock(f, true);
  const unit = (await f.get("/inventory")).items[0],
    destination = await f.post("/branches", {
      name: "Second shop",
      code: "S2",
    });
  const transfer = await f.post("/stock-transfers", {
    fromBranchId: "main",
    toBranchId: destination.id,
    items: [
      {
        productVariantId: unit.productVariantId,
        stockUnitId: unit.id,
        quantity: 1,
      },
    ],
  });
  assert.equal(
    (await f.get(`/inventory/${unit.id}/details`)).unit.status,
    "InTransit",
  );
  await f.post(`/stock-transfers/${transfer.id}/receive`, {});
  const received = (await f.get(`/inventory/${unit.id}/details`)).unit;
  assert.equal(received.branchId, destination.id);
  assert.equal(received.status, "InStock");
});
test("staff provisioning creates a real Firebase password account with tenant-scoped rights", async () => {
  const f = await fixture();
  await getAuth().createUser({
    uid: f.actor.id,
    email: f.actor.email,
    emailVerified: true,
  });
  const custom = await getAuth().createCustomToken(f.actor.id);
  const signed = await fetch(
    `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=fake`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ token: custom, returnSecureToken: true }),
    },
  );
  const token = ((await signed.json()) as Row).idToken,
    server = app.listen(0);
  try {
    const a = server.address() as any,
      base = `http://127.0.0.1:${a.port}/api/v1`,
      body = {
        requestKey: randomUUID(),
        login: `staff-${randomUUID()}@example.test`,
        password: "A-temporary-password-123",
        displayName: "Cashier",
        phone: "+919000000001",
        permissions: ["sales.view"],
        branchIds: ["main"],
      };
    const response = await fetch(`${base}/staff/create`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(body),
    });
    assert.equal(response.status, 200);
    const staff = (await response.json()) as Row,
      profile = await context(staff.id),
      auth = await getAuth().getUser(staff.id);
    assert.equal(profile.shopId, f.actor.shopId);
    assert.equal(profile.isOwner, false);
    assert.equal(auth.emailVerified, false);
    assert.deepEqual(profile.permissions, ["sales.view"]);
    const commands = await db()
      .collection(`shops/${f.actor.shopId}/commands`)
      .get();
    assert(
      !JSON.stringify(commands.docs.map((d) => d.data())).includes(
        body.password,
      ),
    );
  } finally {
    server.close();
  }
});

test("scan response contains the complete device required by the phone UI, without leaking costs", async () => {
  const f = await fixture();
  await stock(f, true);
  const scan = await f.get("/inventory/scan", {
    value: "356789012345678",
    branchId: "main",
  });
  assert.equal(scan.unit.color, "Blue");
  assert.equal(scan.unit.storage, "128 GB");
  const staff = {
    ...f.actor,
    isOwner: false,
    permissions: ["inventory.view", "reports.export"],
  };
  const scanSafe = await read(staff, (u) => {
    u.actor.isOwner = false;
    u.actor.permissions = staff.permissions;
    return getRoute(u, "/inventory/scan", {
      value: "356789012345678",
      branchId: "main",
    });
  });
  assert.equal(scanSafe.unit.cost, undefined);
  assert.equal(scanSafe.unit.purchaseValue, undefined);
  const unit = scan.unit;
  await f.post(`/inventory/${unit.id}/corrections`, {
    expectedRevision: unit.revision,
    reason: "Fix colour",
    details: { color: "Green" },
  });
  const safeHistory = await read(staff, (u) => {
    u.actor.isOwner = false;
    u.actor.permissions = staff.permissions;
    return getRoute(u, `/inventory/${unit.id}/details`, { branchId: "main" });
  });
  assert.equal(safeHistory.history[0].before.cost, undefined);
  assert.equal(safeHistory.history[0].after.purchaseValue, undefined);
});
test("custom Mobile categories require IMEI and duplicate names are rejected", async () => {
  const f = await fixture();
  await f.post("/categories", {
    name: "Premium phones",
    group: "Mobile",
    requiresImei: false,
  });
  await assert.rejects(
    () =>
      f.post("/categories", { name: "premium phones", group: "Accessories" }),
    /already exists/,
  );
  await assert.rejects(
    () =>
      f.post("/products/with-stock", {
        branchId: "main",
        quantity: 1,
        unitCost: "100",
        product: {
          name: "Test",
          category: "Premium phones",
          brand: "Samsung",
          hsn: "85171300",
          taxRateId: "tax18",
          sellingPrice: "118",
          serialized: false,
        },
        deviceStock: [{ device: { serialNumber: "no-imei" }, color: "Blue" }],
      }),
    /IMEI/,
  );
});
test("stock screens and PDF/CSV exports apply quantity, brand, category and search filters", async () => {
  const f = await fixture();
  await stock(f, true);
  await quick(f);
  const rows = await read(f.actor, (u) =>
    exportRows(u, "/inventory/export/pdf", {
      category: "Accessories",
      brand: "Generic",
      search: "Cable",
      status: "InStock",
    }),
  );
  assert.equal(rows.length, 1);
  assert.equal(rows[0].description, "Cable");
  assert.equal(
    (await f.get("/inventory/balances", { category: "Mobile" })).totalItems,
    0,
  );
  assert.equal(
    (await f.get("/inventory", { search: "NO MATCH" })).totalItems,
    0,
  );
});
test("reports export permission does not grant collection ledger access", async () => {
  const f = await fixture();
  await assert.rejects(
    () =>
      read(f.actor, (u) => {
        u.actor.isOwner = false;
        u.actor.permissions = ["reports.export"];
        return exportRows(u, "/lenden/accounts/export", {});
      }),
    /role/,
  );
});
test("encrypted recovery restores an isolated new emulator tenant with balances, stock, sequence and replay receipts intact", async () => {
  const f = await fixture(),
    pid = await customer(f),
    added = await quick(f);
  await sell(f, pid, added.product.id);
  const data = await snapshot(f.actor.shopId),
    key = Buffer.alloc(32, 7).toString("base64");
  const recovered = unseal(seal(data, key), key),
    target = "drill-" + randomUUID();
  const count = await restoreToEmulator(recovered, target);
  assert(count > 10);
  const restored = await snapshot(target);
  assert.deepEqual(restored.collections, data.collections);
  await assert.rejects(() => restoreToEmulator(recovered, target), /empty/);
  const actor = { ...f.actor, shopId: target };
  // Reuse the original member UID only in this isolated emulator drill.
  const balance = await read(actor, (u) =>
    getRoute(u, "/lenden/summary", { branchId: "main" }),
  );
  assert.equal(balance.lenaHai, "118.00");
  assert.equal(
    (
      await read(actor, (u) =>
        getRoute(u, "/inventory/balances", { branchId: "main" }),
      )
    ).items[0].quantity,
    9,
  );
});

test("manufacturer product barcode resolves accessories and another shop QR is rejected", async () => {
  const f = await fixture(),
    added = await quick(f);
  const product = await f.get("/products/" + added.product.id);
  await f.post("/products/" + product.id, {
    ...product,
    barcode: "8901234567890",
  });
  const match = await f.get("/inventory/scan", {
    value: "8901234567890",
    branchId: "main",
  });
  assert.equal(match.productVariantId, product.id);
  await assert.rejects(
    () =>
      f.get("/inventory/scan", { value: "INVORA:another-shop:" + product.id }),
    /another shop/,
  );
  await assert.rejects(
    () => f.get("/inventory/scan", { value: "bad/code" }),
    /valid IMEI/,
  );
});

test("verified registration, cross-session sign-in, password reset and disabled-session rejection use real Auth emulator endpoints", async () => {
  const host = `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}`;
  const email = `${randomUUID()}@auth-check.example`,
    original = "Original-Password-123",
    changed = "Changed-Password-456";
  async function authCall(route: string, body: Row) {
    const r = await fetch(
      `${host}/identitytoolkit.googleapis.com/v1/accounts:${route}?key=fake`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body),
      },
    );
    return { status: r.status, body: (await r.json()) as Row };
  }
  const signed = await authCall("signUp", {
    email,
    password: original,
    returnSecureToken: true,
  });
  assert.equal(signed.status, 200);
  const server = app.listen(0);
  let uid = signed.body.localId;
  try {
    const origin = `http://127.0.0.1:${(server.address() as any).port}/api/v1`;
    const request = (token: string, path = "/me", body?: Row) =>
      fetch(origin + path, {
        method: body ? "POST" : "GET",
        headers: {
          Authorization: "Bearer " + token,
          "Content-Type": "application/json",
        },
        body: body ? JSON.stringify(body) : undefined,
      });
    assert.equal((await request(signed.body.idToken)).status, 403);
    assert.equal(
      (
        await authCall("sendOobCode", {
          requestType: "VERIFY_EMAIL",
          idToken: signed.body.idToken,
        })
      ).status,
      200,
    );
    async function code(type: string) {
      const r = await fetch(
          `${host}/emulator/v1/projects/demo-invora/oobCodes`,
        ),
        all = (await r.json()) as Row;
      return all.oobCodes
        .filter((c: Row) => c.email === email && c.requestType === type)
        .at(-1).oobCode;
    }
    assert.equal(
      (await authCall("update", { oobCode: await code("VERIFY_EMAIL") }))
        .status,
      200,
    );
    const second = await authCall("signInWithPassword", {
      email,
      password: original,
      returnSecureToken: true,
    });
    assert.equal(second.status, 200);
    assert.equal((await request(second.body.idToken)).status, 428);
    const body = {
      name: "Verified owner",
      shopName: "Verification check shop",
      stateCode: "23",
    };
    assert.equal(
      (await request(second.body.idToken, "/shops/register", body)).status,
      200,
    );
    assert.equal((await request(second.body.idToken)).status, 200);
    assert.equal(
      (await authCall("sendOobCode", { requestType: "PASSWORD_RESET", email }))
        .status,
      200,
    );
    assert.equal(
      (
        await authCall("resetPassword", {
          oobCode: await code("PASSWORD_RESET"),
          newPassword: changed,
        })
      ).status,
      200,
    );
    assert.notEqual(
      (
        await authCall("signInWithPassword", {
          email,
          password: original,
          returnSecureToken: true,
        })
      ).status,
      200,
    );
    const reset = await authCall("signInWithPassword", {
      email,
      password: changed,
      returnSecureToken: true,
    });
    assert.equal(reset.status, 200);
    assert.equal((await request(reset.body.idToken)).status, 200);
    await getAuth().updateUser(uid, { disabled: true });
    assert.equal((await request(reset.body.idToken)).status, 401);
  } finally {
    server.close();
    await getAuth().deleteUser(uid);
  }
});

test("a recycled owner email cannot attach a second shop to an already claimed workbook", async () => {
  const priorEmail = process.env.INVORA_INITIAL_OWNER_EMAIL,
    priorBook = process.env.INVORA_INITIAL_WORKBOOK_ID;
  const email = randomUUID() + "@workbook.example",
    book = "test-book-" + randomUUID();
  process.env.INVORA_INITIAL_OWNER_EMAIL = email;
  process.env.INVORA_INITIAL_WORKBOOK_ID = book;
  try {
    const first = await provision(randomUUID(), email, {
      name: "First owner",
      shopName: "First shop",
    });
    const second = await provision(randomUUID(), email, {
      name: "Second identity",
      shopName: "Separate shop",
    });
    assert(
      (await db().doc(`shops/${first.id}/integrations/sheets`).get()).exists,
    );
    assert(
      !(await db().doc(`shops/${second.id}/integrations/sheets`).get()).exists,
    );
    assert.equal(
      (await db().doc(`workbookLinks/${book}`).get()).get("shopId"),
      first.id,
    );
  } finally {
    if (priorEmail === undefined) delete process.env.INVORA_INITIAL_OWNER_EMAIL;
    else process.env.INVORA_INITIAL_OWNER_EMAIL = priorEmail;
    if (priorBook === undefined) delete process.env.INVORA_INITIAL_WORKBOOK_ID;
    else process.env.INVORA_INITIAL_WORKBOOK_ID = priorBook;
  }
});

test("unified receiving requires an IMEI for every Mobile and posts one model with distinct devices", async () => {
  const f = await fixture();
  const body = {
    branchId: "main",
    quantity: 2,
    unitCost: "100",
    product: {
      name: "Two colours",
      category: "Mobile",
      brand: "Samsung",
      hsn: "85171300",
      taxRateId: "tax18",
      sellingPrice: "118",
    },
    deviceStock: [
      {
        device: { imei1: "352222222222221" },
        color: "Blue",
        ram: "8 GB",
        storage: "128 GB",
      },
      {
        device: { imei1: "352222222222222" },
        color: "Green",
        sellingPrice: "156.00",
        ram: "6 GB",
        storage: "64 GB",
      },
    ],
  };
  await assert.rejects(
    () =>
      f.post("/inventory/receive", {
        ...body,
        deviceStock: [body.deviceStock[0], { device: {}, color: "Green" }],
      }),
    /IMEI/,
  );
  assert.equal((await f.get("/products")).totalItems, 0);
  const added = await f.post("/inventory/receive", body);
  assert.equal(added.units.length, 2);
  assert.equal((await f.get("/products")).totalItems, 1);
  assert.equal(
    added.units[0].productVariantId,
    added.units[1].productVariantId,
  );
  assert.equal(added.units[1].color, "Green");
  assert.equal(added.units[1].sellingPrice, "156.00");
  await assert.rejects(
    () =>
      f.post(
        "/inventory/receive",
        { ...body, existingProductVariantId: added.product.id },
        "duplicate-identity",
      ),
    /already exists/,
  );
  assert.equal((await f.get("/inventory/stock")).totalItems, 2);
});
test("unified accessories need no IMEI and individually tracked electronics need a serial", async () => {
  const f = await fixture(),
    product = {
      name: "Case",
      category: "Accessories",
      brand: "Generic",
      hsn: "39269099",
      taxRateId: "tax18",
      sellingPrice: "118",
    };
  const added = await f.post("/inventory/receive", {
    branchId: "main",
    product,
    quantity: 5,
    unitCost: "50",
    deviceStock: [],
  });
  assert.equal(added.onHand, 5);
  assert.equal(added.units.length, 0);
  await assert.rejects(
    () =>
      f.post("/inventory/receive", {
        branchId: "main",
        product: {
          ...product,
          name: "Speaker",
          category: "Electronics",
          serialized: true,
        },
        quantity: 1,
        unitCost: "50",
        deviceStock: [{ device: {}, color: "Black" }],
      }),
    /IMEI or serial/,
  );
});
test("all stock includes devices and counted items with matching filters and safe costs", async () => {
  const f = await fixture();
  await stock(f, true);
  const added = await quick(f);
  const p = await f.get("/products/" + added.product.id);
  await f.post("/products/" + p.id, { ...p, barcode: "8905555555555" });
  assert.equal(
    (await f.get("/inventory/stock", { search: "8905555555555" })).totalItems,
    1,
  );
  const all = await f.get("/inventory/stock", { branchId: "main" });
  assert.equal(all.totalItems, 2);
  assert.deepEqual(
    new Set(all.items.map((r: Row) => r.kind)),
    new Set(["unit", "quantity"]),
  );
  const only = await f.get("/inventory/stock", {
    category: "Accessories",
    status: "InStock",
  });
  assert.equal(only.totalItems, 1);
});
test("invoice notes appear in ledger collection rows and later notes do not change money or original snapshots", async () => {
  const f = await fixture(),
    pid = await customer(f),
    added = await quick(f);
  const bill = await sell(f, pid, added.product.id, {
    note: "Down payment pending; call after 6 PM",
  });
  const original = (
    await db().doc(`shops/${f.actor.shopId}/sales/${bill.id}`).get()
  ).data();
  let rows = await read(f.actor, (u) =>
    exportRows(u, "/lenden/accounts/call-sheet/pdf", {}),
  );
  assert(collectionRows(rows)[0].details.includes("call after 6 PM"));
  await f.post(`/sales/${bill.id}/notes`, {
    note: "Customer asked for Saturday collection",
  });
  rows = await read(f.actor, (u) =>
    exportRows(u, "/lenden/accounts/call-sheet/pdf", {}),
  );
  assert(collectionRows(rows)[0].details.includes("Saturday collection"));
  assert.equal((await f.get(`/sales/${bill.id}`)).invoiceNotes.length, 1);
  assert.deepEqual(
    (await db().doc(`shops/${f.actor.shopId}/sales/${bill.id}`).get()).data(),
    original,
  );
  assert.equal((await f.get("/lenden/summary")).lenaHai, "118.00");
  const other = await fixture();
  await assert.rejects(
    () => other.post(`/sales/${bill.id}/notes`, { note: "Wrong shop" }),
    /not found/,
  );
});

test("invoice provider filters use the mobile contract and finance tags are visible without adding provider debt", async () => {
  const f = await fixture(),
    pid = await customer(f),
    added = await quick(f);
  await sell(f, pid, added.product.id);
  const financed = await sell(f, pid, added.product.id, {
    finance: {
      provider: "BAJAJ",
      reference: "B-123",
      customerDownPayment: "20",
    },
  });
  const list = await f.get("/sales", { finance: "BAJAJ" });
  assert.equal(list.totalItems, 1);
  assert.equal(list.items[0].financeProvider, "BAJAJ");
  const detail = await f.get("/sales/" + financed.id);
  assert.equal(detail.financeReference, "B-123");
  assert.equal(detail.outstanding, "20.00");
  assert.equal((await f.get("/sales", { finance: "HDBS" })).totalItems, 0);
});

test("quantity purchase stock costs keep every paise of the posted taxable amount", async () => {
  const f = await fixture(),
    supplier = await f.post("/suppliers", {
      name: "Distributor",
      phone: "9876500777",
      stateCode: "23",
    }),
    added = await quick(f);
  const before = (await f.get("/inventory/balances")).items[0];
  const draft = await f.post("/purchases", {
    branchId: "main",
    supplierId: supplier,
    supplierInvoice: "COST-PAISE",
    businessDate: "2026-11-28",
    items: [
      {
        productVariantId: added.product.id,
        quantity: 3,
        unitCost: "100",
        taxInclusive: true,
      },
    ],
  });
  await f.post(`/purchases/${draft.id}/complete`, {});
  const after = (await f.get("/inventory/balances")).items[0],
    posted = await f.get(`/purchases/${draft.id}`);
  assert.equal(
    Math.round(Number(after.costValue) * 100) -
      Math.round(Number(before.costValue) * 100),
    Math.round(Number(posted.taxable) * 100),
  );
  assert.equal(
    Math.round(Number(after.purchaseValue) * 100) -
      Math.round(Number(before.purchaseValue) * 100),
    30000,
  );
});

test("optional exchange brand posts atomically with finance, discount, stock and only unpaid cash due", async () => {
  const f = await fixture(),
    pid = await customer(f),
    added = await quick(f);
  const sale = await sell(f, pid, added.product.id, {
    items: [
      {
        productVariantId: added.product.id,
        quantity: 1,
        unitPrice: "25500",
        taxInclusive: true,
      },
    ],
    exchange: {
      amount: "5000",
      oldDevice: { name: "Old phone", brand: "" },
      device: {},
    },
    finance: { provider: "BAJAJ", customerDownPayment: "2400" },
    checkoutDiscount: "300",
    payments: [{ method: 1, amount: "1100" }],
  });
  assert.equal(sale.financeAssigned, "18100.00");
  assert.equal(sale.outstanding, "1000.00");
  assert.equal((await f.get("/lenden/summary")).lenaHai, "1000.00");
  const acquired = (await f.get("/used-devices/page")).items;
  assert.equal(acquired.length, 1);
  assert.equal(acquired[0].brand, "Generic");
  const report = await f.get("/reports/business", {
    branchId: "main",
    from: "2026-11-28",
    to: "2026-11-28",
  });
  assert.equal(report.downPaymentReceived, "1100.00");
  assert.equal(report.financeProviders[0].assigned, "18100.00");
});
test("invalid exchange details are caught before a draft is created", async () => {
  const f = await fixture(),
    pid = await customer(f),
    added = await quick(f);
  await assert.rejects(
    () =>
      f.post("/sales", {
        branchId: "main",
        customerId: pid,
        businessDate: "2026-11-28",
        supplyStateCode: "23",
        items: [
          { productVariantId: added.product.id, quantity: 1, unitPrice: "118" },
        ],
        exchange: { amount: "10", oldDevice: { name: "" } },
      }),
    /old phone model/,
  );
  assert.equal((await f.get("/sales")).totalItems, 0);
});
test("quotation has no money or stock effect, stays isolated and converts once after fresh review", async () => {
  const f = await fixture(),
    pid = await customer(f),
    added = await quick(f);
  const body = {
    branchId: "main",
    customerId: pid,
    businessDate: "2026-11-28",
    supplyStateCode: "23",
    note: "Estimate for charger",
    items: [
      {
        productVariantId: added.product.id,
        quantity: 2,
        unitPrice: "118",
        taxInclusive: true,
      },
    ],
  };
  const q = await read(f.actor, (u) => postRoute(u, "/sales/quote", body));
  const quote = await f.post(
    "/quotations",
    { ...body, quoteToken: q.quoteToken },
    "quotation-once",
  );
  const replay = await f.post(
    "/quotations",
    { ...body, quoteToken: q.quoteToken },
    "quotation-once",
  );
  assert.equal(replay.id, quote.id);
  assert.equal((await f.get("/quotations")).totalItems, 1);
  assert.equal((await f.get("/inventory/balances")).items[0].quantity, 10);
  assert.equal((await f.get("/lenden/summary")).lenaHai, "0.00");
  const other = await fixture();
  await assert.rejects(() => other.get(`/quotations/${quote.id}`), /not found/);
  const a = await f.post("/sales", { ...body, quotationId: quote.id }),
    b = await f.post("/sales", { ...body, quotationId: quote.id });
  await f.post(`/sales/${a.id}/complete`, {});
  await assert.rejects(
    () => f.post(`/sales/${b.id}/complete`, {}),
    /already converted/,
  );
  assert.equal((await f.get(`/quotations/${quote.id}`)).status, "Converted");
  assert.equal((await f.get("/inventory/balances")).items[0].quantity, 8);
  assert.equal((await f.get("/lenden/summary")).lenaHai, "236.00");
  const backup = await snapshot(f.actor.shopId);
  assert.equal(backup.collections.quotations.length, 1);
});
test("quotation rejects actual money, and sales validate aggregate quantities at review", async () => {
  const f = await fixture(),
    pid = await customer(f),
    added = await quick(f),
    body = {
      branchId: "main",
      customerId: pid,
      businessDate: "2026-11-28",
      supplyStateCode: "23",
      items: [
        { productVariantId: added.product.id, quantity: 1, unitPrice: "118" },
      ],
      payments: [{ amount: "10", method: 1 }],
    };
  await assert.rejects(
    () => f.post("/quotations", body),
    /cannot receive payment/,
  );
  await assert.rejects(
    () =>
      f.post("/sales", {
        ...body,
        items: [
          { ...body.items[0], quantity: 6 },
          { ...body.items[0], quantity: 5 },
        ],
      }),
    /Not enough quantity/,
  );
  assert.equal((await f.get("/lenden/summary")).lenaHai, "0.00");
});
test("business report keeps current stock outside period filters and counts returned phones correctly", async () => {
  const f = await fixture(),
    pid = await customer(f),
    phone = await stock(f, true);
  const salesBody = {
    branchId: "main",
    customerId: pid,
    businessDate: "2026-11-28",
    supplyStateCode: "23",
    items: [
      {
        productVariantId: (await f.get("/inventory")).items[0].productVariantId,
        stockUnitId: (await f.get("/inventory")).items[0].id,
        quantity: 1,
        unitPrice: "118",
      },
    ],
  };
  const sale = await f.post("/sales", salesBody);
  await f.post(`/sales/${sale.id}/complete`, {});
  const posted = await f.get(`/sales/${sale.id}`);
  let r = await f.get("/reports/business", {
    from: "2026-11-28",
    to: "2026-11-28",
  });
  assert.equal(r.phonesSold, 1);
  await f.post(`/sales/${sale.id}/returns`, {
    businessDate: "2026-11-28",
    reason: "Return",
    items: [
      { saleItemId: posted.items[0].id, quantity: 1, disposition: "Restock" },
    ],
  });
  r = await f.get("/reports/business", {
    from: "2026-11-28",
    to: "2026-11-28",
  });
  assert.equal(r.phonesSold, 0);
  assert.equal(r.availableDevices, 1);
  r = await f.get("/reports/business", {
    from: "2020-01-01",
    to: "2020-01-02",
  });
  assert.equal(r.availableDevices, 1);
  assert.equal(r.netSales, "0.00");
});

test("finance breakdown includes credits for invoices issued outside selected report period", async () => {
  const f = await fixture(),
    pid = await customer(f),
    added = await quick(f);
  const sale = await sell(f, pid, added.product.id, {
    businessDate: "2026-11-27",
    finance: { provider: "BAJAJ", customerDownPayment: "18" },
  });
  await f.post(`/sales/${sale.id}/returns`, {
    businessDate: "2026-11-28",
    reason: "Return",
    items: [
      { saleItemId: sale.items[0].id, quantity: 1, disposition: "Restock" },
    ],
  });
  const r = await f.get("/reports/business", {
    from: "2026-11-28",
    to: "2026-11-28",
  });
  assert.equal(r.financeAssigned, "-100.00");
  assert.equal(r.financeProviders[0].assigned, "-100.00");
  assert.equal(r.financeProviders[0].invoices, 0);
});

test("business inventory CSV export includes quantity accessories and individually tracked stock", async () => {
  const f = await fixture();
  await quick(f);
  await stock(f, true);
  const rows = await read(f.actor, (u) =>
    exportRows(u, "/exports/inventory", { branchId: "main" }),
  );
  assert.equal(rows.length, 2);
  assert(rows.some((r) => r.kind === "quantity" && r.quantity === 10));
  assert(rows.some((r) => r.kind === "unit"));
});

async function repair(
  f: Awaited<ReturnType<typeof fixture>>,
  customerId: string,
  estimate = "236",
) {
  const created = await f.post("/repairs", {
    branchId: "main",
    customerId,
    model: "Customer phone",
    reportedIssue: "Charging fault",
    estimate,
    businessDate: "2026-11-28",
  });
  return f.get(`/repairs/${created.id}`);
}
async function repairAction(
  f: Awaited<ReturnType<typeof fixture>>,
  jobId: string,
  action: string,
  b: Row = {},
) {
  const current = await f.get(`/repairs/${jobId}`);
  return f.post(`/repairs/${jobId}/${action}`, {
    expectedRevision: current.revision,
    ...b,
  });
}
test("repair parts, invoice, partial receipt and service refund preserve stock and unified money", async () => {
  const f = await fixture(),
    pid = await customer(f),
    part = await quick(f),
    job = await repair(f, pid);
  await repairAction(f, job.id, "approve-estimate", {
    customerName: "Customer",
    channel: "Phone",
  });
  await repairAction(f, job.id, "parts", {
    productVariantId: part.product.id,
    quantity: 1,
  });
  assert.equal((await f.get("/inventory/balances")).items[0].quantity, 9);
  assert.equal(
    (await f.get("/dashboard/summary")).workInProgressCost,
    "100.00",
  );
  await repairAction(f, job.id, "status", { status: "Repairing" });
  await repairAction(f, job.id, "status", { status: "Ready" });
  const prepared = await repairAction(f, job.id, "prepare-invoice");
  const body = {
    branchId: "main",
    customerId: pid,
    businessDate: "2026-11-28",
    supplyStateCode: "23",
    repairJobId: job.id,
    items: [
      {
        productVariantId: prepared.product.id,
        quantity: 1,
        unitPrice: "236",
        taxInclusive: true,
      },
    ],
    payments: [{ method: 1, amount: "118" }],
  };
  const draft = await f.post("/sales", body);
  await f.post(`/sales/${draft.id}/complete`, {});
  const sale = await f.get(`/sales/${draft.id}`);
  assert.equal(sale.outstanding, "118.00");
  assert.equal(sale.items[0].cost, "100.00");
  assert.equal((await f.get("/inventory/balances")).items[0].quantity, 9);
  assert.equal((await f.get("/dashboard/summary")).workInProgressCost, "0.00");
  await assert.rejects(() => f.post("/sales", body), /not already invoiced/);
  await repairAction(f, job.id, "status", {
    status: "Delivered",
    customerName: "Customer",
  });
  assert.equal((await f.get(`/repairs/${job.id}`)).status, "Delivered");
  await f.post(`/sales/${draft.id}/returns`, {
    businessDate: "2026-11-28",
    reason: "Service refund",
    items: [
      { saleItemId: sale.items[0].id, quantity: 1, disposition: "Restock" },
    ],
    refund: { amount: "118", method: 1 },
  });
  assert.equal((await f.get("/lenden/summary")).lenaHai, "0.00");
  assert.equal((await f.get("/inventory/balances")).items[0].quantity, 9);
  assert.equal((await f.get("/dashboard/summary")).grossProfit, "-100.00");
});
test("repair consent, optimistic edits and cancellation prevent stock or money being silently lost", async () => {
  const f = await fixture(),
    pid = await customer(f),
    p = await quick(f),
    job = await repair(f, pid);
  await assert.rejects(
    () =>
      repairAction(f, job.id, "parts", {
        productVariantId: p.product.id,
        quantity: 1,
      }),
    /approval/,
  );
  await repairAction(f, job.id, "approve-estimate", {
    customerName: "Customer",
    channel: "In person",
  });
  await repairAction(f, job.id, "parts", {
    productVariantId: p.product.id,
    quantity: 2,
  });
  await assert.rejects(
    () => repairAction(f, job.id, "status", { status: "Cancelled" }),
    /Return confirmed unused/,
  );
  const current = await f.get(`/repairs/${job.id}`),
    used = current.parts[0];
  await f.post(`/repairs/${job.id}/update`, {
    expectedRevision: current.revision,
    note: "Inspected port",
  });
  await assert.rejects(
    () =>
      f.post(`/repairs/${job.id}/update`, {
        expectedRevision: current.revision,
        note: "Stale write",
      }),
    /changed/,
  );
  await repairAction(f, job.id, "return-part", {
    partId: used.id,
    confirmUnused: true,
    reason: "Not used",
  });
  await repairAction(f, job.id, "status", { status: "Cancelled" });
  assert.equal((await f.get("/inventory/balances")).items[0].quantity, 10);
  assert.equal((await f.get("/lenden/summary")).lenaHai, "0.00");
});
test("owner repair write-off is a noncash loss and does not fake a payment or restock", async () => {
  const f = await fixture(),
    pid = await customer(f),
    p = await quick(f),
    job = await repair(f, pid);
  await repairAction(f, job.id, "approve-estimate", {
    customerName: "Customer",
    channel: "Phone",
  });
  await repairAction(f, job.id, "parts", {
    productVariantId: p.product.id,
    quantity: 1,
  });
  const current = await f.get(`/repairs/${job.id}`);
  await repairAction(f, job.id, "write-off-part", {
    partId: current.parts[0].id,
    reason: "Damaged part",
  });
  await repairAction(f, job.id, "status", { status: "Cancelled" });
  assert.equal((await f.get("/inventory/balances")).items[0].quantity, 9);
  assert.equal((await f.get("/payments")).totalItems, 0);
  assert.equal((await f.get("/reports/business")).inventoryLossCost, "100.00");
});
test("repair isolation and permissions cover photos, costs, jobs and part consumption", async () => {
  const f = await fixture(),
    other = await fixture(),
    pid = await customer(f),
    job = await repair(f, pid);
  await assert.rejects(() => other.get(`/repairs/${job.id}`), /not found/);
  await assert.rejects(
    () =>
      repairAction(f, job.id, "photos", {
        contentType: "image/svg+xml",
        base64: "PHN2Zz4=",
      }),
    /JPEG/,
  );
  await read(f.actor, async (u) => {
    u.actor.isOwner = false;
    u.actor.permissions = ["repairs.view"];
    const list = await getRoute(u, "/repairs", {}),
      detail = await getRoute(u, `/repairs/${job.id}`, {});
    assert.equal(list.items[0].partsCost, undefined);
    assert.equal(detail.partsCost, undefined);
    await assert.rejects(
      () => postRoute(u, `/repairs/${job.id}/parts`, { quantity: 1 }),
      /role/,
    );
  });
  const data = await snapshot(f.actor.shopId);
  assert.equal(data.collections.repairJobs.length, 1);
  assert(Array.isArray(data.collections.repairPhotos));
});
test("repair service control flags cannot be forged to bypass physical stock", async () => {
  const f = await fixture(),
    pid = await customer(f),
    p = await quick(f),
    original = await f.get(`/products/${p.product.id}`);
  await f.post(`/products/${p.product.id}`, {
    ...original,
    repairServiceJobId: "forged",
  });
  assert.equal(
    (await f.get(`/products/${p.product.id}`)).repairServiceJobId,
    undefined,
  );
  await assert.rejects(
    () =>
      sell(f, pid, p.product.id, {
        items: [
          { productVariantId: p.product.id, quantity: 11, unitPrice: "118" },
        ],
      }),
    /Not enough/,
  );
});
test("discount approval is bound to actor, branch and exact server-reviewed financial inputs", async () => {
  const f = await fixture(),
    pid = await customer(f),
    p = await quick(f),
    staffId = randomUUID();
  await db()
    .doc(`shops/${f.actor.shopId}/members/${staffId}`)
    .set({
      id: staffId,
      isActive: true,
      isOwner: false,
      displayName: "Cashier",
      branchIds: ["main"],
      permissions: [
        "sales.create",
        "sales.view",
        "sales.discount",
        "inventory.view",
      ],
      discountLimitPercent: "5",
    });
  const actor = { ...f.actor, id: staffId };
  const post = (path: string, b: Row) =>
    command(actor, randomUUID(), path, b, (u) => postRoute(u, path, b));
  const body = {
    branchId: "main",
    customerId: pid,
    businessDate: "2026-11-28",
    supplyStateCode: "23",
    items: [
      {
        productVariantId: p.product.id,
        quantity: 1,
        unitPrice: "118",
        taxInclusive: true,
      },
    ],
    checkoutDiscount: "20",
  };
  let q = await read(actor, (u) => postRoute(u, "/sales/quote", body));
  assert.equal(q.requiresApproval, true);
  await assert.rejects(
    () => post("/sales", { ...body, quoteToken: q.quoteToken }),
    /Owner discount approval/,
  );
  const request = await post("/approvals", {
      request: body,
      reason: "Agreed customer price",
    }),
    record = await f.get(`/approvals/${request.id}`);
  await f.post(`/approvals/${request.id}/approve`, {
    expectedRevision: record.revision,
    note: "Approved this price",
  });
  q = await read(actor, (u) =>
    postRoute(u, "/sales/quote", { ...body, approvalId: request.id }),
  );
  assert.equal(q.requiresApproval, false);
  const draft = await post("/sales", {
    ...body,
    approvalId: request.id,
    quoteToken: q.quoteToken,
  });
  await assert.rejects(
    () =>
      post("/sales", {
        ...body,
        approvalId: request.id,
        quoteToken: q.quoteToken,
      }),
    /Owner discount approval|already belongs/,
  );
  await post(`/sales/${draft.id}/complete`, {});
  assert.equal((await f.get("/lenden/summary")).lenaHai, "98.00");
  const changed = { ...body, checkoutDiscount: "30", approvalId: request.id };
  q = await read(actor, (u) => postRoute(u, "/sales/quote", changed));
  assert.equal(q.requiresApproval, true);
});
test("shift closing records actual cash once and does not change the customer ledger", async () => {
  const f = await fixture(),
    pid = await customer(f),
    opened = await f.post("/shifts", { branchId: "main", openingCash: "500" });
  await f.post("/lenden/entries", {
    branchId: "main",
    customerId: pid,
    direction: "Out",
    amount: "100",
    method: 1,
    businessDate: "2026-11-28",
  });
  await f.post("/payments", {
    branchId: "main",
    partyId: pid,
    amount: "40",
    method: 1,
    businessDate: "2026-11-28",
  });
  await f.post("/expenses", {
    branchId: "main",
    amount: "20",
    method: 1,
    businessDate: "2026-11-28",
    category: "Tea",
    description: "Cash expense",
  });
  const current = await f.get(`/shifts/${opened.id}`);
  await f.post(`/shifts/${opened.id}/close`, {
    expectedRevision: current.revision,
    actualCash: "415",
    note: "Counted",
  });
  const closed = await f.get(`/shifts/${opened.id}`);
  assert.equal(closed.expectedCash, "420.00");
  assert.equal(closed.difference, "-5.00");
  assert.equal((await f.get("/lenden/summary")).lenaHai, "60.00");
  await assert.rejects(
    () =>
      f.post(`/shifts/${opened.id}/close`, {
        expectedRevision: current.revision,
        actualCash: "415",
      }),
    /changed|already closed/,
  );
});
test("quotation expiry, acceptance, revisions and conversion preserve the complete history", async () => {
  const f = await fixture(),
    pid = await customer(f),
    p = await quick(f),
    body = {
      branchId: "main",
      customerId: pid,
      businessDate: "2026-11-28",
      validUntil: "2027-01-01",
      supplyStateCode: "23",
      items: [
        { productVariantId: p.product.id, quantity: 1, unitPrice: "118" },
      ],
    };
  let q = await read(f.actor, (u) => postRoute(u, "/sales/quote", body));
  const a = await f.post("/quotations", { ...body, quoteToken: q.quoteToken });
  await f.post(`/quotations/${a.id}/accept`, {
    customerName: "Customer",
    channel: "Phone",
  });
  assert.equal((await f.get(`/quotations/${a.id}`)).status, "Accepted");
  const revised = { ...body, revisionOf: a.id, note: "Updated terms" };
  q = await read(f.actor, (u) => postRoute(u, "/sales/quote", revised));
  const b = await f.post("/quotations", {
    ...revised,
    quoteToken: q.quoteToken,
  });
  assert.equal((await f.get(`/quotations/${a.id}`)).status, "Superseded");
  assert.equal((await f.get(`/quotations/${b.id}`)).revisionNumber, 2);
  assert.equal((await f.get("/lenden/summary")).lenaHai, "0.00");
  const oldDraft = await f.post("/sales", { ...body, quotationId: a.id });
  await assert.rejects(
    () => f.post(`/sales/${oldDraft.id}/complete`, {}),
    /already converted/,
  );
});
test("grouped stock and analytics drill-downs preserve quantities, identity details and invoice attribution", async () => {
  const f = await fixture(),
    pid = await customer(f),
    p = await quick(f);
  await stock(f, true);
  const grouped = await f.get("/inventory/groups", { branchId: "main" });
  assert.equal(grouped.totalItems, 2);
  assert.equal(
    grouped.items.find((r: Row) => r.id === p.product.id).availableQuantity,
    10,
  );
  await sell(f, pid, p.product.id);
  const r = await f.get("/reports/business");
  assert.equal(r.breakdowns.category[0].label, "Accessories");
  assert.equal(r.breakdowns.staff[0].id, f.actor.id);
  assert.equal(
    (await f.get("/sales", { productVariantId: p.product.id })).totalItems,
    1,
  );
  assert.equal(
    (await f.get("/sales", { brand: "Not-the-brand" })).totalItems,
    0,
  );
});

test("condition photos are private, deduplicated and included in an encrypted isolated restoration drill", async () => {
  const f = await fixture(),
    pid = await customer(f),
    job = await repair(f, pid),
    second = await repair(f, pid),
    bytes = Buffer.alloc(600, 9);
  bytes[0] = 255;
  bytes[1] = 216;
  bytes[2] = 255;
  const body = {
    contentType: "image/jpeg",
    base64: bytes.toString("base64"),
    caption: "Test intake condition",
  };
  const first = await repairAction(f, job.id, "photos", body),
    again = await repairAction(f, job.id, "photos", body);
  assert.equal(first.id, again.id);
  assert.equal((await f.get(`/repairs/${job.id}`)).photos.length, 1);
  const photo = await f.get(`/repairs/${job.id}/photos/${first.id}`);
  assert.equal(photo.base64, body.base64);
  await assert.rejects(
    () => f.get(`/repairs/${second.id}/photos/${first.id}`),
    /not found/,
  );
  const other = await fixture();
  await assert.rejects(
    () => other.get(`/repairs/${job.id}/photos/${first.id}`),
    /not found/,
  );
  await f.post("/shifts", { branchId: "main", openingCash: "500" });
  const data = await snapshot(f.actor.shopId),
    key = Buffer.alloc(32, 9).toString("base64"),
    target = "drill-repair-" + randomUUID();
  await restoreToEmulator(unseal(seal(data, key), key), target);
  const restored = await snapshot(target);
  assert.deepEqual(restored.collections, data.collections);
  assert.equal(restored.collections.repairPhotos[0].base64, body.base64);
  assert.equal(restored.collections.shifts.length, 1);
  assert.equal(
    (
      await db().doc(`shops/${f.actor.shopId}/config/repairPhotoUsage`).get()
    ).data()?.bytes,
    600,
  );
});

test("staff stock corrections wait for owner review and stale approvals cannot overwrite a newer correction", async () => {
  const f = await fixture();
  await stock(f, true);
  const unit = (await f.get("/inventory")).items[0],
    staffId = randomUUID();
  await db()
    .doc(`shops/${f.actor.shopId}/members/${staffId}`)
    .set({
      id: staffId,
      isActive: true,
      isOwner: false,
      displayName: "Stock staff",
      branchIds: ["main"],
      permissions: ["inventory.view", "inventory.adjust"],
      requiresInventoryApproval: true,
    });
  const actor = { ...f.actor, id: staffId },
    post = (path: string, b: Row) =>
      command(actor, randomUUID(), path, b, (u) => postRoute(u, path, b));
  let detail = await f.get(`/inventory/${unit.id}/details`);
  const request = await post(`/inventory/${unit.id}/corrections`, {
    revision: detail.revision,
    color: "Mint",
    reason: "Check box label",
  });
  assert.equal(request.pendingApproval, true);
  assert.notEqual(
    (await f.get(`/inventory/${unit.id}/details`)).unit.color,
    "Mint",
  );
  let review = await f.get(`/approvals/${request.id}`);
  await f.post(`/approvals/${review.id}/approve`, {
    expectedRevision: review.revision,
    note: "Checked physical item",
  });
  assert.equal(
    (await f.get(`/inventory/${unit.id}/details`)).unit.color,
    "Mint",
  );
  detail = await f.get(`/inventory/${unit.id}/details`);
  const stale = await post(`/inventory/${unit.id}/corrections`, {
    revision: detail.revision,
    color: "Purple",
    reason: "Another change",
  });
  await f.post(`/inventory/${unit.id}/corrections`, {
    revision: detail.revision,
    color: "Blue",
    reason: "Owner physically checked",
  });
  review = await f.get(`/approvals/${stale.id}`);
  await assert.rejects(
    () =>
      f.post(`/approvals/${review.id}/approve`, {
        expectedRevision: review.revision,
        note: "Attempt stale approval",
      }),
    /changed/,
  );
  assert.equal(
    (await f.get(`/inventory/${unit.id}/details`)).unit.color,
    "Blue",
  );
});

test("counter action cards respect module permissions and exclude flagged customer calls", async () => {
  const f = await fixture(),
    pid = await customer(f);
  await quick(f);
  await f.post("/lenden/entries", {
    branchId: "main",
    customerId: pid,
    direction: "Out",
    amount: "100",
    method: 1,
    businessDate: "2026-11-28",
  });
  await f.post("/lenden/followups", {
    branchId: "main",
    customerId: pid,
    kind: "Promise",
    promiseDate: "2026-01-01",
    note: "Original promise",
  });
  assert(
    (await f.get("/dashboard/actions")).actions.some(
      (r: Row) => r.kind === "collection",
    ),
  );
  await f.post(`/customers/${pid}/safety`, {
    status: "Fraud",
    reason: "Test internal contact stop",
  });
  assert.equal(
    (await f.get("/dashboard/actions")).actions.some(
      (r: Row) => r.kind === "collection",
    ),
    false,
  );
  await read(f.actor, async (u) => {
    u.actor.isOwner = false;
    u.actor.permissions = ["reports.view"];
    assert.equal(
      (await getRoute(u, "/dashboard/actions", {})).actions.length,
      0,
    );
  });
});

test("manufacturer serial numbers containing a slash can be scanned without treating them as paths", async () => {
  const f = await fixture();
  const added = await f.post("/inventory/receive", {
    branchId: "main",
    quantity: 1,
    unitCost: "100",
    product: {
      name: "Slash serial device",
      category: "Electronics",
      brand: "Generic",
      serialized: true,
      hsn: "8518",
      taxRateId: "tax18",
      sellingPrice: "118",
    },
    deviceStock: [{ device: { serial: "69139/G5YN01872" } }],
  });
  const scanned = await f.get("/inventory/scan", { value: "69139/G5YN01872" });
  assert.equal(scanned.unit.id, added.units[0].id);
});

test("ten-box receiving preserves one model, distinct devices and safe retry", async () => {
  const f = await fixture(),
    body = {
      branchId: "main",
      quantity: 10,
      unitCost: "10000",
      product: {
        name: "Ten phones",
        category: "Mobile",
        brand: "Samsung",
        hsn: "85171300",
        taxRateId: "tax18",
        sellingPrice: "11800",
      },
      deviceStock: Array.from({ length: 10 }, (_, i) => ({
        device: {
          imei1: "3500000000000" + String(i).padStart(2, "0"),
          imei2: "3600000000000" + String(i).padStart(2, "0"),
          serial: "00BOX" + i,
        },
        ram: "8 GB",
        storage: i % 2 ? "512 GB" : "256 GB",
        color: i % 2 ? "Silver" : "Black",
      })),
    };
  const key = randomUUID(),
    added = await f.post("/inventory/receive", body, key),
    replayed = await f.post("/inventory/receive", body, key);
  assert.equal(added.product.id, replayed.product.id);
  assert.equal(added.units.length, 10);
  assert.equal((await f.get("/products")).totalItems, 1);
  assert.equal((await f.get("/inventory")).totalItems, 10);
  const details = await f.get(`/inventory/${added.units[9].id}/details`);
  assert.equal(details.current.storage, "512 GB");
  assert.equal(details.current.color, "Silver");
  assert.equal(details.model.id, added.product.id);
  await assert.rejects(
    () =>
      f.post("/inventory/receive", {
        ...body,
        existingProductVariantId: added.product.id,
        quantity: 1,
        deviceStock: [body.deviceStock[0]],
      }),
    /already exists/,
  );
  assert.equal((await f.get("/inventory")).totalItems, 10);
});

test("catalog corrections update stock and future bills while posted invoices remain unchanged", async () => {
  const f = await fixture(),
    pid = await customer(f),
    received = await f.post("/inventory/receive", {
      branchId: "main",
      quantity: 2,
      unitCost: "100",
      product: {
        name: "Original model",
        category: "Mobile",
        brand: "Samsung",
        hsn: "85171300",
        taxRateId: "tax18",
        sellingPrice: "118",
      },
      deviceStock: [
        {
          device: { imei1: "350000000000001" },
          ram: "8 GB",
          storage: "128 GB",
          color: "Black",
        },
        {
          device: { imei1: "350000000000002" },
          ram: "8 GB",
          storage: "256 GB",
          color: "Blue",
        },
      ],
    });
  const first = await sell(f, pid, received.product.id, {
    items: [
      {
        productVariantId: received.product.id,
        stockUnitId: received.units[0].id,
        quantity: 1,
        unitPrice: "118",
        taxInclusive: true,
      },
    ],
  });
  const oldInvoice = await f.get(`/sales/${first.id}`),
    original = await f.get(`/products/${received.product.id}`);
  await f.post(`/products/${received.product.id}`, {
    ...original,
    expectedRevision: original.revision,
    name: "Corrected model",
    brand: "Generic",
    category: "Electronics",
    itemType: "Smartphone",
  });
  const detail = await f.get(`/inventory/${received.units[1].id}/details`);
  assert.equal(detail.current.brand, "Generic");
  assert.equal(detail.current.category, "Electronics");
  assert.match(detail.current.description, /Corrected model/);
  const exported = await read(f.actor, (u) =>
    exportRows(u, "/inventory/export", {}),
  );
  assert(exported.every((r: Row) => r.brand === "Generic"));
  assert.equal(
    (await f.get(`/sales/${first.id}`)).items[0].description,
    oldInvoice.items[0].description,
  );
  await assert.rejects(
    () =>
      f.post(`/products/${received.product.id}`, {
        ...original,
        expectedRevision: original.revision,
        name: "Stale edit",
      }),
    /changed/,
  );
  const second = await sell(f, pid, received.product.id, {
    items: [
      {
        productVariantId: received.product.id,
        stockUnitId: received.units[1].id,
        quantity: 1,
        unitPrice: "118",
        taxInclusive: true,
      },
    ],
  });
  assert.match(
    (await f.get(`/sales/${second.id}`)).items[0].description,
    /Corrected model/,
  );
});

test("flat supplier purchase retains full cost and later sales calculate output GST independently", async () => {
  const f = await fixture();
  const settings = await f.get("/settings");
  await f.post("/settings", {
    ...settings,
    gstRegistered: true,
    gstin: "23ABCDE1234F1Z5",
    stateCode: "23",
  });
  const pid = await customer(f),
    s = await f.post("/suppliers", {
      name: "Flat supplier",
      phone: "9876500022",
      stateCode: "23",
    }),
    p = await f.post("/products", {
      name: "Flat purchase charger",
      category: "Accessories",
      brand: "Generic",
      hsn: "85044090",
      taxRateId: "tax18",
      sellingPrice: "11800",
      serialized: false,
    });
  const purchase = await f.post("/purchases", {
    branchId: "main",
    supplierId: s.id ?? s,
    supplierInvoice: "FLAT-1",
    businessDate: "2026-11-29",
    purchaseTaxMode: "Flat",
    items: [
      {
        productVariantId: p.id,
        quantity: 2,
        unitCost: "10000",
        taxInclusive: true,
      },
    ],
  });
  await f.post(`/purchases/${purchase.id}/complete`, {});
  const held = (await f.get("/inventory/balances")).items[0];
  assert.equal(held.purchaseValue, "20000.00");
  assert.equal(held.costValue, "20000.00");
  const local = await sell(f, pid, p.id, {
    items: [
      {
        productVariantId: p.id,
        quantity: 1,
        unitPrice: "11800",
        taxInclusive: true,
      },
    ],
  });
  const localBill = await f.get(`/sales/${local.id}`);
  assert.equal(localBill.cgst, "900.00");
  assert.equal(localBill.sgst, "900.00");
  assert.equal(localBill.taxable, "10000.00");
  const interstate = await sell(f, pid, p.id, {
    supplyStateCode: "27",
    items: [
      {
        productVariantId: p.id,
        quantity: 1,
        unitPrice: "10000",
        taxInclusive: false,
      },
    ],
  });
  assert.equal((await f.get(`/sales/${interstate.id}`)).igst, "1800.00");
});

test("staff cannot lower a device or model selling price to bypass owner discount approval", async () => {
  const f = await fixture();
  await stock(f, true);
  const row = (await f.get("/inventory")).items[0],
    detail = await f.get(`/inventory/${row.id}/details`),
    model = await f.get(`/products/${row.productVariantId}`),
    uid = randomUUID();
  await db()
    .doc(`shops/${f.actor.shopId}/members/${uid}`)
    .set({
      id: uid,
      isActive: true,
      isOwner: false,
      displayName: "Stock staff",
      branchIds: ["main"],
      permissions: ["inventory.view", "inventory.adjust", "inventory.create"],
    });
  const actor = { ...f.actor, id: uid },
    post = (path: string, b: Row) =>
      command(actor, randomUUID(), path, b, (u) => postRoute(u, path, b));
  const queued = await post(`/inventory/${row.id}/corrections`, {
    revision: detail.revision,
    sellingPrice: "50",
    reason: "Lower price",
  });
  assert.equal(queued.pendingApproval, true);
  assert.equal(
    (await f.get(`/inventory/${row.id}/details`)).unit.sellingPrice,
    "118.00",
  );
  const productReview = await post(`/products/${model.id}`, {
    ...model,
    branchId: "main",
    expectedRevision: model.revision,
    sellingPrice: "60",
  });
  assert.equal(productReview.pendingApproval, true);
  assert.equal((await f.get(`/products/${model.id}`)).sellingPrice, "118.00");
  const pending = await read(actor, (u) => getRoute(u, "/approvals", {}));
  assert.equal(pending.totalItems, 2);
  const approval = await f.get(`/approvals/${productReview.approvalId}`);
  await f.post(`/approvals/${approval.id}/approve`, {
    expectedRevision: approval.revision,
    note: "Owner reviewed model price",
  });
  assert.equal((await f.get(`/products/${model.id}`)).sellingPrice, "60.00");
});

test("maintenance blocks reads, queued commands and cross-shop interference during replacement", async () => {
  const f = await fixture(),
    other = await fixture();
  const root = db().doc(`shops/${f.actor.shopId}`);
  await root.set({ maintenance: { operation: "test" } }, { merge: true });
  await assert.rejects(() => f.get("/lenden/accounts"), /updated safely/);
  await assert.rejects(() => customer(f), /updated safely/);
  assert.equal((await other.get("/customers")).totalItems, 0);
  await root.set({ maintenance: null }, { merge: true });
  assert(await customer(f));
});
test("dynamic finance reports and exports select identical invoices and linked receipts", async () => {
  const f = await fixture(),
    pid = await customer(f),
    p = await quick(f);
  const financed = await sell(f, pid, p.product.id, {
    finance: { provider: "BAJAJ", customerDownPayment: "18" },
    payments: [{ method: 1, amount: "18" }],
  });
  await sell(f, pid, p.product.id, {
    payments: [{ method: 2, amount: "118" }],
  });
  const r = await f.get("/reports/business", {
    branchId: "main",
    from: "2026-11-01",
    to: "2026-11-30",
    finance: "BAJAJ",
  });
  assert.equal(r.invoices, 1);
  assert.equal(r.paymentsReceived, "18.00");
  assert.equal(r.financeAssigned, "100.00");
  assert.equal(r.customerOutstanding, "0.00");
  assert(r.filterOptions.staff.length);
  const rows = await read(f.actor, (u) =>
    exportRows(u, "/exports/sales", { branchId: "main", finance: "BAJAJ" }),
  );
  assert.equal(rows.length, 1);
  assert.equal(rows[0].id, financed.id);
  await assert.rejects(
    () => f.get("/reports/business", { from: "2026-12-01", to: "2026-01-01" }),
    /start date/,
  );
});
test("GST review explicitly distinguishes unregistered shops from configured local and interstate billing", async () => {
  const f = await fixture(),
    pid = await customer(f),
    p = await quick(f);
  const request = {
    branchId: "main",
    customerId: pid,
    businessDate: "2026-11-29",
    supplyStateCode: "23",
    items: [
      {
        productVariantId: p.product.id,
        quantity: 1,
        unitPrice: "118",
        taxInclusive: true,
      },
    ],
  };
  let q = await read(f.actor, (u) => postRoute(u, "/sales/quote", request));
  assert.equal(q.tax, "0.00");
  assert.equal(q.gstMode, "Unregistered");
  await db()
    .doc(`shops/${f.actor.shopId}/config/settings`)
    .set(
      { gstRegistered: true, gstin: "23ABCDE1234F1Z5", stateCode: "23" },
      { merge: true },
    );
  q = await read(f.actor, (u) => postRoute(u, "/sales/quote", request));
  assert.equal(q.tax, "18.00");
  assert.equal(q.cgst, "9.00");
  assert.equal(q.sgst, "9.00");
  q = await read(f.actor, (u) =>
    postRoute(u, "/sales/quote", { ...request, supplyStateCode: "27" }),
  );
  assert.equal(q.igst, "18.00");
  assert.equal(q.cgst, "0.00");
});

test("live ledger search, summary and exports share note/date filters across all result pages", async () => {
  const f = await fixture(),
    p = await customer(f, {
      name: "Search Test Customer",
      phone: "9876500001",
    });
  await f.post("/lenden/entries", {
    branchId: "main",
    customerId: p,
    direction: "Out",
    amount: "2000",
    businessDate: "2024-01-01",
    note: "Phone original source",
  });
  await f.post("/payments", {
    branchId: "main",
    partyId: p,
    method: 1,
    amount: "1000",
    businessDate: "2024-02-01",
  });
  await f.post("/lenden/entries", {
    branchId: "main",
    customerId: p,
    direction: "Out",
    amount: "3000",
    businessDate: "2025-06-06",
    note: "Cooler unique village",
  });
  const q = {
    branchId: "main",
    search: "unique village",
    originalFrom: "2025-01-01",
    originalTo: "2025-12-31",
  };
  const list = await f.get("/lenden/accounts", q),
    summary = await f.get("/lenden/summary", q),
    exported = await read(f.actor, (u) =>
      exportRows(u, "/lenden/accounts/export", { ...q, page: 2, pageSize: 20 }),
    );
  assert.equal(list.totalItems, 1);
  assert.equal(list.items[0].lenaHai, "3000.00");
  assert.equal(summary.lenaHai, "3000.00");
  assert.equal(exported[0].origins.length, 1);
  assert.equal(list.items[0].accountNetBalance, "4000.00");
  assert.equal(
    (
      await f.get("/lenden/accounts", {
        branchId: "main",
        search: "+91 98765 00001",
      })
    ).totalItems,
    1,
  );
  assert.equal(
    (
      await f.get("/lenden/accounts", {
        branchId: "main",
        search: "original source",
      })
    ).items[0].lenaHai,
    "1000.00",
  );
  assert.equal((await f.get("/customers/" + p)).balance, "4000.00");
});

test("A4 call sheets exclude shop-held credit even when credit accounts are selected", async () => {
  const f = await fixture(),
    p = await customer(f);
  await f.post("/payments", {
    branchId: "main",
    partyId: p,
    method: 1,
    amount: "500",
    businessDate: "2026-11-29",
  });
  assert.equal(
    (await f.get("/lenden/accounts", { filter: "credit" })).totalItems,
    1,
  );
  const rows = await read(f.actor, (u) =>
    exportRows(u, "/lenden/accounts/call-sheet/pdf", { filter: "credit" }),
  );
  assert.equal(rows.length, 0);
});

test("dashboard purchase statistics count completed branch purchases in period and respect permission", async () => {
  const f = await fixture(),
    added = await quick(f);
  const supplier = await f.post("/suppliers", {
    name: "Statistics Supplier",
    phone: "9876500022",
    stateCode: "23",
  });
  const body = {
    branchId: "main",
    supplierId: supplier,
    supplierInvoice: "STAT-1",
    businessDate: "2026-11-28",
    items: [
      {
        productVariantId: added.product.id,
        quantity: 2,
        unitCost: "100",
        taxInclusive: true,
      },
    ],
  };
  const purchase = await f.post("/purchases", body);
  await f.post(`/purchases/${purchase.id}/complete`, {});
  await f.post("/purchases", { ...body, supplierInvoice: "STAT-DRAFT" });
  const query = { branchId: "main", from: "2026-11-28", to: "2026-11-28" };
  const result = await f.get("/dashboard/summary", query);
  assert.equal(result.purchaseValue, "200.00");
  assert.equal(result.purchaseInvoices, 1);
  assert.equal(
    (
      await f.get("/dashboard/summary", {
        ...query,
        from: "2026-11-29",
        to: "2026-11-29",
      })
    ).purchaseValue,
    "0.00",
  );
  assert.equal(
    (await f.get("/dashboard/summary", { ...query, branchId: "other" }))
      .purchaseValue,
    "0.00",
  );
  const staffId = randomUUID();
  await db().doc(`profiles/${staffId}`).set({ shopId: f.actor.shopId });
  await db()
    .doc(`shops/${f.actor.shopId}/members/${staffId}`)
    .set({
      isOwner: false,
      isActive: true,
      permissions: ["reports.view"],
      branchIds: ["main"],
    });
  const restricted = await context(staffId);
  const safe = await read(restricted, (u) =>
    getRoute(u, "/dashboard/summary", query),
  );
  assert.equal(safe.purchaseValue, undefined);
  assert.equal(safe.purchaseInvoices, undefined);
  assert.equal(safe.grossProfit, undefined);
});

test("revision read cache reduces repeat reads, invalidates after writes and never drives financial posting", async () => {
  const f = await fixture(),
    added = await quick(f),
    pid = await customer(f);
  const query = { branchId: "main", from: "2026-11-01", to: "2026-11-30" };
  const stats = () =>
    read(f.actor, async (u) => ({
      value: await getRoute(u, "/dashboard/summary", query),
      metrics: u.readMetrics,
    }));
  const cold = await stats(),
    warm = await stats();
  assert.deepEqual(warm.value, cold.value);
  assert(cold.metrics.documents > 0);
  assert.equal(warm.metrics.documents, 0);
  assert(warm.metrics.cacheHits > 0);
  // Poison a caller's DTO: later responses and posting must still use original data.
  await read(f.actor, async (u) => {
    const rows = await u.list("balances");
    rows[0].quantity = 10000;
  });
  const invoice = await sell(f, pid, added.product.id);
  assert(invoice.id);
  const fresh = await stats();
  assert(fresh.metrics.documents > 0);
  assert.equal(fresh.value.invoices, 1);
  assert.equal((await f.get("/inventory/balances")).items[0].quantity, 9);
  const staffId = randomUUID();
  await db().doc(`profiles/${staffId}`).set({ shopId: f.actor.shopId });
  await db()
    .doc(`shops/${f.actor.shopId}/members/${staffId}`)
    .set({
      isOwner: false,
      isActive: true,
      permissions: ["reports.view"],
      branchIds: ["main"],
    });
  const staff = await context(staffId),
    safe = await read(staff, (u) => getRoute(u, "/dashboard/summary", query));
  assert.equal(safe.grossProfit, undefined);
  assert.equal(safe.purchaseValue, undefined);
  await db()
    .doc(`shops/${f.actor.shopId}/members/${staffId}`)
    .update({ isActive: false });
  await assert.rejects(
    () => read(staff, (u) => getRoute(u, "/dashboard/summary", query)),
    /disabled/,
  );
});

test("combined workspace and catalogue reads preserve the existing authorized endpoint data", async () => {
  const f = await fixture();
  const combined = await f.get("/workspace/bootstrap"),
    lookups = await f.get("/catalog/lookups");
  assert.deepEqual(combined.business, await f.get("/business"));
  assert.deepEqual(combined.branches, await f.get("/branches"));
  assert.deepEqual(combined.billing, await f.get("/billing-context"));
  assert.deepEqual(combined.states, await f.get("/gst-states"));
  assert.deepEqual(lookups.categories, await f.get("/categories"));
  assert.deepEqual(lookups.brands, await f.get("/brands"));
  assert.deepEqual(lookups.taxes, await f.get("/tax-rates"));
});

test("HTTP thermal labels validate options, isolate shops and never mutate stock", async () => {
  const f = await fixture(),
    other = await fixture(),
    p = await quick(f),
    foreign = await quick(other);
  await getAuth().createUser({
    uid: f.actor.id,
    email: f.actor.email,
    emailVerified: true,
  });
  const custom = await getAuth().createCustomToken(f.actor.id);
  const signed = await fetch(
    `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=fake`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ token: custom, returnSecureToken: true }),
    },
  );
  const token = ((await signed.json()) as Row).idToken,
    server = app.listen(0);
  const root = db().doc(`shops/${f.actor.shopId}`),
    before = (await root.get()).data()!.revision;
  try {
    const base = `http://127.0.0.1:${(server.address() as any).port}/api/v1/inventory/labels/pdf`;
    const get = (q: Row) =>
      fetch(
        `${base}?${new URLSearchParams({ kind: "product", ids: p.product.id, ...q })}`,
        { headers: { Authorization: `Bearer ${token}` } },
      );
    const printed = await get({
      showPrice: "true",
      copies: "2",
      size: "50x30",
    });
    assert.equal(printed.status, 200);
    const bytes = Buffer.from(await printed.arrayBuffer());
    assert.equal(bytes.subarray(0, 4).toString(), "%PDF");
    assert.equal(
      (bytes.toString("latin1").match(/\/Type \/Page\b/g) ?? []).length,
      2,
    );
    for (const q of [
      { showPrice: "yes" },
      { copies: "1.5" },
      { kind: "bad" },
      { size: "bad" },
    ])
      assert.equal((await get(q)).status, 400);
    assert.equal((await get({ ids: foreign.product.id })).status, 404);
    // A second branch's physical device must not be accessible to a main-only staff member.
    const remote = await f.post("/branches", {
        name: "Other branch",
        code: "OTHR",
      }),
      device = await stock(f, true);
    const unit = (await f.get("/inventory")).items[0];
    await db()
      .doc(`shops/${f.actor.shopId}/units/${unit.id}`)
      .update({ branchId: remote.id });
    await db()
      .doc(`shops/${f.actor.shopId}/members/${f.actor.id}`)
      .update({
        isOwner: false,
        permissions: ["reports.export", "inventory.view"],
        branchIds: ["main"],
      });
    assert.equal((await get({ kind: "unit", ids: unit.id })).status, 403);
    await db()
      .doc(`shops/${f.actor.shopId}/members/${f.actor.id}`)
      .update({ permissions: ["inventory.view"] });
    assert.equal((await get({})).status, 403);
    assert.equal((await f.get("/inventory/balances")).items[0].quantity, 10);
    // Only the explicit fixture commands advanced revision, never the label reads.
    assert.equal((await root.get()).data()!.revision, before + 2);
  } finally {
    await new Promise<void>((resolve) => server.close(() => resolve()));
  }
});

test("provider receipts are idempotent, concurrent limits hold and customer LenDen never changes", async () => {
  const f = await fixture(),
    pid = await customer(f),
    p = await quick(f),
    sale = await sell(f, pid, p.product.id, {
      finance: { provider: "BAJAJ", customerDownPayment: "18" },
      payments: [{ method: 1, amount: "10" }],
    });
  const before = (await f.get("/lenden/summary")).lenaHai,
    body = {
      amount: "60",
      method: 4,
      reference: "BANK-ONE",
      direction: "In",
      businessDate: "2026-11-28",
    },
    key = randomUUID(),
    path = `/finance/${sale.id}/settlements`;
  const result = await f.post(path, body, key);
  assert.equal((await f.post(path, body, key)).id, result.id);
  assert.equal((await f.get(`/finance/${sale.id}`)).invoice.remaining, "40.00");
  const concurrent = await Promise.allSettled([
    f.post(path, { ...body, amount: "30", reference: "BANK-TWO" }),
    f.post(path, { ...body, amount: "30", reference: "BANK-THREE" }),
  ]);
  assert.equal(concurrent.filter((r) => r.status === "fulfilled").length, 1);
  assert.equal((await f.get("/lenden/summary")).lenaHai, before);
  assert.equal((await f.get(`/finance/${sale.id}`)).invoice.remaining, "10.00");
  const other = await fixture();
  await assert.rejects(() => other.get(`/finance/${sale.id}`), /not found/); // No cross-shop invoice disclosure.
});
test("daily closing preserves snapshots, flags late changes and requires owner review after revision", async () => {
  const f = await fixture(),
    pid = await customer(f);
  const day = {
    branchId: "main",
    businessDate: "2026-11-28",
    openingCash: "100",
  };
  await f.post("/payments", {
    branchId: "main",
    partyId: pid,
    direction: "In",
    method: 1,
    amount: "20",
    businessDate: day.businessDate,
  });
  let preview = await f.get("/daily-closing/preview", day);
  assert.equal(preview.expectedCash, "120.00");
  const saved = await f.post("/daily-closing", {
    ...day,
    actualCash: "120",
    previewToken: preview.previewToken,
  });
  let closing = await f.get(`/daily-closing/${saved.id}`);
  assert.equal(closing.lateChanges, false);
  await f.post("/payments", {
    branchId: "main",
    partyId: pid,
    direction: "In",
    method: 1,
    amount: "5",
    businessDate: day.businessDate,
  });
  assert.equal((await f.get(`/daily-closing/${saved.id}`)).lateChanges, true);
  await assert.rejects(
    () =>
      f.post(`/daily-closing/${saved.id}/review`, {
        ...day,
        expectedRevision: closing.revision,
        note: "checked",
      }),
    /changed/,
  );
  preview = await f.get("/daily-closing/preview", day);
  await f.post("/daily-closing", {
    ...day,
    actualCash: "124",
    note: "One rupee short",
    reason: "Late receipt included",
    expectedRevision: closing.revision,
    previewToken: preview.previewToken,
  });
  closing = await f.get(`/daily-closing/${saved.id}`);
  assert.equal(closing.expectedCash, "125.00");
  assert.equal(closing.difference, "-1.00");
  assert.equal(closing.versions.length, 1);
  assert.equal(closing.versions[0].actualCash, "120.00");
  await f.post(`/daily-closing/${saved.id}/review`, {
    ...day,
    expectedRevision: closing.revision,
    note: "Count verified",
  });
  assert.equal((await f.get(`/daily-closing/${saved.id}`)).status, "Reviewed");
  await assert.rejects(
    () =>
      f.post("/daily-closing", {
        ...day,
        actualCash: "125",
        previewToken: preview.previewToken,
      }),
    /already exists|changed/,
  );
  const snap = await snapshot(f.actor.shopId);
  assert.equal(snap.collections.dailyClosings.length, 1);
  assert.equal(snap.collections.closingVersions.length, 1);
  const target = `drill-${randomUUID()}`;
  await restoreToEmulator(snap, target);
  assert.equal(
    (await db().doc(`shops/${target}/dailyClosings/${saved.id}`).get()).get(
      "status",
    ),
    "Reviewed",
  );
});
test("customer and device histories aggregate matching records and respect view and shop boundaries", async () => {
  const f = await fixture(),
    pid = await customer(f),
    other = await customer(f, { name: "Other", phone: "9876500999" });
  await stock(f, true);
  const unit = (await f.get("/inventory")).items[0];
  const sale = await sell(f, pid, unit.productVariantId, {
    items: [
      {
        productVariantId: unit.productVariantId,
        stockUnitId: unit.id,
        quantity: 1,
        unitPrice: "118",
        taxInclusive: true,
      },
    ],
  });
  const device = await f.get(`/inventory/${unit.id}/history`);
  assert(
    device.items.some(
      (e: Row) => e.kind === "Invoice" && e.sourceId === sale.id,
    ),
  );
  const history = await f.get(`/customers/${pid}/history`);
  assert(history.items.some((e: Row) => e.kind === "Invoice"));
  assert.equal((await f.get(`/customers/${other}/history`)).totalItems, 0);
  const foreign = await fixture();
  await assert.rejects(
    () => foreign.get(`/customers/${pid}/history`),
    /not found/,
  );
  await db()
    .doc(`shops/${f.actor.shopId}/members/${f.actor.id}`)
    .update({
      isOwner: false,
      permissions: ["customers.view"],
      branchIds: ["main"],
    });
  const privateHistory = await f.get(`/customers/${pid}/history`);
  assert(
    !privateHistory.items.some((e: Row) =>
      ["Ledger", "Invoice", "Payment"].includes(e.kind),
    ),
  );
  await assert.rejects(() => f.get("/owner-alerts"), /owner/);
});
test("temporary support is read-only even with forged write rights and expiry blocks server and direct status reads", async () => {
  const f = await fixture(),
    ref = db().doc(`shops/${f.actor.shopId}/members/${f.actor.id}`);
  await ref.update({
    isOwner: false,
    supportReadOnly: true,
    permissions: ["inventory.view", "payments.create"],
    accessExpiresAtUtc: new Date(Date.now() + 3600000).toISOString(),
    accessExpiresAtMillis: Date.now() + 3600000,
  });
  await f.get("/inventory");
  await assert.rejects(() => f.post("/payments", {}), /Read-only support/);
  await ref.update({
    accessExpiresAtUtc: new Date(Date.now() - 1000).toISOString(),
    accessExpiresAtMillis: Date.now() - 1000,
  });
  await assert.rejects(() => f.get("/inventory"), /expired/);
  await assert.rejects(() => context(f.actor.id), /expired/);
  await db()
    .doc(`shops/${f.actor.shopId}/publicStatus/sync`)
    .set({ backup: "ready" });
  const client = rules
    .authenticatedContext(f.actor.id, { email_verified: true })
    .firestore();
  await assertFails(
    getDoc(doc(client, `shops/${f.actor.shopId}/publicStatus/sync`)),
  );
});

test("financed returns create provider credit, actual provider refunds settle it and erroneous entries remain auditable", async () => {
  const f = await fixture(),
    pid = await customer(f),
    p = await quick(f),
    sale = await sell(f, pid, p.product.id, {
      finance: { provider: "BAJAJ", customerDownPayment: "18" },
      payments: [{ method: 1, amount: "18" }],
    });
  const path = `/finance/${sale.id}/settlements`,
    entry = await f.post(path, {
      direction: "In",
      amount: "100",
      method: 4,
      reference: "PROVIDER-PAID",
      businessDate: "2026-11-28",
    });
  await f.post(`/sales/${sale.id}/returns`, {
    businessDate: "2026-11-28",
    reason: "Returned charger",
    items: [
      { saleItemId: sale.items[0].id, quantity: 1, disposition: "Restock" },
    ],
    refund: { amount: "18", method: 1 },
  });
  assert.equal(
    (await f.get(`/finance/${sale.id}`)).invoice.remaining,
    "-100.00",
  );
  await f.post(path, {
    direction: "Out",
    amount: "100",
    method: 4,
    reference: "PROVIDER-REFUND",
    businessDate: "2026-11-28",
  });
  assert.equal((await f.get(`/finance/${sale.id}`)).invoice.remaining, "0.00");
  assert.equal((await f.get("/lenden/summary")).lenaHai, "0.00");
  await f.post(`${path}/${entry.id}/reverse`, {
    reason: "Duplicate bank statement entry",
  });
  const detail = await f.get(`/finance/${sale.id}`);
  assert.equal(detail.settlements.length, 2);
  assert(detail.settlements.find((e: Row) => e.id === entry.id).isReversed);
  assert.equal(detail.invoice.received, "-100.00");
  const snap = await snapshot(f.actor.shopId),
    target = `drill-${randomUUID()}`;
  await restoreToEmulator(snap, target);
  assert.equal(
    (await db().collection(`shops/${target}/financeSettlements`).get()).size,
    2,
  );
});
test("finance exports match provider, status, search and invoice-date filters across pagination", async () => {
  const f = await fixture(),
    pid = await customer(f),
    p = await quick(f);
  await sell(f, pid, p.product.id, {
    finance: { provider: "BAJAJ", customerDownPayment: "18" },
  });
  await sell(f, pid, p.product.id, {
    finance: { provider: "TVS", customerDownPayment: "18" },
  });
  const rows = await f.get("/finance/export", {
    provider: "BAJAJ",
    status: "pending",
    from: "2026-11-28",
    to: "2026-11-28",
    search: "Customer",
    pageSize: 1,
    page: 99,
  });
  assert.equal(rows.length, 1);
  assert.equal(rows[0].provider, "BAJAJ");
  assert.equal((await f.get("/finance/export", { provider: "DMI" })).length, 0);
  await db()
    .doc(`shops/${f.actor.shopId}/members/${f.actor.id}`)
    .update({
      isOwner: false,
      permissions: ["sales.view", "reports.view"],
      branchIds: ["main"],
    });
  await assert.rejects(() => f.get("/finance/export"), /role/);
});

test("cash finance receipts reconcile in staff shifts as well as shop-wide daily closing", async () => {
  const f = await fixture(),
    pid = await customer(f),
    p = await quick(f),
    sale = await sell(f, pid, p.product.id, {
      finance: { provider: "BAJAJ", customerDownPayment: "18" },
    }),
    shift = await f.post("/shifts", { branchId: "main", openingCash: "50" });
  await f.post(`/finance/${sale.id}/settlements`, {
    direction: "In",
    amount: "100",
    method: 1,
    reference: "Cash from provider",
    businessDate: "2026-11-28",
  });
  const current = await f.get(`/shifts/${shift.id}`);
  await f.post(`/shifts/${shift.id}/close`, {
    expectedRevision: current.revision,
    actualCash: "150",
  });
  assert.equal((await f.get(`/shifts/${shift.id}`)).expectedCash, "150.00");
});

test("owner explicitly creates bounded read-only support, invalid scopes create no Auth account and access changes stay audited", async () => {
  const f = await fixture();
  await getAuth().createUser({
    uid: f.actor.id,
    email: f.actor.email,
    emailVerified: true,
  });
  const custom = await getAuth().createCustomToken(f.actor.id),
    authResponse = await fetch(
      `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=fake`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ token: custom, returnSecureToken: true }),
      },
    );
  const token = ((await authResponse.json()) as Row).idToken,
    server = app.listen(0);
  try {
    const base = `http://127.0.0.1:${(server.address() as any).port}/api/v1`,
      body = {
        requestKey: randomUUID(),
        login: `support-${randomUUID()}@example.test`,
        password: "Temporary-Support-Password-123",
        displayName: "Approved support",
        phone: "+919000000002",
        permissions: ["inventory.view"],
        branchIds: ["main"],
        supportReadOnly: true,
        accessExpiresAtUtc: new Date(Date.now() + 3600000).toISOString(),
      };
    const send = (path: string, value: Row) =>
      fetch(`${base}${path}`, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${token}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify(value),
      });
    const invalid = {
      ...body,
      login: `bad-support-${randomUUID()}@example.test`,
      permissions: ["payments.create"],
    };
    assert.equal((await send("/staff/create", invalid)).status, 400);
    await assert.rejects(
      () => getAuth().getUserByEmail(invalid.login),
      /no user|not found|no user record/i,
    );
    const response = await send("/staff/create", body);
    assert.equal(response.status, 200);
    const member = (await response.json()) as Row,
      profile = await context(member.id);
    assert.equal(profile.supportReadOnly, true);
    assert(profile.accessExpiresAtMillis > Date.now());
    assert.deepEqual(profile.permissions, ["inventory.view"]);
    const audit = await db()
      .collection(`shops/${f.actor.shopId}/audit`)
      .where("resourceId", "==", member.id)
      .get();
    assert(audit.size > 0);
  } finally {
    await new Promise<void>((resolve) => server.close(() => resolve()));
  }
});

test("collection follow-ups persist contact dates and clearing promises removes false owner alerts", async () => {
  const f = await fixture(),
    pid = await customer(f);
  await f.post("/lenden/entries", {
    branchId: "main",
    customerId: pid,
    direction: "Out",
    amount: "100",
    businessDate: "2024-01-01",
    note: "First advance",
  });
  await f.post("/lenden/followups", {
    branchId: "main",
    customerId: pid,
    kind: "Promise",
    promiseDate: "2020-01-01",
    nextContactDate: "2020-01-02",
    note: "Will pay after market",
  });
  let row = (await f.get("/lenden/accounts", { collection: "contact_due" }))
    .items[0];
  assert.equal(row.nextContactDate, "2020-01-02");
  assert.equal(row.promiseDate, "2020-01-01");
  assert(
    (await f.get("/owner-alerts")).items.some(
      (r: Row) => r.title === "Overdue promise",
    ),
  );
  await f.post("/lenden/followups", {
    branchId: "main",
    customerId: pid,
    kind: "ClearPromise",
    note: "Payment date no longer agreed",
  });
  assert.equal(
    (await f.get("/lenden/accounts", { collection: "overdue" })).totalItems,
    0,
  );
  assert(
    !(await f.get("/owner-alerts")).items.some(
      (r: Row) => r.title === "Overdue promise",
    ),
  );
  assert.equal(
    (await f.get("/lenden/accounts", { collection: "contact_due" })).totalItems,
    1,
  );
  await f.post("/lenden/followups", {
    branchId: "main",
    customerId: pid,
    kind: "ClearContact",
    nextContactDate: "2099-01-01",
    note: "No further contact scheduled",
  });
  assert.equal(
    (await f.get("/lenden/accounts", { collection: "contact_due" })).totalItems,
    0,
  );
  await f.post("/lenden/followups", {
    branchId: "main",
    customerId: pid,
    kind: "Unreachable",
    nextContactDate: "2020-01-02",
    note: "Retry after opening",
  });
  row = (await f.get("/lenden/accounts", { collection: "contact_due" }))
    .items[0];
  assert.equal(row.lastOutcome, "Unreachable");
  const snap = await snapshot(f.actor.shopId),
    target = `drill-${randomUUID()}`;
  await restoreToEmulator(snap, target);
  const recovered = await db().collection(`shops/${target}/followups`).get();
  assert(
    recovered.docs.some(
      (d) =>
        d.get("nextContactDate") === "2020-01-02" &&
        d.get("kind") === "Unreachable",
    ),
  );
  await f.post(`/customers/${pid}/safety`, {
    status: "Blacklist",
    reason: "Internal review",
  });
  assert.equal(
    (await f.get("/lenden/accounts", { collection: "contact_due" })).totalItems,
    0,
  );
  assert.equal(
    (await f.get("/lenden/accounts", { collection: "flagged" })).totalItems,
    1,
  );
});
test("customer profile hides financial balance and private collection notes without credit permission", async () => {
  const f = await fixture(),
    pid = await customer(f);
  await f.post("/lenden/entries", {
    branchId: "main",
    customerId: pid,
    direction: "Out",
    amount: "100",
    businessDate: "2024-01-01",
    note: "Private loan",
  });
  await f.post("/lenden/followups", {
    branchId: "main",
    customerId: pid,
    kind: "Note",
    note: "Private collection discussion",
  });
  assert.equal((await f.get(`/customers/${pid}`)).balance, "100.00");
  await db()
    .doc(`shops/${f.actor.shopId}/members/${f.actor.id}`)
    .update({
      isOwner: false,
      permissions: ["customers.view", "customers.manage"],
      branchIds: ["main"],
    });
  const restricted = await f.get(`/customers/${pid}`);
  assert(!("balance" in restricted));
  assert.deepEqual(restricted.notes, []);
  await assert.rejects(() => f.get(`/customers/${pid}/ledger`), /role/);
  await assert.rejects(
    () =>
      f.post("/lenden/followups", {
        branchId: "main",
        customerId: pid,
        kind: "Note",
        note: "Forbidden financial note",
      }),
    /owner|role/,
  );
});
test("customer ledger running balance survives date and search filters and another shop cannot read it", async () => {
  const f = await fixture(),
    pid = await customer(f),
    branchId = "main";
  await f.post("/lenden/entries", {
    branchId,
    customerId: pid,
    direction: "Out",
    amount: "100",
    businessDate: "2024-01-01",
    note: "First loan",
  });
  await f.post("/lenden/entries", {
    branchId,
    customerId: pid,
    direction: "In",
    amount: "40",
    businessDate: "2024-02-01",
  });
  await f.post("/lenden/entries", {
    branchId,
    customerId: pid,
    direction: "Out",
    amount: "80",
    businessDate: "2025-06-06",
    note: "Second loan",
  });
  const row = (
    await f.get(`/customers/${pid}/ledger`, {
      search: "Second loan",
      from: "2025-01-01",
      pageSize: 20,
    })
  ).items[0];
  assert.equal(row.runningBalance, "140.00");
  assert.equal(row.businessDate, "2025-06-06");
  const foreign = await fixture();
  await assert.rejects(
    () => foreign.get(`/customers/${pid}/ledger`),
    /not found/,
  );
});

test("owners cannot directly forge license expiry, QR approvals or global payment configuration", async () => {
  const f = await fixture(),
    client = rules
      .authenticatedContext(f.actor.id, { email_verified: true })
      .firestore();
  for (const path of [
    `shops/${f.actor.shopId}/subscriptions/current`,
    `shops/${f.actor.shopId}/licensePayments/fake`,
    `shops/${f.actor.shopId}/manualLicenseRequests/fake`,
    "platformBilling/config",
    "platformManualClaims/fake",
  ])
    await assertFails(
      setDoc(doc(client, path), {
        expiresAtUtc: "2099-01-01",
        status: "Approved",
      }),
    );
  await assertFails(getDoc(doc(client, "platformManualClaims/fake")));
});

test("contact import is idempotent, duplicate safe, tenant scoped and creates no debt", async () => {
  const f = await fixture(),
    g = await fixture();
  const pid = await customer(f, { safetyStatus: "Fraud" });
  await f.post(`/customers/${pid}/safety`, {
    status: "Fraud",
    reason: "Test restriction",
  });
  const body = {
    stateCode: "23",
    source: "Device contacts",
    rows: [
      { name: "Changed blocked name", phone: "+91 9876500001" },
      {
        name: "Imported",
        phone: "+91 9876500011",
        alternatePhone: "9876500012",
      },
      { name: "Duplicate", phone: "9876500012" },
    ],
  };
  const quote = await read(f.actor, (u) =>
    postRoute(u, "/customers/import/quote", body),
  );
  assert.equal(quote.created, 1);
  assert.equal(quote.skipped, 2);
  const payload = { ...body, importToken: quote.importToken },
    key = randomUUID();
  const one = await f.post("/customers/import", payload, key),
    replay = await f.post("/customers/import", payload, key);
  assert.deepEqual(one, replay);
  assert.equal(one.created, 1);
  assert.equal((await f.post("/customers/import", payload)).created, 0);
  const old = await f.get(`/customers/${pid}`);
  assert.equal((old.party ?? old).name, "Customer");
  assert.equal((old.party ?? old).safetyStatus, "Fraud");
  assert.equal((await f.get("/lenden/accounts")).totalItems, 0);
  const other = await read(g.actor, (u) =>
    postRoute(u, "/customers/import/quote", body),
  );
  assert.equal(other.created, 2);
  await read(f.actor, async (u) => {
    u.actor.isOwner = false;
    u.actor.permissions = ["customers.view"];
    await assert.rejects(
      () => postRoute(u, "/customers/import/quote", body),
      /role/,
    );
  });
  await assert.rejects(
    () =>
      f.post("/customers/import", {
        ...payload,
        rows: [{ name: "Tampered", phone: "9876500015" }],
      }),
    /Review/,
  );
});
test("simultaneous contact imports cannot create two accounts for the same phone", async () => {
  const f = await fixture(),
    body = {
      stateCode: "23",
      rows: [{ name: "Concurrent", phone: "9876500077" }],
    };
  const q = await read(f.actor, (u) =>
    postRoute(u, "/customers/import/quote", body),
  );
  const results = await Promise.all([
    f.post("/customers/import", { ...body, importToken: q.importToken }),
    f.post("/customers/import", { ...body, importToken: q.importToken }),
  ]);
  assert.equal(
    results.reduce((sum, r) => sum + r.created, 0),
    1,
  );
});
test("alternate billing recipient changes invoice identity without moving account debt", async () => {
  const f = await fixture(),
    pid = await customer(f),
    stock = await quick(f);
  const recipient = {
    name: "Family recipient",
    businessName: "Recipient business",
    phone: "9876500088",
    address: "Other market",
    stateCode: "23",
    gstin: "23ABCDE1234F1Z5",
  };
  const profile = await f.post(`/customers/${pid}/billing-profiles`, {
    billingDetails: recipient,
  });
  assert.equal(profile.profiles.length, 1);
  assert.equal(
    (
      await f.post(`/customers/${pid}/billing-profiles`, {
        billingDetails: recipient,
      })
    ).profiles.length,
    1,
  );
  const bill = await sell(f, pid, stock.product.id, {
    billingDetails: recipient,
    payments: [{ method: 1, amount: "18" }],
  });
  assert.equal(bill.customerId, pid);
  assert.equal(bill.customerSnapshot.name, "Customer");
  assert.equal(bill.billToSnapshot.businessName, "Recipient business");
  assert.equal(bill.outstanding, "100.00");
  const accounts = await f.get("/lenden/accounts");
  assert.equal(accounts.totalItems, 1);
  await f.post(`/customers/${pid}/billing-profiles`, {
    billingDetails: { ...recipient, name: "Another recipient" },
  });
  assert.equal(
    (await f.get(`/sales/${bill.id}`)).billToSnapshot.name,
    "Family recipient",
  );
  await assert.rejects(
    () =>
      sell(f, pid, stock.product.id, {
        billingDetails: { ...recipient, stateCode: "27" },
      }),
    /GSTIN/,
  );
  await f.post(`/customers/${pid}/safety`, {
    status: "Fraud",
    reason: "Test restriction",
  });
  await assert.rejects(
    () => sell(f, pid, stock.product.id, { billingDetails: recipient }),
    /flag|blocked|restricted/i,
  );
});

test("owner workbook setup resumes without duplicate links and never changes financial revisions", async () => {
  const {prepareWorkbook,finalizeWorkbook}=await import('../../src/workbook-connection.js');
  const f=await fixture(), before=await db().doc(`shops/${f.actor.shopId}`).get();
  const previous=process.env.INVORA_GOOGLE_WEB_CLIENT_ID;
  process.env.INVORA_GOOGLE_WEB_CLIENT_ID='123456789-testclient.apps.googleusercontent.com';
  try {
    const email=f.actor.email, requestId=randomUUID();
    const setup=await prepareWorkbook(f.actor,email,{requestId});
    assert.equal(setup.workbookName,'Test Mobile Shop_Shop');
    assert.equal((await prepareWorkbook(f.actor,email,{requestId})).provisionId,setup.provisionId);
    await assert.rejects(()=>prepareWorkbook(f.actor,email,{requestId:randomUUID()}),/another device/);
    await assert.rejects(()=>prepareWorkbook({...f.actor,isOwner:false},email,{requestId}),/Only the shop owner/);
    const fileId='workbook_'+randomUUID().replaceAll('-','');
    const file={name:setup.workbookName,mimeType:'application/vnd.google-apps.spreadsheet',owners:[{emailAddress:email}],properties:{invoraShopId:f.actor.shopId,invoraProvisionId:setup.provisionId},capabilities:{canEdit:true}};
    await assert.rejects(()=>finalizeWorkbook(f.actor,email,{requestId,spreadsheetId:fileId},async()=>{throw {response:{status:403}};}),/not confirmed/);
    assert(!(await db().doc(`shops/${f.actor.shopId}/integrations/sheets`).get()).exists);
    const link=await finalizeWorkbook(f.actor,email,{requestId,spreadsheetId:fileId},async()=>file);
    assert.equal(link.linked,true);
    assert.equal((await finalizeWorkbook(f.actor,email,{requestId,spreadsheetId:fileId},async()=>file)).spreadsheetId,fileId);
    assert.equal((await prepareWorkbook(f.actor,email,{requestId})).spreadsheetId,fileId);
    assert.equal((await db().doc(`shops/${f.actor.shopId}`).get()).get('revision'),before.get('revision'));
    const status=await f.get('/sync/status');assert.equal(status.workbookOwnerEmail,email);assert(status.workbookUrl.includes(fileId));
    const outbox=await db().collection(`shops/${f.actor.shopId}/outbox`).where('paths','array-contains','integrations/sheets').get();assert.equal(outbox.size,1);
    assert(!JSON.stringify(outbox.docs.map(d=>d.data())).includes('access_token'));
    const other=await fixture(), otherId=randomUUID(), otherSetup=await prepareWorkbook(other.actor,other.actor.email,{requestId:otherId});
    await assert.rejects(()=>finalizeWorkbook(other.actor,other.actor.email,{requestId:otherId,spreadsheetId:fileId},async()=>({...file,owners:[{emailAddress:other.actor.email}],properties:{invoraShopId:other.actor.shopId,invoraProvisionId:otherSetup.provisionId}})),/belongs to another shop/);
    assert(!(await db().doc(`shops/${other.actor.shopId}/integrations/sheets`).get()).exists);
  } finally {if(previous===undefined)delete process.env.INVORA_GOOGLE_WEB_CLIENT_ID;else process.env.INVORA_GOOGLE_WEB_CLIENT_ID=previous;}
});
test("workbook setup fails visibly without a configured Google client and expired leases reuse the same file marker",async()=>{
  const {prepareWorkbook,finalizeWorkbook}=await import('../../src/workbook-connection.js');
  const f=await fixture(),email=f.actor.email,requestId=randomUUID(),previous=process.env.INVORA_GOOGLE_WEB_CLIENT_ID;
  try {
    process.env.INVORA_GOOGLE_WEB_CLIENT_ID='';
    assert.equal((await prepareWorkbook(f.actor,email,{requestId})).configured,false);
    assert(!(await db().doc(`shops/${f.actor.shopId}/integrations/workbookSetup`).get()).exists);
    process.env.INVORA_GOOGLE_WEB_CLIENT_ID='123456789-testclient.apps.googleusercontent.com';
    const first=await prepareWorkbook(f.actor,email,{requestId});
    await db().doc(`shops/${f.actor.shopId}/integrations/workbookSetup`).update({expiresAtMs:Date.now()-1});
    await assert.rejects(()=>finalizeWorkbook(f.actor,email,{requestId,spreadsheetId:'valid_workbook_identifier_123'},async()=>{throw new Error('must not call Google');}),/expired/);
    const resumed=await prepareWorkbook(f.actor,email,{requestId:randomUUID()});assert.equal(resumed.provisionId,first.provisionId);
    await db().doc(`shops/${f.actor.shopId}/members/${f.actor.id}`).update({isActive:false});
    await assert.rejects(()=>prepareWorkbook(f.actor,email,{requestId:resumed.requestId}),/Owner access/);
  } finally {if(previous===undefined)delete process.env.INVORA_GOOGLE_WEB_CLIENT_ID;else process.env.INVORA_GOOGLE_WEB_CLIENT_ID=previous;}
});

test('HTTP DD/MM ledger input is stored as ISO and equivalent retry cannot double-post',async()=>{
 const f=await fixture(),party=await customer(f);
 await getAuth().createUser({uid:f.actor.id,email:f.actor.email,emailVerified:true});
 const custom=await getAuth().createCustomToken(f.actor.id);
 const login=await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=fake`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({token:custom,returnSecureToken:true})});
 const token=((await login.json()) as Row).idToken,server=app.listen(0),key=randomUUID();
 try{
   const base=`http://127.0.0.1:${(server.address() as any).port}/api/v1`;
   const post=(businessDate:string)=>fetch(`${base}/lenden/entries`,{method:'POST',headers:{Authorization:`Bearer ${token}`,'Content-Type':'application/json','Idempotency-Key':key},body:JSON.stringify({branchId:'main',customerId:party,direction:'Out',amount:'100',method:1,businessDate,note:'Date regression'})});
   const first=await post('04/03/2024');assert.equal(first.status,200,await first.clone().text());
   const second=await post('2024-03-04');assert.equal(second.status,200);
   const ledger=await db().collection(`shops/${f.actor.shopId}/ledger`).where('partyId','==',party).get();assert.equal(ledger.size,1);assert.equal(ledger.docs[0].get('businessDate'),'2024-03-04');
   const filtered=await fetch(`${base}/lenden/accounts?originalFrom=01%2F03%2F2024&originalTo=31%2F03%2F2024`,{headers:{Authorization:`Bearer ${token}`}});assert.equal(filtered.status,200);assert.equal(((await filtered.json()) as Row).totalItems,1);
 }finally{await new Promise<void>(resolve=>server.close(()=>resolve()));}
});

async function billingStaff(f: Awaited<ReturnType<typeof fixture>>, extra: string[] = []) {
  const uid = `billing-${randomUUID()}`;
  const permissions = ['sales.view', 'sales.create', 'customers.view', 'customers.manage', 'customers.credit.view', 'inventory.view', 'payments.create', ...extra];
  const member = db().doc(`shops/${f.actor.shopId}/members/${uid}`);
  const owner = (await db().doc(`shops/${f.actor.shopId}/members/${f.actor.id}`).get()).data()!;
  await member.set({...owner, id: uid, displayName: 'Billing staff', isOwner: false, permissions});
  const actor = {...f.actor, id: uid, isOwner: false, permissions};
  return {member, actor, post: async (path: string, body: Row) => {
    if (path === '/sales') {
      const q = await read(actor, u => postRoute(u, '/sales/quote', body));
      body = {...body, quoteToken: q.quoteToken};
    }
    return command(actor, randomUUID(), path, body, u => postRoute(u, path, body));
  }};
}

test('billing staff can create customers and collect checkout money, but cannot collect existing LenDen through either route or spoof checkout scope', async () => {
  const f = await fixture(), existing = await customer(f), added = await quick(f);
  await f.post('/lenden/entries', {branchId:'main',customerId:existing,direction:'Out',amount:'500',businessDate:'2026-11-01'});
  const staff = await billingStaff(f);
  const created = await staff.post('/customers', {name:'New billing customer',phone:'9876500002',stateCode:'23'});
  const bill = async (customerId: string, extra: Row) => {
    const draft = await staff.post('/sales', {branchId:'main',customerId,businessDate:'2026-11-28',supplyStateCode:'23',items:[{productVariantId:added.product.id,quantity:1,unitPrice:'118',taxInclusive:true}], ...extra});
    await staff.post(`/sales/${draft.id}/complete`, {});
    return f.get(`/sales/${draft.id}`);
  };
  const sale = await bill(created, {payments:[{method:1,amount:'100'}]});
  assert.equal(sale.outstanding,'18.00');
  assert.equal((await f.get(`/customers/${created}`)).balance,'18.00');
  const financed = await bill(existing, {finance:{provider:'BAJAJ',customerDownPayment:'38'},payments:[{method:2,amount:'20'}]});
  assert.equal(financed.outstanding,'18.00');
  assert.equal((await f.get(`/customers/${existing}`)).balance,'518.00');
  const origins = (await f.get('/lenden/accounts')).items.find((r:Row)=>r.id===existing).origins;
  assert.equal(origins.find((r:Row)=>r.sourceId===financed.id).remaining,'18.00');
  const beforePayments = (await db().collection(`shops/${f.actor.shopId}/payments`).get()).size;
  const beforeLedger = (await db().collection(`shops/${f.actor.shopId}/ledger`).get()).size;
  for (const extras of [{}, {sourceId:sale.id,invoiceId:sale.id,scope:'Checkout',allocations:[{invoiceId:sale.id,amount:'5'}]}, {businessDate:'2026-11-28',autoAllocate:true}]) {
    await assert.rejects(()=>staff.post('/payments', {branchId:'main',partyId:created,amount:'5',method:1,businessDate:'2026-11-28',...extras}), /role/);
  }
  await assert.rejects(()=>staff.post('/lenden/entries',{branchId:'main',customerId:created,direction:'In',amount:'5',method:1,businessDate:'2026-11-28'}),/role/);
  assert.equal((await db().collection(`shops/${f.actor.shopId}/payments`).get()).size,beforePayments);
  assert.equal((await db().collection(`shops/${f.actor.shopId}/ledger`).get()).size,beforeLedger);
  assert.equal((await f.get(`/customers/${created}`)).balance,'18.00');
  await f.post('/payments',{branchId:'main',partyId:created,amount:'18',method:1,businessDate:'2026-11-28'});
  assert.equal((await f.get(`/customers/${created}`)).balance,'0.00');
});

test('existing collections remain owner-only even with legacy staff grants or stale claims', async () => {
  const f=await fixture(), pid=await customer(f), staff=await billingStaff(f,['payments.reverse']);
  await f.post('/lenden/entries',{branchId:'main',customerId:pid,direction:'Out',amount:'500',method:1,businessDate:'2026-11-01'});
  const payment=(await db().collection(`shops/${f.actor.shopId}/payments`).get()).docs[0];
  await assert.rejects(()=>staff.post(`/payments/${payment.id}/reverse`,{reason:'Attempt to reduce prior debt'}),/role/);
  const receipt={branchId:'main',partyId:pid,amount:'100',method:1,businessDate:'2026-11-28'};
  await staff.member.update({permissions:[...staff.actor.permissions,'lenden.collect']});
  await assert.rejects(()=>staff.post('/payments',receipt),/role/);
  assert.equal((await f.get(`/customers/${pid}`)).balance,'500.00');
  await staff.member.update({permissions:staff.actor.permissions});
  staff.actor.permissions.push('lenden.collect'); // Simulate an old token/client view after revocation.
  await assert.rejects(()=>staff.post('/payments',receipt),/role/);
  assert.equal((await f.get(`/customers/${pid}`)).balance,'500.00');
});

test('staff collection request is review-only, tenant isolated, idempotent and cannot be approved into a payment', async () => {
  const f=await fixture(), other=await fixture(), pid=await customer(f), staff=await billingStaff(f);
  const body={branchId:'main',customerId:pid,amount:'500',businessDate:'2026-12-08',note:'Customer offered repayment',requesterName:'Forged owner',operation:'PayoutReversal'};
  const key=randomUUID();
  const send=()=>command(staff.actor,key,'/lenden/collection-requests',body,u=>postRoute(u,'/lenden/collection-requests',body));
  const first=await send(), retry=await send();
  assert.equal(first.id,retry.id); assert.equal(first.moneyPosted,false);
  const row=await f.get(`/approvals/${first.id}`);
  assert.equal(row.requesterName,'Billing staff');assert.equal(row.customerName,'Customer');assert.equal(row.amount,'500.00');assert.equal(row.operation,'Receive money');
  assert.equal((await f.get('/approvals/status')).collectionAttempts,1);
  assert.equal((await db().collection(`shops/${f.actor.shopId}/payments`).get()).size,0);
  assert.equal((await db().collection(`shops/${f.actor.shopId}/ledger`).get()).size,0);
  await assert.rejects(()=>other.get(`/approvals/${first.id}`),/not found/);
  await assert.rejects(()=>staff.post(`/approvals/${first.id}/acknowledge`,{expectedRevision:row.revision,note:'Self review'}),/owner/);
  await assert.rejects(()=>f.post(`/approvals/${first.id}/approve`,{expectedRevision:row.revision,note:'Must not collect'}),/acknowledged/);
  await f.post(`/approvals/${first.id}/acknowledge`,{expectedRevision:row.revision,note:'I will collect personally'});
  assert.equal((await f.get(`/approvals/${first.id}`)).status,'Reviewed');
  assert.equal((await f.get('/approvals/status')).pending,0);
  assert.equal((await db().collection(`shops/${f.actor.shopId}/payments`).get()).size,0);
  assert(!((await staff.member.get()).get('permissions') as string[]).includes('lenden.collect'));
  const badCustomer=await customer(other);
  await assert.rejects(()=>staff.post('/lenden/collection-requests',{...body,customerId:badCustomer}),/not found/);
});

test('HTTP denied collection durably notifies owner exactly once per retry while money remains rolled back', async () => {
  const f=await fixture(),pid=await customer(f),staff=await billingStaff(f);
  await staff.member.update({displayName:'Rahul'});
  await db().doc(`profiles/${staff.actor.id}`).set({shopId:f.actor.shopId});
  await getAuth().createUser({uid:staff.actor.id,email:`${staff.actor.id}@example.test`,emailVerified:true});
  const custom=await getAuth().createCustomToken(staff.actor.id);
  const signed=await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=fake`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({token:custom,returnSecureToken:true})});
  const token=((await signed.json()) as Row).idToken, server=app.listen(0);
  try {
    const key=randomUUID(),base=`http://127.0.0.1:${(server.address() as any).port}/api/v1`;
    const body={branchId:'main',partyId:pid,amount:'500',method:1,businessDate:'2026-12-08'};
    let reviewId='';
    for(let i=0;i<2;i++) {
      const response=await fetch(`${base}/payments`,{method:'POST',headers:{Authorization:`Bearer ${token}`,'Content-Type':'application/json','Idempotency-Key':key},body:JSON.stringify(body)});
      assert.equal(response.status,403);const result=await response.json() as Row;
      assert.equal(result.ownerNotified,true);assert(result.ownerReviewId);
      if(reviewId) assert.equal(result.ownerReviewId,reviewId);else reviewId=result.ownerReviewId;
    }
    const rows=(await f.get('/approvals')).items;
    assert.equal(rows.length,1);assert.equal(rows[0].requesterName,'Rahul');assert.equal(rows[0].amount,'500.00');assert.equal(rows[0].attemptSource,'Blocked API');
    assert.equal((await db().collection(`shops/${f.actor.shopId}/payments`).get()).size,0);
    assert.equal((await db().collection(`shops/${f.actor.shopId}/ledger`).get()).size,0);
    const notices=(await f.get('/owner-alerts')).items;
    assert(notices.some((r:Row)=>r.detail.includes('Rahul')&&r.detail.includes('500.00')&&r.detail.includes('Customer')));
    const snap=await snapshot(f.actor.shopId);assert.equal(snap.collections.approvals.length,1);
  } finally { await new Promise<void>((resolve,reject)=>server.close(e=>e?reject(e):resolve())); }
});

async function allocationFixture() {
 const f=await fixture(),pid=await customer(f);
 await f.post('/lenden/existing-dues',{branchId:'main',customerId:pid,amount:'1000',businessDate:'2024-01-01',note:'Old account'});
 await f.post('/lenden/existing-dues',{branchId:'main',customerId:pid,amount:'1000',businessDate:'2025-06-06',note:'New account'});
 const dues=(await f.get(`/customers/${pid}/open-dues`,{branchId:'main'})).items;
 return {...f,pid,dues,receipt:{branchId:'main',partyId:pid,amount:'1000',method:1,businessDate:'2026-12-08',autoAllocate:false,allocations:dues.map((e:Row)=>({entryId:e.id,amount:'500',expectedRemaining:e.remaining}))}};
}
test('split receipt posts one payment, distinct source allocations, mirror data and reversible balance',async()=>{
 const f=await allocationFixture(),key=randomUUID();
 const paid=await f.post('/payments',f.receipt,key);
 const again=await f.post('/payments',f.receipt,key);assert.equal(again.id,paid.id);
 assert.equal(paid.amount,'1000.00');assert.equal(paid.allocations.length,2);
 let dues=(await f.get(`/customers/${f.pid}/open-dues`,{branchId:'main'})).items;
 assert.deepEqual(dues.map((e:Row)=>e.remaining),['500.00','500.00']);
 const account=(await f.get('/lenden/accounts')).items[0];assert.equal(account.netBalance,'1000.00');
 const snap=await snapshot(f.actor.shopId);assert.equal(snap.collections.payments.length,1);
 assert.equal(snap.collections.ledger.filter((e:Row)=>e.sourceId===paid.id).length,2);
 assert.deepEqual(snap.collections.payments[0].allocations,paid.allocations);
 const report=await read(f.actor,u=>exportRows(u,'/lenden/accounts',{branchId:'main'}));
 assert(report.length>0);
 await f.post(`/payments/${paid.id}/reverse`,{reason:'Wrong receipt'});
 dues=(await f.get(`/customers/${f.pid}/open-dues`,{branchId:'main'})).items;
 assert.deepEqual(dues.map((e:Row)=>e.remaining),['1000.00','1000.00']);
});
test('stale and foreign allocations fail atomically with no payment or balance changes',async()=>{
 const f=await allocationFixture(),other=await customer(f,{name:'Other',phone:'9876500009'});
 for(const body of [
   {...f.receipt,partyId:other},
   {...f.receipt,amount:'999'},
   {...f.receipt,allocations:[{entryId:f.dues[0].id,amount:'1000',expectedRemaining:'999'}]},
   {...f.receipt,allocations:[{entryId:f.dues[0].id,amount:'500'},{entryId:f.dues[0].id,amount:'500'}]},
 ]) await assert.rejects(()=>f.post('/payments',body));
 assert.equal((await db().collection(`shops/${f.actor.shopId}/payments`).get()).size,0);
 assert.equal((await f.get('/lenden/accounts')).items[0].netBalance,'2000.00');
});
test('concurrent splits with stale balance snapshots cannot overcollect selected dues',async()=>{
 const f=await allocationFixture();
 const body={...f.receipt,amount:'1500',allocations:f.dues.map((e:Row)=>({entryId:e.id,amount:'750',expectedRemaining:e.remaining}))};
 const results=await Promise.allSettled([f.post('/payments',body),f.post('/payments',body)]);
 assert.equal(results.filter(r=>r.status==='fulfilled').length,1);
 assert.equal((await f.get('/lenden/accounts')).items[0].netBalance,'500.00');
 assert.equal((await db().collection(`shops/${f.actor.shopId}/payments`).get()).size,1);
});
test('alternate LenDen receipt route honors selected dues including a backdated collection',async()=>{
 const f=await allocationFixture();
 await f.post('/lenden/entries',{...f.receipt,customerId:f.pid,direction:'In',businessDate:'2023-01-01'});
 const dues=(await f.get(`/customers/${f.pid}/open-dues`,{branchId:'main'})).items;
 assert.deepEqual(dues.map((e:Row)=>e.remaining),['500.00','500.00']);
 assert.equal((await f.get('/lenden/accounts')).items[0].netBalance,'1000.00');
});

test('allocating a receipt to an invoice settles that invoice and keeps older register dues intact',async()=>{
 const f=await allocationFixture(),item=await quick(f),bill=await sell(f,f.pid,item.product.id);
 const entries=(await f.get(`/customers/${f.pid}/open-dues`,{branchId:'main'})).items;
 const due=entries.find((e:Row)=>e.sourceId===bill.id);assert(due);
 await f.post('/payments',{...f.receipt,amount:'118',allocations:[{entryId:due.id,amount:'118',expectedRemaining:due.remaining}]});
 assert.equal((await f.get(`/sales/${bill.id}`)).outstanding,'0.00');
 assert.deepEqual((await f.get(`/customers/${f.pid}/open-dues`,{branchId:'main'})).items.map((e:Row)=>e.remaining),['1000.00','1000.00']);
});

async function correctionBody(f:Awaited<ReturnType<typeof allocationFixture>>,entryId:string,extra:Row={}) {
 const detail=await f.get(`/lenden/entries/${entryId}/corrections`);
 return {businessDate:'2023-12-31',amount:'1200',note:'Correct register description',reason:'Original register date and amount were entered incorrectly',expectedRevision:detail.entry.revision,expectedAccountRevision:detail.accountRevision,...extra};
}
test('owner corrects original due date, amount and note with retained snapshots, idempotency and aligned balances',async()=>{
 const f=await allocationFixture(),entry=f.dues[0],path=`/lenden/entries/${entry.id}/corrections`,body=await correctionBody(f,entry.id),key=randomUUID();
 const changed=await f.post(path,body,key);assert.equal((await f.post(path,body,key)).correctionId,changed.correctionId);
 const detail=await f.get(path);assert.equal(detail.entry.businessDate,'2023-12-31');assert.equal(detail.entry.debit,'1200.00');assert.equal(detail.accountBalance,'2200.00');
 assert.equal(detail.history.length,1);assert.equal(detail.history[0].before.businessDate,'2024-01-01');assert.equal(detail.history[0].before.debit,'1000.00');assert.equal(detail.history[0].reason,body.reason);assert.equal(detail.history[0].actorId,f.actor.id);
 const origin=(await f.get(`/customers/${f.pid}/open-dues`,{branchId:'main'})).items[0];assert.equal(origin.businessDate,'2023-12-31');assert.equal(origin.remaining,'1200.00');
 const exported=await read(f.actor,u=>exportRows(u,'/lenden/accounts',{branchId:'main',originalFrom:'2023-01-01',originalTo:'2023-12-31'}));assert.equal(exported[0].netBalance,'1200.00');
 const snap=await snapshot(f.actor.shopId);assert.equal(snap.collections.corrections.length,1);assert.equal(snap.collections.corrections[0].before.debit,'1000.00');
 await assert.rejects(()=>f.post(path,body),/changed/);
});
test('owner correction rejects missing reasons, already-applied underpayment and stale concurrent receipts',async()=>{
 const f=await allocationFixture(),id=f.dues[0].id,path=`/lenden/entries/${id}/corrections`,stale=await correctionBody(f,id);
 await assert.rejects(()=>f.post(path,{...stale,reason:''}),/required text/);
 await f.post('/payments',{...f.receipt,amount:'500',allocations:[{entryId:id,amount:'500',expectedRemaining:'1000'}]});
 await assert.rejects(()=>f.post(path,stale),/changed/);
 const current=await correctionBody(f,id,{amount:'499'});await assert.rejects(()=>f.post(path,current),/lower than payments/);
 await f.post(path,{...current,amount:'800'});
 assert.equal((await f.get(`/customers/${f.pid}/open-dues`,{branchId:'main'})).items.find((e:Row)=>e.id===id).remaining,'300.00');
 const paid=(await f.get('/payments')).items[0];assert.equal(paid.amount,'500.00');assert.equal(paid.allocations[0].amount,'500.00');
});
test('correcting cash given aligns the payment record and preserves its original payment snapshot',async()=>{
 const f=await allocationFixture();
 const given=await f.post('/lenden/entries',{customerId:f.pid,branchId:'main',direction:'Out',amount:'300',method:1,businessDate:'2026-01-01',note:'Cash given'});
 await f.post(`/lenden/entries/${given.id}/corrections`,await correctionBody(f,given.id,{amount:'400'}));
 const p=(await f.get('/payments')).items.find((e:Row)=>e.refund===true);assert.equal(p.amount,'400.00');assert.equal(p.businessDate,'2023-12-31');
 const detail=await f.get(`/lenden/entries/${given.id}/corrections`);assert.equal(detail.history[0].paymentBefore.amount,'300.00');
});
test('staff and another shop cannot correct a due; posted invoice entries are protected',async()=>{
 const f=await allocationFixture(),path=`/lenden/entries/${f.dues[0].id}/corrections`,body=await correctionBody(f,f.dues[0].id);
 const uid=randomUUID(),member={id:uid,displayName:'Staff',email:`${uid}@test.example`,isOwner:false,isActive:true,branchIds:['main'],permissions:['ledger.adjust','payments.create','lenden.collect','customers.credit.view']};
 await db().doc(`shops/${f.actor.shopId}/members/${uid}`).set(member);
 const staff={...member,shopId:f.actor.shopId};
 await assert.rejects(()=>command(staff,randomUUID(),path,body,u=>postRoute(u,path,body)),/Only the owner/);
 await assert.rejects(()=>read(staff,u=>getRoute(u,path,{})),/Only the owner/);
 const other=await fixture();await assert.rejects(()=>other.post(path,body),/not found/);
 const item=await quick(f),bill=await sell(f,f.pid,item.product.id);
 const invoice=(await f.get(`/customers/${f.pid}/open-dues`,{branchId:'main'})).items.find((e:Row)=>e.sourceId===bill.id);
 await assert.rejects(()=>f.get(`/lenden/entries/${invoice.id}/corrections`),/Posted invoices/);
});

test('correcting an imported due retains historical receipts and source evidence while updating displayed original amount',async()=>{
 const f=await allocationFixture(),entryId=f.dues[0].id;
 await db().doc(`shops/${f.actor.shopId}/ledger/${entryId}`).update({sourceOriginalAmount:'1500.00',sourceReceivedAmount:'500.00',sourceReference:'REGISTER-1',sourceTransactions:[{date:'2023-01-01',action:'Receive',amount:'500'}]});
 await f.post(`/lenden/entries/${entryId}/corrections`,await correctionBody(f,entryId,{amount:'1200'}));
 const detail=await f.get(`/lenden/entries/${entryId}/corrections`);
 assert.equal(detail.entry.sourceOriginalAmount,'1700.00');assert.equal(detail.entry.sourceReceivedAmount,'500.00');
 assert.equal(detail.history[0].before.sourceOriginalAmount,'1500.00');assert.equal(detail.history[0].before.sourceTransactions[0].amount,'500');
 const rows=collectionRows((await f.get('/lenden/accounts')).items);
 assert.equal(rows.find((r:Row)=>r.originalDate==='2023-12-31')?.originalAmount,'1700.00');
});

async function staffHttpFixture() {
 const f=await fixture();
 await getAuth().createUser({uid:f.actor.id,email:f.actor.email,emailVerified:true});
 const authHost=`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1`;
 const custom=await getAuth().createCustomToken(f.actor.id);
 const ownerToken=((await (await fetch(`${authHost}/accounts:signInWithCustomToken?key=fake`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({token:custom,returnSecureToken:true})})).json()) as Row).idToken;
 const server=app.listen(0),base=`http://127.0.0.1:${(server.address() as any).port}/api/v1`;
 const request=(path:string,body?:Row,token:string|undefined=ownerToken)=>fetch(`${base}${path}`,{method:body?'POST':'GET',headers:{'Content-Type':'application/json',...(body?{'Idempotency-Key':body.requestKey??randomUUID()}:{}),...(token?{Authorization:`Bearer ${token}`}:{})},...(body?{body:JSON.stringify(body)}:{})});
 const signIn=async(email:string,password:string)=>{
   const response=await fetch(`${authHost}/accounts:signInWithPassword?key=fake`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email,password,returnSecureToken:true})});return {status:response.status,...await response.json() as Row};
 };
 return {...f,request,signIn,close:()=>new Promise<void>(resolve=>server.close(()=>resolve()))};
}
test("posted invoices print as A4 or 80 mm through the authenticated invoice route", async () => {
  const f = await staffHttpFixture();
  try {
    const added = await quick(f);
    const customerId = await customer(f);
    const bill = await sell(f, customerId, added.product.id);
    const path = `/invoices/${bill.id}/pdf`;
    const a4 = await f.request(path);
    const roll = await f.request(`${path}?paper=80mm`);
    assert.equal(a4.status, 200, a4.ok ? undefined : await a4.text());
    assert.equal(roll.status, 200, roll.ok ? undefined : await roll.text());
    assert.match(roll.headers.get("content-type") ?? "", /application\/pdf/);
    assert.match(Buffer.from(await roll.arrayBuffer()).toString("latin1"), /\/MediaBox \[0 0 226\.77/);
    assert.notEqual((await f.request(`${path}?paper=80mm`, undefined, "")).status, 200);
  } finally {
    await f.close();
  }
});
test('staff mobile/password sign-in, verification, forced change and owner reset work without storing credentials',async()=>{
 const f=await staffHttpFixture();
 const email=`staff-login-${randomUUID()}@example.test`,phone='+918777777701',initial='Temporary-Password-123',chosen='Private-Password-456',reset='Owner-Temporary-789';
 try {
  let r=await f.request('/staff/create',{requestKey:randomUUID(),login:email,phone,password:initial,displayName:'Rahul',permissions:['customers.view','payments.create','sales.create'],branchIds:['main']});assert.equal(r.status,200,await r.clone().text());const uid=((await r.json()) as Row).id;
  r=await f.request('/auth/staff-phone-login',{phone,password:'Wrong-Password-123',apiKey:'fake'},'');assert.equal(r.status,401);assert(!JSON.stringify(await r.json()).includes(email));
  r=await f.request('/auth/staff-phone-login',{phone:'8777777701',password:initial,apiKey:'fake'},'');assert.equal(r.status,200);assert.equal(((await r.json()) as Row).email,email);
  let auth=await f.signIn(email,initial);assert.equal((await f.request('/me',undefined,auth.idToken)).status,403);
  await getAuth().updateUser(uid,{emailVerified:true});auth=await f.signIn(email,initial);
  r=await f.request('/me',undefined,auth.idToken);assert.equal(((await r.json()) as Row).requiresPasswordChange,true);
  assert.equal((await f.request('/customers',undefined,auth.idToken)).status,428);
  assert.equal((await f.request('/payments',{partyId:'fake',amount:'10'},auth.idToken)).status,428);
  r=await f.request('/auth/staff-change-password',{currentPassword:initial,newPassword:chosen,apiKey:'fake'},auth.idToken);assert.equal(r.status,200,await r.clone().text());
  auth=await f.signIn(email,chosen);assert.equal(auth.status,200);assert.equal(((await (await f.request('/me',undefined,auth.idToken)).json()) as Row).requiresPasswordChange,false);
  assert.equal((await f.request('/customers',undefined,auth.idToken)).status,200);
  assert.notEqual((await f.signIn(email,initial)).status,200);
  const key=randomUUID();r=await f.request(`/users/${uid}/password`,{password:reset,requestKey:key});assert.equal(r.status,200,await r.clone().text());
  assert([401,428].includes((await f.request('/customers',undefined,auth.idToken)).status));
  r=await f.request(`/users/${uid}/password`,{password:reset,requestKey:key});assert.equal(r.status,200);
  auth=await f.signIn(email,reset);assert.equal(auth.status,200);assert.equal(((await (await f.request('/me',undefined,auth.idToken)).json()) as Row).requiresPasswordChange,true);
  r=await f.request('/auth/staff-change-password',{currentPassword:reset,newPassword:chosen,apiKey:'fake'},auth.idToken);assert.equal(r.status,200);
  // A replay after the staff member changed their password never resets it again.
  assert.equal((await f.request(`/users/${uid}/password`,{password:reset,requestKey:key})).status,200);assert.equal((await f.signIn(email,chosen)).status,200);
  const snap=await snapshot(f.actor.shopId),journal=JSON.stringify(snap.collections);for(const secret of [initial,chosen,reset])assert(!journal.includes(secret));
  const operations=await db().collection(`shops/${f.actor.shopId}/credentialOperations`).get();for(const secret of [initial,chosen,reset])assert(!JSON.stringify(operations.docs.map(d=>d.data())).includes(secret));
 }finally{await f.close();}
});
test('staff phone conflicts, access updates, disabled accounts and cross-shop password reset stay isolated',async()=>{
 const f=await staffHttpFixture();
 try {
  const body={requestKey:randomUUID(),login:`staff-phone-${randomUUID()}@example.test`,phone:'+918777777702',password:'Temporary-Password-123',displayName:'Staff',permissions:['inventory.view'],branchIds:['main']};
  let r=await f.request('/staff/create',body);assert.equal(r.status,200);const uid=((await r.json()) as Row).id;
  const duplicate={...body,requestKey:randomUUID(),login:`duplicate-${randomUUID()}@example.test`};r=await f.request('/staff/create',duplicate);assert.equal(r.status,409);await assert.rejects(()=>getAuth().getUserByEmail(duplicate.login));
  const other=await staffHttpFixture();try{assert([403,404].includes((await other.request(`/users/${uid}/password`,{password:'Denied-Password-123',requestKey:randomUUID()})).status));}finally{await other.close();}
  const access={permissions:['inventory.view'],branchIds:['main'],isActive:true,phone:'+918777777703'};
  r=await f.request(`/users/${uid}/access`,access);assert.equal(r.status,200,await r.clone().text());
  assert.equal((await f.request('/auth/staff-phone-login',{phone:body.phone,password:body.password,apiKey:'fake'},'')).status,401);
  assert.equal((await f.request('/auth/staff-phone-login',{phone:access.phone,password:body.password,apiKey:'fake'},'')).status,200);
  await f.request(`/users/${uid}/access`,{...access,isActive:false});
  assert.equal((await f.request('/auth/staff-phone-login',{phone:access.phone,password:body.password,apiKey:'fake'},'')).status,401);
 }finally{await f.close();}
});

test('a temporary-password account cannot bypass setup using direct Firestore status/member reads',async()=>{
 const f=await fixture(),uid=`staff-rules-${randomUUID()}`;
 await db().doc(`shops/${f.actor.shopId}/members/${uid}`).set({isActive:true,isOwner:false,requiresPasswordChange:true});
 await db().doc(`shops/${f.actor.shopId}/publicStatus/sync`).set({state:'ready'});
 const client=rules.authenticatedContext(uid,{email_verified:true}).firestore();
 await assertFails(getDoc(doc(client,`shops/${f.actor.shopId}/publicStatus/sync`)));
 await assertFails(getDoc(doc(client,`shops/${f.actor.shopId}/members/${uid}`)));
 await db().doc(`shops/${f.actor.shopId}/members/${uid}`).update({requiresPasswordChange:false});
 await assertSucceeds(getDoc(doc(client,`shops/${f.actor.shopId}/publicStatus/sync`)));
});

test('staff can append new LenDen and invoice debt but cannot mutate existing accounts despite legacy permissions',async()=>{
 const f=await fixture(),pid=await customer(f),staff=await billingStaff(f,['lenden.create','lenden.collect','ledger.adjust','payments.reverse','sales.return']);
 await f.post('/lenden/entries',{branchId:'main',customerId:pid,direction:'Out',amount:'1000',method:1,businessDate:'2024-01-01',note:'Original due'});
 const original=(await f.get(`/customers/${pid}/ledger`)).items[0];
 await staff.post('/lenden/entries',{branchId:'main',customerId:pid,direction:'Out',amount:'200',method:1,businessDate:'2026-12-09',note:'New staff advance'});
 assert.equal((await f.get(`/customers/${pid}`)).balance,'1200.00');
 const allEntries=(await f.get(`/customers/${pid}/ledger`)).items;assert.equal(allEntries.find((e:Row)=>e.id===original.id).note,'Original due');
 const note=await f.post('/lenden/followups',{branchId:'main',customerId:pid,kind:'Note',note:'Owner conversation'});
 const requests:[string,Row][]=[
  ['/payments',{branchId:'main',partyId:pid,amount:'10',method:1,businessDate:'2026-12-09'}],
  ['/payments',{branchId:'main',partyId:pid,amount:'10',method:1,businessDate:'2026-12-09',refund:true}],
  ['/lenden/entries',{branchId:'main',customerId:pid,amount:'10',method:1,businessDate:'2026-12-09',direction:'In'}],
  [`/lenden/entries/${original.id}/note`,{note:'Attempted replacement',reason:'Staff reason',expectedRevision:original.revision}],
  [`/lenden/followups/${note.id}`,{note:'Attempted replacement',reason:'Staff reason',expectedRevision:1}],
  [`/customers/${pid}/safety`,{status:'Blocked',reason:'Staff reason'}],
  [`/customers/${pid}`,{name:'Changed',phone:'9876500001',stateCode:'23',notes:'Changed old note'}],
  ['/lenden/existing-dues',{branchId:'main',customerId:pid,amount:'10',businessDate:'2026-12-09'}],
 ];
 for(const [path,body] of requests)await assert.rejects(()=>staff.post(path,body),/owner|role/);
 const payments=(await db().collection(`shops/${f.actor.shopId}/payments`).get()).docs;
 await assert.rejects(()=>staff.post(`/payments/${payments[0].id}/reverse`,{reason:'Staff attempt'}),/owner|role/);
 assert.equal((await f.get(`/customers/${pid}`)).balance,'1200.00');
 assert.equal((await f.get(`/customers/${pid}/ledger`)).items.length,2);
});
test('owner can update an existing follow-up or entry note with reason, history and stale-edit protection',async()=>{
 const f=await fixture(),pid=await customer(f);
 await f.post('/lenden/existing-dues',{branchId:'main',customerId:pid,amount:'1000',businessDate:'2024-01-01',note:'Old entry wording'});
 const entry=(await f.get(`/customers/${pid}/ledger`)).items[0];
 await f.post(`/lenden/entries/${entry.id}/note`,{note:'Corrected entry wording',reason:'Fix register transcription',expectedRevision:entry.revision});
 let current=(await f.get(`/customers/${pid}/ledger`)).items[0];assert.equal(current.note,'Corrected entry wording');assert.equal(current.debit,'1000.00');assert.equal(current.businessDate,'2024-01-01');
 await assert.rejects(()=>f.post(`/lenden/entries/${entry.id}/note`,{note:'Stale text',reason:'Stale',expectedRevision:entry.revision}),/changed/);
 await assert.rejects(()=>f.post(`/lenden/entries/${entry.id}/note`,{note:'No reason',reason:'',expectedRevision:current.revision}),/required text/);
 const followup=await f.post('/lenden/followups',{branchId:'main',customerId:pid,kind:'Note',note:'Old conversation'});
 const row=(await f.get(`/customers/${pid}/followups`)).items.find((n:Row)=>n.id===followup.id);
 await f.post(`/lenden/followups/${row.id}`,{note:'Corrected conversation',reason:'Clarify what was agreed',expectedRevision:row.revision});
 const account=(await f.get('/lenden/accounts')).items[0];assert.equal(account.latestNote,'Corrected conversation');assert.equal(account.netBalance,'1000.00');
 const snap=await snapshot(f.actor.shopId),notes=snap.collections.corrections.filter((c:Row)=>c.kind==='LenDenNote');assert.equal(notes.length,2);assert.equal(notes.find((n:Row)=>n.entryId===entry.id).before.note,'Old entry wording');assert.equal(notes.find((n:Row)=>n.followupId===row.id).before.note,'Old conversation');
 const other=await fixture();await assert.rejects(()=>other.post(`/lenden/entries/${entry.id}/note`,{note:'Other shop',reason:'Invalid',expectedRevision:current.revision}),/not found/);
});
test('owner invoice-ledger note edits preserve the posted invoice; staff cannot add later invoice notes or return an invoice',async()=>{
 const f=await fixture(),pid=await customer(f),item=await quick(f),bill=await sell(f,pid,item.product.id,{note:'As issued note'});
 const before=(await db().doc(`shops/${f.actor.shopId}/sales/${bill.id}`).get()).data();
 const entry=(await f.get(`/customers/${pid}/ledger`)).items.find((e:Row)=>e.sourceId===bill.id);
 await f.post(`/lenden/entries/${entry.id}/note`,{note:'Updated collection register note',reason:'Customer clarified collection details',expectedRevision:entry.revision});
 assert.deepEqual((await db().doc(`shops/${f.actor.shopId}/sales/${bill.id}`).get()).data(),before);
 const staff=await billingStaff(f,['sales.return']);
 await assert.rejects(()=>staff.post(`/sales/${bill.id}/notes`,{note:'Later staff note'}),/owner/);
 await assert.rejects(()=>staff.post(`/sales/${bill.id}/returns`,{reason:'Attempted balance change',items:[]}),/owner/);
});

test('owner can correct a legacy imported entry without a revision field and subsequent stale edits are rejected',async()=>{
 const f=await fixture(),pid=await customer(f);
 await f.post('/lenden/existing-dues',{branchId:'main',customerId:pid,amount:'1000',businessDate:'2024-01-01',note:'Imported legacy note'});
 const entry=(await f.get(`/customers/${pid}/ledger`)).items[0];
 const account=(await db().collection(`shops/${f.actor.shopId}/accounts`).where('partyId','==',pid).get()).docs[0];
 await db().doc(`shops/${f.actor.shopId}/ledger/${entry.id}`).update({revision:FieldValue.delete()});
 await account.ref.update({revision:FieldValue.delete()});
 const route=`/lenden/entries/${entry.id}/corrections`,detail=await f.get(route);assert.equal(detail.accountRevision,0);
 await f.post(route,{expectedRevision:0,expectedAccountRevision:0,businessDate:'2023-12-31',amount:'1100',note:'Corrected legacy note',reason:'Checked the original register'});
 assert.equal((await f.get(`/customers/${pid}`)).balance,'1100.00');
 await assert.rejects(()=>f.post(`/lenden/entries/${entry.id}/note`,{expectedRevision:0,note:'Stale note',reason:'Old screen'}),/changed/);
});


test('explicit owner-enabled collector can receive; revocation is immediate; annotations do not grant financial edits',async()=>{
 const f=await fixture(),pid=await customer(f),staff=await billingStaff(f,['lenden.collect','payments.reverse']);
 await f.post('/lenden/existing-dues',{branchId:'main',customerId:pid,amount:'1000',businessDate:'2024-01-01'});
 await staff.post('/lenden/followups',{branchId:'main',customerId:pid,kind:'Promise',promiseDate:'2026-12-20',note:'Customer agreed to pay'});
 assert.equal((await f.get(`/customers/${pid}`)).balance,'1000.00');
 const body={branchId:'main',partyId:pid,amount:'100',method:1,businessDate:'2026-12-09'};
 await assert.rejects(()=>staff.post('/payments',body),/owner|role/);
 await db().doc(`profiles/${staff.actor.id}`).set({shopId:f.actor.shopId});
 await staff.member.update({lendenCollectionEnabled:true});
 const current=await context(staff.actor.id);
 const paid=await command(current,randomUUID(),'/payments',body,u=>postRoute(u,'/payments',body));assert(paid.id);
 assert.equal((await f.get(`/customers/${pid}`)).balance,'900.00');
 await staff.member.update({lendenCollectionEnabled:false});
 const revoked=await context(staff.actor.id);
 await assert.rejects(()=>command(revoked,randomUUID(),'/payments',body,u=>postRoute(u,'/payments',body)),/owner|role/);
 await assert.rejects(()=>command(current,randomUUID(),`/payments/${paid.id}/reverse`,{reason:'Staff correction'},u=>postRoute(u,`/payments/${paid.id}/reverse`,{reason:'Staff correction'})),/owner/);
});
test('team activity is owner-only, filtered by person, and captures actual before/after changes without secrets',async()=>{
 const f=await fixture(),pid=await customer(f),staff=await billingStaff(f);
 await f.post('/lenden/existing-dues',{branchId:'main',customerId:pid,amount:'1000',businessDate:'2024-01-01',note:'Original note'});
 const e=(await f.get(`/customers/${pid}/ledger`)).items[0];
 await f.post(`/lenden/entries/${e.id}/note`,{expectedRevision:e.revision,note:'Updated note',reason:'Owner verified'});
 const people=await f.get('/staff-activity');assert.equal(people.items[0].role,'Owner');assert(people.items.some((m:Row)=>m.id===staff.actor.id));
 const events=await f.get('/audit-logs',{actorId:f.actor.id,branchId:'main'});
 const change=events.items.flatMap((e:Row)=>e.changes??[]).find((r:Row)=>r.recordId===e.id&&r.changes.some((c:Row)=>c.before==='Original note'&&c.after==='Updated note'));
 assert(change);assert.equal(change.collection,'ledger');
 const alerts=(await f.get('/owner-alerts')).items;assert(alerts.some((a:Row)=>a.title==='LenDen note corrected'&&a.target==='customer'&&a.sourceId===pid&&a.before.note==='Original note'));
 await assert.rejects(()=>read(staff.actor,u=>getRoute(u,'/staff-activity',{})),/owner/);
 await assert.rejects(()=>read(staff.actor,u=>getRoute(u,'/audit-logs',{actorId:f.actor.id})),/owner/);
 const other=await fixture();assert.equal((await other.get('/audit-logs',{actorId:f.actor.id})).totalItems,0);
});


test('new branded-origin workbook fallback does not reserve or lock a pending setup',async()=>{
 const f=await fixture();const {prepareWorkbook}=await import('../../src/workbook-connection.js');
 await db().doc('platform/workbooks').set({googleWebClientId:'123-abc.apps.googleusercontent.com',googleAllowedOrigins:['https://smartplaza-12656.web.app']});
 const requestId=randomUUID();
 const fallback=await prepareWorkbook(f.actor,f.actor.login,{requestId,requestOrigin:'https://invora-shop.web.app'});
 assert.equal(fallback.pendingGoogleOrigin,true);assert.equal((await db().doc(`shops/${f.actor.shopId}/integrations/workbookSetup`).get()).exists,false);
 const ready=await prepareWorkbook(f.actor,f.actor.login,{requestId,requestOrigin:'https://smartplaza-12656.web.app'});
 assert.equal(ready.configured,true);
});


test('staff and owner can add a date-only promise without changing balances or earlier notes',async()=>{
 const f=await fixture(),pid=await customer(f),staff=await billingStaff(f);
 await f.post('/lenden/existing-dues',{branchId:'main',customerId:pid,amount:'1000',businessDate:'2024-01-01'});
 await f.post('/lenden/followups',{branchId:'main',customerId:pid,kind:'Note',note:'Keep this earlier note'});
 const promise={branchId:'main',customerId:pid,kind:'Promise',promiseDate:'2026-12-20'};
 await staff.post('/lenden/followups',promise);
 await f.post('/lenden/followups',{...promise,promiseDate:'2026-12-21',note:'   '});
 const account=(await f.get('/lenden/accounts')).items.find((r:Row)=>r.id===pid);
 assert.equal(account.netBalance,'1000.00');assert.equal(account.latestNote,'Keep this earlier note');assert.equal(account.nextDueOrPromise,'2026-12-21');
 const notes=(await f.get(`/customers/${pid}/followups`)).items;assert.equal(notes.filter((n:Row)=>n.kind==='Promise'&&n.note==='').length,2);
 await assert.rejects(()=>staff.post('/lenden/followups',{...promise,promiseDate:''}),/date/);
 await assert.rejects(()=>staff.post('/lenden/followups',{...promise,kind:'Note',note:''}),/required text/);
});
