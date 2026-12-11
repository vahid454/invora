import { randomUUID } from "node:crypto";
import {
  drive as driveApi,
  auth as googleAuth,
} from "googleapis/build/src/apis/drive/index.js";
import { check, now, type Row } from "./core.js";
import { db } from "./store.js";

const runtimeEmail = "invora-runtime@smartplaza-12656.iam.gserviceaccount.com";
const workbookId = (v: unknown) =>
  typeof v === "string" && /^[\w-]{20,100}$/.test(v);
export function shopWorkbookName(name: unknown): string {
  const safe = String(name ?? "")
    .normalize("NFC")
    .replace(/[\x00-\x1f\x7f/\\]/g, " ")
    .replace(/\s+/g, " ")
    .trim()
    .slice(0, 100);
  return `${safe || "Invora"}_Shop`;
}
export function assertOwnedWorkbook(file: Row, expected: Row) {
  check(
    file.mimeType === "application/vnd.google-apps.spreadsheet" &&
      !file.trashed,
    "Choose a live Google Sheets workbook.",
    409,
  );
  check(
    (file.owners ?? []).some(
      (owner: Row) =>
        String(owner.emailAddress ?? "").toLowerCase() ===
        expected.email.toLowerCase(),
    ),
    "Create this workbook in the same Google account as your verified Invora shop email.",
    403,
  );
  check(
    file.properties?.invoraShopId === expected.shopId &&
      file.properties?.invoraProvisionId === expected.provisionId,
    "This workbook was not created for this shop setup. Retry Connect Google Sheets.",
    409,
  );
  check(
    file.capabilities?.canEdit === true,
    "Allow the Invora reporting account to update this workbook.",
    403,
  );
}
const currentLink = (cfg: Row) => ({
  linked: true,
  spreadsheetId: cfg.spreadsheetId,
  workbookUrl: `https://docs.google.com/spreadsheets/d/${cfg.spreadsheetId}/edit`,
  ownerEmail: cfg.linkedOwnerEmail,
});

/** Only non-secret identifiers enter this endpoint. Google access tokens never enter Firestore or the command outbox. */
export async function prepareWorkbook(actor: Row, email: string, body: Row) {
  check(actor.isOwner, "Only the shop owner may connect a workbook.", 403);
  check(
    typeof body.requestId === "string" &&
      /^[\w-]{16,100}$/.test(body.requestId),
    "Invalid workbook setup request. Reopen setup.",
  );
  const platform = await db().doc("platform/workbooks").get();
  const clientId =
    process.env.INVORA_GOOGLE_WEB_CLIENT_ID ??
    platform.get("googleWebClientId");
  return db().runTransaction(async (tx) => {
    const root = db().doc(`shops/${actor.shopId}`);
    const [member, shop, cfg, pending, business] = await tx.getAll(
      root.collection("members").doc(actor.id),
      root,
      root.collection("integrations").doc("sheets"),
      root.collection("integrations").doc("workbookSetup"),
      root.collection("config").doc("business"),
    );
    check(
      member.get("isOwner") === true &&
        member.get("isActive") === true &&
        !shop.get("maintenance"),
      "Owner access is unavailable.",
      403,
    );
    if (workbookId(cfg.get("spreadsheetId"))) return currentLink(cfg.data()!);
    if (
      typeof clientId !== "string" ||
      !/^\d+-[\w-]+\.apps\.googleusercontent\.com$/.test(clientId)
    )
      return {
        linked: false,
        configured: false,
        message:
          "Google Drive connection needs a one-time configuration by Invora support. Your shop records remain saved in Firebase.",
      };
    const googleOrigins=platform.get('googleAllowedOrigins') ?? ['https://smartplaza-12656.web.app','https://smartplaza-12656.firebaseapp.com'];
    if(body.requestOrigin && !googleOrigins.includes(body.requestOrigin)) return {
      linked:false,configured:false,pendingGoogleOrigin:true,
      message:'Google workbook setup is still being connected to this new address. Existing mirror updates continue.',
    };
    const old = pending.data() ?? {};
    check(
      !old.requestId ||
        old.requestId === body.requestId ||
        Number(old.expiresAtMs) <= Date.now(),
      "Workbook setup is open on another device. Finish there or retry in 10 minutes.",
      409,
    );
    const provisionId = old.provisionId ?? randomUUID();
    tx.set(pending.ref, {
      provisionId,
      requestId: body.requestId,
      ownerUid: actor.id,
      ownerEmail: email.toLowerCase(),
      expiresAtMs: Date.now() + 600000,
      updatedAtUtc: now(),
    });
    return {
      linked: false,
      configured: true,
      clientId,
      googleOrigins: platform.get('googleAllowedOrigins') ?? ['https://smartplaza-12656.web.app','https://smartplaza-12656.firebaseapp.com'],
      provisionId,
      shopId: actor.shopId,
      requestId: body.requestId,
      ownerEmail: email.toLowerCase(),
      workbookName: shopWorkbookName(
        business.get("tradeName") ?? shop.get("name"),
      ),
      runtimeEmail,
    };
  });
}

export async function finalizeWorkbook(
  actor: Row,
  email: string,
  body: Row,
  inspect?: (id: string) => Promise<Row>,
) {
  check(actor.isOwner, "Only the shop owner may connect a workbook.", 403);
  check(
    workbookId(body.spreadsheetId) && typeof body.requestId === "string",
    "Invalid workbook setup.",
  );
  const root = db().doc(`shops/${actor.shopId}`),
    setup = await root.collection("integrations").doc("workbookSetup").get();
  check(
    setup.get("requestId") === body.requestId &&
      setup.get("ownerUid") === actor.id &&
      Number(setup.get("expiresAtMs")) > Date.now(),
    "Workbook setup expired. Reopen setup to resume safely.",
    409,
  );
  const inspectFile =
    inspect ??
    (async (id: string) => {
      const drive = driveApi({
        version: "v3",
        auth: new googleAuth.GoogleAuth({
          scopes: ["https://www.googleapis.com/auth/drive.file"],
        }),
      });
      const response = await drive.files.get({
        fileId: id,
        fields:
          "id,name,mimeType,trashed,owners(emailAddress),properties,capabilities(canEdit)",
      });
      return response.data;
    });
  let file: Row;
  try {
    file = await inspectFile(body.spreadsheetId);
  } catch (error: any) {
    check(
      ![403, 404].includes(Number(error?.response?.status ?? error?.code)),
      "Google has not confirmed the reporting account’s file access yet. Wait a moment and reopen setup to resume.",
      409,
    );
    throw error;
  }
  assertOwnedWorkbook(file, {
    email,
    shopId: actor.shopId,
    provisionId: setup.get("provisionId"),
  });
  return db().runTransaction(async (tx) => {
    const registry = db().doc(`workbookLinks/${body.spreadsheetId}`);
    const [member, shop, cfg, pending, claimed] = await tx.getAll(
      root.collection("members").doc(actor.id),
      root,
      root.collection("integrations").doc("sheets"),
      setup.ref,
      registry,
    );
    check(
      member.get("isOwner") === true &&
        member.get("isActive") === true &&
        !shop.get("maintenance"),
      "Owner access is unavailable.",
      403,
    );
    check(
      !claimed.exists ||
        (claimed.get("shopId") === actor.shopId &&
          claimed.get("ownerUid") === actor.id),
      "This workbook belongs to another shop.",
      409,
    );
    if (cfg.get("spreadsheetId")) {
      check(
        cfg.get("spreadsheetId") === body.spreadsheetId,
        "Your shop already has a workbook. Open the existing workbook.",
        409,
      );
      return currentLink(cfg.data()!);
    }
    check(
      pending.get("requestId") === body.requestId &&
        pending.get("ownerUid") === actor.id &&
        pending.get("provisionId") === setup.get("provisionId") &&
        Number(pending.get("expiresAtMs")) > Date.now(),
      "Workbook setup changed. Reopen setup.",
      409,
    );
    tx.set(registry, {
      shopId: actor.shopId,
      ownerUid: actor.id,
      createdAtUtc: now(),
    });
    const linked = {
      spreadsheetId: body.spreadsheetId,
      linkedOwnerEmail: email.toLowerCase(),
      readableWorkbook: true,
      createdAtUtc: now(),
      workbookName: file.name,
    };
    tx.set(cfg.ref, linked);
    tx.set(
      pending.ref,
      { status: "linked", spreadsheetId: body.spreadsheetId },
      { merge: true },
    );
    tx.set(
      root.collection("publicStatus").doc("sync"),
      { sheets: "pending" },
      { merge: true },
    );
    tx.create(
      root.collection("outbox").doc(`workbook-${pending.get("provisionId")}`),
      {
        revision: Number(shop.get("revision") ?? 0),
        status: "pending",
        paths: ["integrations/sheets"],
        createdAtUtc: now(),
      },
    );
    return { ...currentLink(linked), sheets: "pending" };
  });
}
