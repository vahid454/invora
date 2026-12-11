import { readableWorkbook } from "./workbook-projection.js";
import { workbookUpdate, assertWorkbookLink } from "./workbook-layout.js";
import {
  createCipheriv,
  createDecipheriv,
  randomBytes,
  randomUUID,
  createHash,
  createHmac,
  scryptSync,
} from "node:crypto";
import { gzipSync, gunzipSync } from "node:zlib";
import { getStorage } from "firebase-admin/storage";
import {
  S3Client,
  PutObjectCommand,
  HeadObjectCommand,
} from "@aws-sdk/client-s3";
import {
  sheets as sheetsApi,
  auth as googleAuth,
} from "googleapis/build/src/apis/sheets/index.js";
import { db } from "./store.js";
import {
  check,
  catalogStock,
  MIRROR_SCHEMA_VERSION,
  hash,
  now,
  openOrigins,
  money,
  decimal,
  type Row,
} from "./core.js";

export const MIRROR_COLLECTIONS = [
  "subscriptions",
  "licenseOrders",
  "licensePayments",
  "licenseAudit",
  "manualLicenseRequests",
  "config",
  "branches",
  "members",
  "categories",
  "brands",
  "taxRates",
  "products",
  "parties",
  "units",
  "balances",
  "sales",
  "quotations",
  "repairJobs",
  "repairEvents",
  "repairParts",
  "repairPhotos",
  "inventoryLosses",
  "shifts",
  "dailyClosings",
  "closingVersions",
  "financeSettlements",
  "approvals",
  "purchases",
  "payments",
  "ledger",
  "accounts",
  "followups",
  "expenses",
  "transfers",
  "acquisitions",
  "creditNotes",
  "corrections",
  "credentialOperations",
  "audit",
  "sequences",
  "identities",
  "phones",
  "purchaseReferences",
  // Fingerprint + response receipts prevent a queued command posting twice
  // after restoration. Commands do not contain passwords or original bodies.
  "commands",
];
export const TABS: Record<string, string> = {
  Customers: "parties",
  Stocks: "units",
  QuantityStock: "balances",
  Products: "products",
  LenDen: "ledger",
  Notes: "followups",
  Balances: "accounts",
  Sales: "sales",
  Quotations: "quotations",
  DailyClosings: "dailyClosings",
  ClosingRevisions: "closingVersions",
  FinanceSettlements: "financeSettlements",
  Repairs: "repairJobs",
  InventoryLosses: "inventoryLosses",
  Shifts: "shifts",
  Approvals: "approvals",
  Purchases: "purchases",
  Payments: "payments",
  Staff: "members",
  Expenses: "expenses",
  Finance: "sales",
  Shop: "config",
  Sync: "publicStatus",
  SaleItems: "sales",
  PurchaseItems: "purchases",
  Suppliers: "parties",
  Returns: "creditNotes",
  Transfers: "transfers",
  OldPhones: "acquisitions",
  Audit: "audit",
  Corrections: "corrections",
  RepairEvents: "repairEvents",
  RepairParts: "repairParts",
  Categories: "categories",
  Brands: "brands",
  TaxRates: "taxRates",
  Branches: "branches",
};
export async function snapshot(shopId: string): Promise<Row> {
  return db().runTransaction(
    async (tx) => {
      const root = db().doc(`shops/${shopId}`),
        shop = await tx.get(root);
      check(shop.exists, "Shop not found.", 404);
      const collections: Row = {};
      for (const name of MIRROR_COLLECTIONS) {
        const docs = await tx.get(root.collection(name).limit(20001));
        check(
          docs.size <= 20000,
          "Backup exceeds the pilot export limit. Configure managed exports before growing beyond this size.",
          413,
        );
        collections[name] = docs.docs.map((d) => ({ ...d.data(), id: d.id }));
      }
      return {
        format: "invora-shop-v1",
        shopId,
        revision: shop.get("revision") ?? 0,
        exportedAtUtc: now(),
        shop: shop.data(),
        collections,
      };
    },
    { readOnly: true },
  );
}
export function seal(data: Row, key: string): Buffer {
  const secret = Buffer.from(key, "base64");
  check(secret.length === 32, "Backup key must decode to 32 bytes.");
  const iv = randomBytes(12),
    cipher = createCipheriv("aes-256-gcm", secret, iv),
    payload = Buffer.concat([
      cipher.update(gzipSync(Buffer.from(JSON.stringify(data)))),
      cipher.final(),
    ]);
  return Buffer.from(
    JSON.stringify({
      format: "invora-encrypted-v1",
      keyId: hash(key).slice(0, 16),
      iv: iv.toString("base64"),
      tag: cipher.getAuthTag().toString("base64"),
      payload: payload.toString("base64"),
    }),
  );
}
export function unseal(bytes: Buffer, key: string): Row {
  const env = JSON.parse(bytes.toString());
  check(env.format === "invora-encrypted-v1", "Unsupported backup format.");
  const decipher = createDecipheriv(
    "aes-256-gcm",
    Buffer.from(key, "base64"),
    Buffer.from(env.iv, "base64"),
  );
  decipher.setAuthTag(Buffer.from(env.tag, "base64"));
  const value = JSON.parse(
    gunzipSync(
      Buffer.concat([
        decipher.update(Buffer.from(env.payload, "base64")),
        decipher.final(),
      ]),
    ).toString(),
  );
  check(value.format === "invora-shop-v1", "Unsupported shop snapshot.");
  return value;
}
export function deriveBackupKey(master: string, shopId: string): string {
  check(
    Buffer.from(master, "base64").length === 32,
    "Invalid backup master key.",
  );
  return createHmac("sha256", Buffer.from(master, "base64"))
    .update(`invora-backup:${shopId}`)
    .digest("base64");
}

export async function forEachShop(
  ids: string[],
  work: (id: string) => Promise<void>,
): Promise<void> {
  const failed: string[] = [];
  for (const shopId of ids) {
    try {
      await work(shopId);
    } catch {
      failed.push(shopId);
    }
  }
  check(
    !failed.length,
    `Backup needs attention for ${failed.length} shop(s). Other shops were still processed.`,
    500,
  );
}
export function passwordBackup(snapshot: Row, password: string): Buffer {
  check(
    typeof password === "string" &&
      password.length >= 16 &&
      password.length <= 200,
    "Use a recovery password of 16–200 characters.",
  );
  const salt = randomBytes(16);
  const key = scryptSync(password, salt, 32, {
    N: 32768,
    r: 8,
    p: 1,
    maxmem: 64 * 1024 * 1024,
  });
  return Buffer.from(
    JSON.stringify({
      format: "invora-password-recovery-v1",
      salt: salt.toString("base64"),
      snapshot: JSON.parse(seal(snapshot, key.toString("base64")).toString()),
    }),
  );
}
export function openPasswordBackup(bytes: Buffer, password: string): Row {
  const value = JSON.parse(bytes.toString());
  check(
    value.format === "invora-password-recovery-v1",
    "Unsupported recovery file.",
  );
  const key = scryptSync(password, Buffer.from(value.salt, "base64"), 32, {
    N: 32768,
    r: 8,
    p: 1,
    maxmem: 64 * 1024 * 1024,
  });
  return unseal(
    Buffer.from(JSON.stringify(value.snapshot)),
    key.toString("base64"),
  );
}
async function status(shopId: string, value: Row) {
  await db()
    .doc(`shops/${shopId}/publicStatus/sync`)
    .set({ ...value, updatedAtUtc: now() }, { merge: true });
}
async function lease(shopId: string, kind: string): Promise<string | null> {
  const token = randomUUID(),
    ref = db().doc(`shops/${shopId}/workerLeases/${kind}`);
  return db().runTransaction(async (tx) => {
    const [shop, old] = await tx.getAll(db().doc(`shops/${shopId}`), ref);
    if (shop.get("maintenance")) return null;
    if (old.exists && old.get("expiresAt") > Date.now()) return null;
    tx.set(ref, { token, expiresAt: Date.now() + 8 * 60 * 1000 });
    return token;
  });
}
async function release(shopId: string, kind: string, token: string) {
  const ref = db().doc(`shops/${shopId}/workerLeases/${kind}`);
  await db().runTransaction(async (tx) => {
    const old = await tx.get(ref);
    if (old.get("token") === token) tx.delete(ref);
  });
}
export function mirrorIsCurrent(
  state: Row,
  revision: number,
  spreadsheetId?: string,
): boolean {
  return (
    state.sheets === "synced" &&
    state.mirrorSchemaVersion === MIRROR_SCHEMA_VERSION &&
    Number(state.lastMirroredRevision) === revision &&
    (!spreadsheetId || state.spreadsheetId === spreadsheetId)
  );
}

export function mirrorGrids(
  snap: Row,
  cfg: Row,
): Record<string, (string | number | boolean)[][]> {
  const extra: Record<string, (string | number | boolean)[][]> =
    cfg.readableWorkbook === true
      ? readableWorkbook(snap, cfg.linkedOwnerEmail ?? "")
      : {};
  // RAW prevents names, notes or serial numbers from becoming spreadsheet formulas.
  // Replace the complete projection under one per-shop lease; retries are idempotent.
  const data = Object.entries(TABS).map(([tab, c]) => {
    let rows: Row[] =
      c === "publicStatus"
        ? [
            {
              firebase: "ready",
              revision: snap.revision,
              exportedAtUtc: snap.exportedAtUtc,
            },
          ]
        : (snap.collections[c] ?? []);
    if (tab === "SaleItems" || tab === "PurchaseItems")
      rows = rows.flatMap((r) =>
        (r.items ?? []).map((item: Row, index: number) => ({
          ...item,
          id: `${r.id}-${index + 1}`,
          invoiceId: r.id,
          invoiceNumber: r.number,
          businessDate: r.businessDate,
          branchId: r.branchId,
        })),
      );
    if (tab === "Customers") rows = rows.filter((r) => r.type === "Customer");
    if (tab === "Suppliers") rows = rows.filter((r) => r.type === "Supplier");
    if (tab === "Stocks" || tab === "QuantityStock")
      rows = rows.map((r) =>
        catalogStock(
          r,
          (snap.collections.products ?? []).find(
            (p: Row) => p.id === r.productVariantId,
          ),
        ),
      );
    const parties: Row[] = snap.collections.parties ?? [];
    if (tab === "LenDen" || tab === "Notes")
      rows = rows.map((r) => {
        const p = parties.find((p) => p.id === r.partyId) ?? {};
        return {
          ...r,
          customerName: p.name,
          phone: p.phone,
          address: p.address,
          originalDate: r.businessDate,
        };
      });
    if (tab === "Balances")
      rows = rows
        .filter(
          (r) => parties.find((p) => p.id === r.partyId)?.type === "Customer",
        )
        .map((r) => {
          const p = parties.find((p) => p.id === r.partyId) ?? {},
            origins = openOrigins(
              (snap.collections.ledger ?? []).filter(
                (e: Row) =>
                  e.partyId === r.partyId && e.branchId === r.branchId,
              ),
            );
          return {
            ...r,
            name: p.name,
            phone: p.phone,
            alternatePhone: p.alternatePhone,
            address: p.address,
            originalDate: origins[0]?.businessDate ?? null,
            lenaHai: decimal(Math.max(0, money(r.netBalance, true))),
            denaHai: decimal(Math.max(0, -money(r.netBalance, true))),
          };
        });
    if (tab === "Finance")
      rows = rows
        .filter((r) => r.finance)
        .map((r) => ({
          ...r,
          provider: r.finance.provider,
          reference: r.finance.reference,
          expectedAmount: decimal(
            money(r.financeAssigned) - money(r.returnedFinance),
          ),
        }));
    const cols = [
      ...new Set([
        "id",
        "businessDate",
        ...rows.flatMap((r) => Object.keys(r)),
      ]),
    ];
    return {
      range: `'${tab}'!A1`,
      values: [
        cols,
        ...rows.map((r) =>
          cols.map((k) =>
            typeof r[k] === "object"
              ? JSON.stringify(r[k])
              : typeof r[k] === "number" || typeof r[k] === "boolean"
                ? r[k]
                : [
                      "amount",
                      "debit",
                      "credit",
                      "netBalance",
                      "total",
                      "paid",
                      "outstanding",
                      "purchaseValue",
                      "cost",
                      "costValue",
                      "sellingPrice",
                      "taxable",
                      "cgst",
                      "sgst",
                      "igst",
                    ].includes(k) && r[k] != null
                  ? Number(r[k])
                  : String(r[k] ?? ""),
          ),
        ),
      ],
    };
  });
  for (const [tab, values] of Object.entries(extra))
    data.push({ range: `'${tab}'!A1`, values });
  return Object.fromEntries(
    data.map((d) => [d.range.slice(1, d.range.indexOf("'!")), d.values]),
  );
}
export async function mirrorShop(shopId: string): Promise<void> {
  const live = await db().doc(`shops/${shopId}`).get();
  if (!live.exists || live.get("status") !== "active") return;
  const cfg = (
    await db().doc(`shops/${shopId}/integrations/sheets`).get()
  ).data();
  if (!cfg?.spreadsheetId) {
    await status(shopId, { sheets: "not_connected" });
    return;
  }
  const [root, checkpoint] = await db().getAll(
    db().doc(`shops/${shopId}`),
    db().doc(`shops/${shopId}/publicStatus/sync`),
  );
  if (
    mirrorIsCurrent(
      checkpoint.data() ?? {},
      Number(root.get("revision")),
      cfg.spreadsheetId,
    )
  )
    return;
  const token = await lease(shopId, "sheets");
  if (!token) return;
  try {
    const registry = await db().doc(`workbookLinks/${cfg.spreadsheetId}`).get();
    assertWorkbookLink(shopId, cfg, registry.data());
    const snap = await snapshot(shopId),
      sheets = sheetsApi({
        version: "v4",
        auth: new googleAuth.GoogleAuth({
          scopes: ["https://www.googleapis.com/auth/spreadsheets"],
        }),
      });
    const meta = await sheets.spreadsheets.get({
      spreadsheetId: cfg.spreadsheetId,
      fields:
        "sheets(properties,protectedRanges(protectedRangeId,description,range,unprotectedRanges))",
    });
    const grids = mirrorGrids(snap, cfg);
    const requests = workbookUpdate(
      grids,
      meta.data.sheets ?? [],
      cfg,
      snap,
      cfg.readableWorkbook === true,
    );
    check(
      Buffer.byteLength(JSON.stringify(requests)) <= 8 * 1024 * 1024,
      "Workbook exceeds the current publication size. Previous complete report is retained; configure a larger export.",
    );
    await sheets.spreadsheets.batchUpdate({
      spreadsheetId: cfg.spreadsheetId,
      requestBody: { requests },
    });
    await status(shopId, {
      sheets: "synced",
      mirrorSchemaVersion: MIRROR_SCHEMA_VERSION,
      lastMirroredRevision: snap.revision,
      lastSheetsSyncUtc: now(),
      spreadsheetId: cfg.spreadsheetId,
    });
  } catch (e) {
    // Log the API summary, never the request payload, OAuth headers or row data.
    const failure = e as { code?: string | number; message?: string };
    console.error("Workbook publication failed", {
      shopId,
      code: failure.code,
      summary: String(failure.message ?? "Unknown mirror failure")
        .split("config:")[0]
        .replace(/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+/g, "[email]")
        .slice(0, 700),
    });
    await status(shopId, {
      sheets: "failed",
      lastSheetsError:
        "Workbook sync failed; primary Firebase records are retained. The worker will retry.",
    });
    throw e;
  } finally {
    await release(shopId, "sheets", token);
  }
}
export async function mirrorAll(): Promise<void> {
  const shops = await db()
    .collection("shops")
    .where("status", "==", "active")
    .get();
  for (const shop of shops.docs) {
    try {
      await mirrorShop(shop.id);
    } catch {
      console.error("Sheets retry failed", { shopId: shop.id });
    }
  }
}
export async function backupAll(): Promise<void> {
  const shops = await db()
    .collection("shops")
    .where("status", "==", "active")
    .get();
  const key = process.env.INVORA_BACKUP_KEY;
  check(key, "The backup encryption secret is not configured.");
  await forEachShop(
    shops.docs.map((shop) => shop.id),
    async (shopId) => {
      const token = await lease(shopId, "backup");
      if (!token) return;
      let privateSaved = false;
      try {
        const snap = await snapshot(shopId),
          shopKey = deriveBackupKey(key, shopId),
          bytes = seal(snap, shopKey),
          digest = createHash("sha256").update(bytes).digest("hex"),
          name = `invora/${shopId}/${now().replaceAll(":", "-")}-r${snap.revision}.invora`,
          bucket = getStorage().bucket(
            process.env.INVORA_BACKUP_BUCKET ??
              `${process.env.GCLOUD_PROJECT}.firebasestorage.app`,
          );
        await bucket.file(name).save(bytes, {
          resumable: false,
          metadata: {
            contentType: "application/octet-stream",
            metadata: {
              sha256: digest,
              revision: String(snap.revision),
            },
          },
        });
        const [metadata] = await bucket.file(name).getMetadata();
        check(
          Number(metadata.size) === bytes.length &&
            metadata.metadata?.sha256 === digest,
          "Private backup verification failed.",
        );
        privateSaved = true;
        await status(shopId, {
          backup: "synced",
          lastBackupUtc: now(),
          lastBackupRevision: snap.revision,
          lastBackupFile: name,
          lastBackupSha256: digest,
        });
        const endpoint = process.env.INVORA_B2_ENDPOINT,
          b2bucket = process.env.INVORA_B2_BUCKET;
        if (endpoint && b2bucket) {
          const s3 = new S3Client({
            endpoint,
            region: process.env.INVORA_B2_REGION ?? "us-west-004",
            credentials: {
              accessKeyId: process.env.INVORA_B2_ACCESS_KEY!,
              secretAccessKey: process.env.INVORA_B2_SECRET_KEY!,
            },
          });
          await s3.send(
            new PutObjectCommand({
              Bucket: b2bucket,
              Key: name,
              Body: bytes,
              ContentType: "application/octet-stream",
              Metadata: { sha256: digest, revision: String(snap.revision) },
            }),
          );
          const verified = await s3.send(
            new HeadObjectCommand({ Bucket: b2bucket, Key: name }),
          );
          check(
            verified.ContentLength === bytes.length &&
              verified.Metadata?.sha256 === digest,
            "Offsite backup verification failed.",
          );
          await status(shopId, {
            offsite: "synced",
            lastOffsiteUtc: now(),
            lastOffsiteFile: name,
            lastOffsiteSha256: digest,
            backupAttempt: "succeeded",
          });
        } else await status(shopId, { offsite: "not_configured" });
      } catch {
        await status(shopId, {
          ...(privateSaved ? { offsite: "failed" } : { backup: "failed" }),
          backupAttempt: "failed",
          lastBackupAttemptUtc: now(),
          lastBackupError:
            "Nightly backup needs attention. Check the vendor operation log.",
        });
        throw new Error(`Backup failed for shop ${shopId}`);
      } finally {
        await release(shopId, "backup", token);
      }
    },
  );
}
