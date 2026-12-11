import {activityChange,activityTitle} from './activity.js';
import {verifiedLicenseOwner} from './license-access.js';
import {assertLicensed,licenseStatus} from './licensing-policy.js';
import {activeAccess} from './access-policy.js';
import {revisionReadCache, cacheableCollection} from './read-cache.js';
import { STATES } from "./gst.js";
import {
  getFirestore,
  FieldValue,
  type Transaction,
} from "firebase-admin/firestore";
import { check, hash, id, now, Problem, type Row } from "./core.js";

export const db = () => getFirestore();
export class UnitOfWork {
  private writes: { path: string; value: Row; merge: boolean }[] = [];
  private cache = new Map<string, Row | null>();
  private originals = new Map<string, Row | null>();
  private lists = new Map<string, Row[]>();
  readonly clock = now();
  readonly readMetrics = {queries: 0, documents: 0, cacheHits: 0, localHits: 0};
  constructor(
    readonly tx: Transaction,
    readonly shopId: string,
    readonly actor: Row,
    private readonly readRevision?: number,
  ) {}
  ref(path: string) {
    check(
      !path.startsWith("/") && !path.includes("..") && !path.includes("//"),
      "Invalid record path.",
    );
    return db().doc(`shops/${this.shopId}/${path}`);
  }
  async get(path: string, required = true): Promise<Row | null> {
    check(!this.actor.requiresPasswordChange,'Change your temporary password before opening shop records.',428);
    const pending = this.writes.findLast((w) => w.path === path);
    if (pending) return pending.value;
    if (!this.cache.has(path)) {
      const d = await this.tx.get(this.ref(path));
      this.cache.set(path, d.exists ? { ...d.data(), id: d.id } : null);
      if(!this.originals.has(path))this.originals.set(path,structuredClone(this.cache.get(path)!));
    }
    const value = this.cache.get(path)!;
    if (required) check(value, "This record was not found in your shop.", 404);
    return value;
  }
  async list(
    collection: string,
    field?: string,
    value?: string,
  ): Promise<Row[]> {
    check(!this.actor.requiresPasswordChange,'Change your temporary password before opening shop records.',428);
    const listKey = JSON.stringify([collection, field ?? null, value ?? null]);
    const remember = (rows: Row[]) => {
      this.lists.set(listKey, structuredClone(rows));
      for (const r of rows) {
        const path=`${collection}/${r.id}`;
        this.cache.set(path, r);
        if(!this.originals.has(path))this.originals.set(path,structuredClone(r));
      }
      return rows;
    };
    const local = this.lists.get(listKey);
    if (local) { this.readMetrics.localHits++; return remember(structuredClone(local)); }
    const sharedKey = this.readRevision !== undefined && cacheableCollection(collection)
      ? revisionReadCache.key(this.shopId, this.readRevision, collection, field, value) : undefined;
    const cached = sharedKey ? revisionReadCache.get(sharedKey) : undefined;
    if (cached) { this.readMetrics.cacheHits++; return remember(cached); }
    let query: any = db().collection(`shops/${this.shopId}/${collection}`);
    if (field) query = query.where(field, "==", value);
    this.readMetrics.queries++;
    const result = await this.tx.get(query.limit(10001));
    this.readMetrics.documents += result.size;
    check(
      result.size <= 10000,
      "This report is too large. Narrow the period or use a scheduled export.",
      413,
    );
    const rows: Row[] = result.docs.map((d: any) => ({
      ...d.data(),
      id: d.id,
    }));
    if (sharedKey) revisionReadCache.set(sharedKey, rows);
    return remember(rows);
  }
  put(path: string, value: Row, merge = false) {
    const clean = JSON.parse(JSON.stringify(value));
    const i = this.writes.findIndex((w) => w.path === path);
    if (i >= 0) this.writes.splice(i, 1);
    this.writes.push({ path, value: clean, merge });
  }
  create(collection: string, value: Row, recordId: string = id()): Row {
    const row: Row = {
      ...value,
      id: recordId,
      createdAtUtc: this.clock,
      recordedOrder: this.writes.length,
      actorId: this.actor.id,
      actorName: this.actor.displayName,
    };
    this.put(`${collection}/${recordId}`, row);
    return row;
  }
  allow(code: string) {
    const aliases: Record<string, string> = {
      "purchases.view": "purchase.view",
      "suppliers.view": "supplier.view",
      "suppliers.manage": "supplier.manage",
      "settings.manage": "business.settings",
      "transfers.manage": "inventory.transfer",
      "expenses.manage": "expenses.view",
    };
    code = aliases[code] ?? code;
    check(
      this.actor.isOwner || this.actor.permissions?.includes(code),
      "Your role does not allow this action.",
      403,
    );
  }
  activityEvidence():Row {
    const all=this.writes.map(w=>{
      const named={...w.value};
      const party=this.cache.get(`parties/${named.partyId??named.customerId}`);
      const product=this.cache.get(`products/${named.productVariantId}`);
      if(party)named._auditSubject=party.name;
      if(product)named._auditSubject=[product.name??product.description,named.imei1??named.serial].filter(Boolean).join(' · ');
      return activityChange(w.path,this.originals.get(w.path),named);
    }).filter((r):r is Row=>r!==null);
    const changes:Row[]=[];let bytes=0;
    for(const item of all) {
      const size=Buffer.byteLength(JSON.stringify(item));
      if(bytes+size>200000 || changes.length>=40)break;
      changes.push(item);bytes+=size;
    }
    return {changes,detailsLimited:changes.length<all.length};
  }
  branch(branchId: unknown) {
    check(
      typeof branchId === "string" && branchId.length > 0,
      "Choose a branch.",
    );
    check(
      this.actor.isOwner || this.actor.branchIds?.includes(branchId),
      "Your role cannot access this branch.",
      403,
    );
    return branchId;
  }
  flush(revision: number) {
    check(
      this.writes.length <= 220,
      "Too many records in one operation. Split this batch.",
    );
    for (const w of this.writes) {
      this.tx.set(
        this.ref(w.path),
        { ...w.value, revision, updatedAtUtc: this.clock },
        { merge: w.merge },
      );
    }
    this.tx.set(
      db().doc(`shops/${this.shopId}`),
      { revision, updatedAtUtc: this.clock },
      { merge: true },
    );
    this.tx.create(
      this.ref(`outbox/${revision.toString().padStart(16, "0")}`),
      {
        revision,
        createdAtUtc: this.clock,
        paths: this.writes.map((w) => w.path),
        status: "pending",
      },
    );
  }
}
export async function context(uid: string): Promise<Row> {
  const profile = await db().doc(`profiles/${uid}`).get();
  check(profile.exists, "Complete shop registration first.", 428);
  const shopId = profile.get("shopId");
  check(
    typeof shopId === "string" && !shopId.includes("/"),
    "Shop profile is invalid.",
    403,
  );
  const member = await db().doc(`shops/${shopId}/members/${uid}`).get();
  check(
    member.exists && member.get("isActive") === true,
    "Your shop access is disabled.",
    403,
  );
  activeAccess(member.data()!);
  return { ...member.data(), id: uid, shopId };
}
export async function read<T>(
  actor: Row,
  work: (u: UnitOfWork) => Promise<T>,
): Promise<T> {
  return db().runTransaction(async (tx) => {
    const [shop, member] = await tx.getAll(
      db().doc(`shops/${actor.shopId}`),
      db().doc(`shops/${actor.shopId}/members/${actor.id}`),
    );
    check(
      !shop.get("maintenance"),
      "Your shop register is being updated safely. Please retry shortly.",
      503,
    );
    check(
      member.exists && member.get("isActive") === true,
      "Shop access is disabled.",
      403,
    );
    activeAccess(member.data()!);
    return work(
      new UnitOfWork(tx, actor.shopId, { ...member.data(), id: actor.id },
        Number(shop.get("revision") ?? 0)),
    );
  });
}
export async function command(
  actor: Row,
  key: unknown,
  route: string,
  body: Row,
  work: (u: UnitOfWork) => Promise<any>,
): Promise<any> {
  check(
    typeof key === "string" && /^[a-zA-Z0-9_-]{8,150}$/.test(key),
    "A stable request key is required.",
  );
  const commandId = hash([actor.id, key]);
  const fingerprint = hash([route, body]);
  return db().runTransaction(async (tx) => {
    const shopRef = db().doc(`shops/${actor.shopId}`),
      memberRef = shopRef.collection("members").doc(actor.id),
      cmd = shopRef.collection("commands").doc(commandId);
    const [shop, member, existing, license, licenseConfig, trial] = await tx.getAll(shopRef, memberRef, cmd,
      shopRef.collection('subscriptions').doc('current'),db().doc('platformBilling/config'),shopRef.collection('subscriptions').doc('trial'));
    check(
      member.exists && member.get("isActive") === true,
      "Shop access is disabled.",
      403,
    );
    check(
      !shop.get("maintenance"),
      "Your shop register is being updated safely. Please retry shortly.",
      503,
    );
    activeAccess(member.data()!);
    check(!member.get('requiresPasswordChange'),'Change your temporary password before opening shop records.',428);
    check(!member.get('supportReadOnly'), 'Read-only support cannot post changes.', 403);
    if (existing.exists) {
      check(
        existing.get("fingerprint") === fingerprint,
        "This request key was already used for different values.",
        409,
      );
      return existing.get("response");
    }
    const ownerEmail=await verifiedLicenseOwner(tx,shopRef,licenseConfig.data()??{});
    assertLicensed(licenseStatus(licenseConfig.data()??{},license.data()??{},shop.data()??{},Date.now(),ownerEmail,trial.data()??{}));
    const u = new UnitOfWork(tx, actor.shopId, {
      ...member.data(),
      id: actor.id,
    });
    for (const value of [body.branchId, body.fromBranchId, body.toBranchId]) {
      if (value) {
        const branch = await u.get(`branches/${value}`);
        check(branch?.isActive === true, "This branch is inactive.");
      }
    }
    const response = await work(u);
    const revision = Number(shop.get("revision") ?? 0) + 1;
    u.create("audit", {
      action: route,
      title: activityTitle(route),
      ...u.activityEvidence(),
      resourceId: response?.id ?? "",
      branchId: body.branchId ?? null,
    });
    u.flush(revision);
    tx.create(cmd, {
      fingerprint,
      response: response ?? null,
      createdAtUtc: u.clock,
      actorId: actor.id,
    });
    return response;
  });
}
export async function provision(
  uid: string,
  email: string,
  body: Row,
): Promise<Row> {
  const name = String(body.shopName ?? "").trim(),
    displayName = String(body.name ?? "").trim();
  check(
    name.length > 1 &&
      name.length <= 120 &&
      displayName.length > 1 &&
      displayName.length <= 100,
    "Enter your name and shop name.",
  );
  check(
    !body.stateCode || STATES.some((s) => s.code === body.stateCode),
    "Choose a valid shop state.",
  );
  const shopId = hash(["invora-shop", uid]).slice(0, 32);
  const workbook =
    email.toLowerCase() ===
    process.env.INVORA_INITIAL_OWNER_EMAIL?.toLowerCase()
      ? process.env.INVORA_INITIAL_WORKBOOK_ID
      : undefined;
  return db().runTransaction(async (tx) => {
    const profile = db().doc(`profiles/${uid}`);
    const old = await tx.get(profile);
    if (old.exists) {
      check(
        old.get("shopId") === shopId,
        "This account already belongs to a shop.",
        409,
      );
      return { id: shopId };
    }
    // An email can be reused after an Auth account is removed. A workbook stays
    // assigned to the original tenant; it cannot become a second shop's mirror.
    const workbookRef = workbook ? db().doc(`workbookLinks/${workbook}`) : null;
    const workbookClaim = workbookRef ? await tx.get(workbookRef) : null;
    const root = db().doc(`shops/${shopId}`),
      clock = now();
    tx.create(root, {
      id: shopId,
      tradeName: name,
      revision: 0,
      createdAtUtc: clock,
      status: "active",
      schemaVersion: 1,
    });
    tx.create(profile, { shopId, email, createdAtUtc: clock });
    tx.create(root.collection("members").doc(uid), {
      id: uid,
      displayName,
      login: email,
      email,
      isOwner: true,
      isActive: true,
      permissions: [],
      branchIds: ["main"],
      createdAtUtc: clock,
    });
    tx.create(root.collection("branches").doc("main"), {
      id: "main",
      code: "MAIN",
      name: "Main shop",
      isActive: true,
    });
    tx.create(root.collection("config").doc("business"), {
      id: shopId,
      tradeName: name,
      timeZone: "Asia/Kolkata",
      currency: "INR",
      financialYearStartMonth: 4,
    });
    tx.create(root.collection("config").doc("settings"), {
      legalName: name,
      phone: String(body.phone ?? ""),
      email,
      stateCode: String(body.stateCode ?? "23"),
      gstRegistered: false,
      compositionDealer: false,
      address: String(body.address ?? ""),
      invoicePrefix: "INV",
      supportEmail: "vahidmansuri702@gmail.com",
    });
    for (const [i, name] of ["Mobile", "Electronics", "Accessories"].entries())
      tx.create(root.collection("categories").doc(`cat${i}`), {
        id: `cat${i}`,
        name,
        group: name,
        requiresImei: i === 0,
      });
    for (const rate of [0, 5, 18])
      tx.create(root.collection("taxRates").doc(`tax${rate}`), {
        id: `tax${rate}`,
        name: `GST ${rate}%`,
        rate: `${rate}.00`,
        isActive: true,
      });
    for (const brand of [
      "Apple",
      "Samsung",
      "Realme",
      "Oppo",
      "Redmi",
      "Poco",
      "Honor",
      "Moto",
      "Tecno",
      "Infinix",
      "Generic",
    ])
      tx.create(root.collection("brands").doc(brand.toLowerCase()), {
        name: brand,
      });
    tx.create(root.collection("publicStatus").doc("sync"), {
      firebase: "ready",
      sheets: "not_connected",
      backup: "not_configured",
      lastMirroredRevision: 0,
    });
    if (workbook && workbookRef && !workbookClaim?.exists) {
      tx.create(workbookRef, { shopId, ownerUid: uid, createdAtUtc: clock });
      tx.create(root.collection("integrations").doc("sheets"), {
        spreadsheetId: workbook,
        linkedOwnerEmail: email,
        createdAtUtc: clock,
      });
      tx.create(root.collection("outbox").doc("0000000000000000"), {
        revision: 0,
        status: "pending",
        paths: ["config/business"],
        createdAtUtc: clock,
      });
    }
    return { id: shopId };
  });
}
