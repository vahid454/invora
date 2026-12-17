import {staffPhone, phoneAliasPath, bindStaffPhone, phonePasswordLogin, changeStaffPassword, resetStaffPassword} from "./staff-auth.js";
import {paymentReceiptRows, paymentReceiptColumns} from "./payment-allocation.js";
import {normalizeDateFields} from "./date-presentation.js";
import {assertLicensed} from './licensing-policy.js';
import {getLicense,licensingRouter} from './licensing.js';
import {supportPolicy} from './access-policy.js';
import express from "express";
import { getAuth } from "firebase-admin/auth";
import {
  check,
  csv,
  decimal,
  hash,
  now,
  money,
  PERMISSIONS,
  Problem,
  text,
  type Row,
} from "./core.js";
import { command, context, db, provision, read } from "./store.js";
import { exportRows, getRoute, postRoute, reports } from "./retail.js";
import { exportRecordRows } from "./reporting.js";
import {CollectionAccessDenied, recordBlockedCollection} from './collection-review.js';

export const app = express();
app.disable("x-powered-by");
app.use((req, res, next) => {
  res.setHeader("Cache-Control", "no-store");
  res.setHeader("X-Content-Type-Options", "nosniff");
  const origin = req.get("origin");
  const project = process.env.GCLOUD_PROJECT ?? "smartplaza-12656";
  const allowed = [
    "https://invora-shop.web.app",
    "https://invora-shop.firebaseapp.com",
    `https://${project}.web.app`,
    `https://${project}.firebaseapp.com`,
  ];
  if (
    origin &&
    ((process.env.FUNCTIONS_EMULATOR === "true" &&
      /^http:\/\/(localhost|127\.0\.0\.1):\d+$/.test(origin)) ||
      allowed.includes(origin))
  ) {
    res.setHeader("Access-Control-Allow-Origin", origin);
    res.setHeader("Vary", "Origin");
    res.setHeader(
      "Access-Control-Allow-Headers",
      "Authorization,Content-Type,Idempotency-Key,X-Firebase-AppCheck",
    );
    res.setHeader("Access-Control-Allow-Methods", "GET,POST,PUT,OPTIONS");
  }
  if (req.method === "OPTIONS") {
    res.sendStatus(204);
    return;
  }
  next();
});
app.use("/api/v1/licensing", licensingRouter);
app.use(express.json({ limit: "768kb" }));
app.use(async (req, res) => {
  let signedInActor: Row | undefined;
  try {
    if (req.path.replace(/^\/api\/v1/, '').replace(/\/$/, '') === '/auth/staff-phone-login' && req.method === 'POST') {
      res.json(await phonePasswordLogin(req.body??{}, req.ip??'unknown'));return;
    }
    const token = req.get("authorization")?.match(/^Bearer (.+)$/)?.[1];
    check(token, "Sign in to Invora.", 401);
    const identity = await getAuth().verifyIdToken(token, true);
    check(
      identity.email_verified === true,
      "Verify your email before opening shop records.",
      403,
    );
    const path = req.path.replace(/^\/api\/v1/, "").replace(/\/$/, "") || "/",
      b = normalizeDateFields(req.body ?? {}),
      q = normalizeDateFields(req.query as Row);
    if (path === "/shops/register" && req.method === "POST") {
      check(
        !identity.invoraInviteShop,
        "Your staff invitation is still being provisioned. Ask the owner to finish or retry it.",
        409,
      );
      res.json(await provision(identity.uid, identity.email ?? "", b));
      return;
    }
    const actor = await context(identity.uid);
    signedInActor = actor;
    if(path==='/auth/staff-change-password' && req.method==='POST') {
      res.json(await changeStaffPassword(actor,b));return;
    }
    check(!actor.requiresPasswordChange || path==='/me','Change your temporary password before opening shop records.',428);
    if(/^\/users\/[^/]+\/password$/.test(path) && req.method==='POST') {
      res.json(await resetStaffPassword(actor,path.split('/')[2],b,req.get('Idempotency-Key')??b.requestKey));return;
    }

    if (path === "/workbook/prepare" && req.method === "POST") {
      const {prepareWorkbook}=await import("./workbook-connection.js");
      res.json(await prepareWorkbook(actor,identity.email ?? "",{...b,requestOrigin:req.get("origin")}));return;
    }
    if (path === "/workbook/connect" && req.method === "POST") {
      const {finalizeWorkbook}=await import("./workbook-connection.js");
      res.json(await finalizeWorkbook(actor,identity.email ?? "",b));return;
    }
    if (path === "/recovery/export" && req.method === "POST") {
      check(
        actor.isOwner,
        "Only the owner may export an encrypted shop recovery file.",
        403,
      );
      const { snapshot, passwordBackup } = await import("./sync.js");
      const data = await snapshot(actor.shopId),
        bytes = passwordBackup(data, b.password);
      res.json({
        fileName: `Invora-${actor.shopId}-${now().slice(0, 10)}.invora`,
        base64: bytes.toString("base64"),
      });
      return;
    }
    if (req.method === "GET") {
      if (
        path.endsWith("/pdf") ||
        path.startsWith("/exports/") ||
        path.endsWith("/export")
      ) {
        const { collectionColumns, collectionRows, pdf, labels, labelRequest } =
          await import("./documents.js");
        const file = await read(actor, async (u) => {
          if (path === "/reports/business/pdf") {
            u.allow("reports.export");
            const r = await reports(u, "/reports/business", q);
            const shop = {
              ...(await u.get("config/settings")),
              ...(await u.get("config/business")),
            };
            const rows: Row[] = [
              {
                metric: "Period",
                value: `${q.from ?? "All dates"} to ${q.to ?? "Today"}`,
              },
              {
                metric: "Filters",
                value:
                  [
                    q.category,
                    q.brand,
                    q.finance,
                    q.actorId ? "Selected staff" : "",
                  ]
                    .filter(Boolean)
                    .join(" · ") || "All branch records",
              },
              { metric: "Transaction scope", value: r.scope.transactions },
              ...[
                ["Net sales incl. tax", "netSales"],
                ["Actual customer receipts less refunds", "paymentsReceived"],
                [
                  "Finance assigned (not payout confirmation)",
                  "financeAssigned",
                ],
                [
                  "Customer collections (current balance)",
                  "customerOutstanding",
                ],
                ["Customer credit (current balance)", "customerCredit"],
                [
                  "Stock investment (current, category/brand)",
                  "stockPurchaseValue",
                ],
                ["Gross profit excluding GST", "grossProfit"],
                ["Expenses (whole branch period)", "expenses"],
                ["Operating profit after recorded expenses and stock losses", "operatingProfit"],
              ]
                .filter(([, key]) => r[key!] !== undefined)
                .map(([label, key]) => ({
                  metric: label,
                  value: `INR ${r[key!]}`,
                })),
              ...r.methods.map((m: Row) => ({
                metric: `Payment method ${["", "Cash", "UPI", "Card", "Bank", "Cheque", "Other"][m.method]}`,
                value: `In ${m.received} · Out ${m.paid} · Net ${decimal(money(m.received) - money(m.paid))}`,
              })),
              ...r.financeProviders.map((f: Row) => ({
                metric: `Finance · ${f.provider}`,
                value: `${f.invoices} invoices · Assigned INR ${f.assigned}`,
              })),
            ];
            return pdf("Business pulse", shop, rows, [
              { key: "metric", label: "Metric / scope", width: 280 },
              { key: "value", label: "Value / details", width: 247 },
            ]);
          }
          if(path === '/finance/export' || path === '/finance/pdf') {
            const rows=await getRoute(u,path,q);
            if(path.endsWith('/export')) return Buffer.from(csv(rows));
            const business=(await u.get('config/business'))!;
            return pdf('Finance provider balances',{...business,reportContext:`Invoice dates: ${q.from??'All'} to ${q.to??'All'} · Provider: ${q.provider??'All'} · Status: ${q.status??'All'} · Search: ${q.search??''}. Balances include all recorded settlements for these invoices.`},rows,[
              {key:'businessDate',label:'Invoice date',width:62},{key:'number',label:'Invoice',width:78},{key:'provider',label:'Provider',width:63},{key:'customer',label:'Customer',width:105},{key:'assigned',label:'Assigned INR',width:73,align:'right'},{key:'received',label:'Net received INR',width:73,align:'right'},{key:'remaining',label:'Remaining INR',width:73,align:'right'}]);
          }
          if (path === "/inventory/labels/pdf") {
            u.allow("reports.export");
            u.allow("inventory.view");
            const options = labelRequest(q);
            const ids = [
              ...new Set(
                String(q.ids ?? "")
                  .split(",")
                  .filter(Boolean),
              ),
            ];
            check(
              ids.length > 0 && ids.length <= 100,
              "Select 1–100 stock labels.",
            );
            const rows: Row[] = [];
            for (const id of ids) {
              const row = (await u.get(
                `${options.kind === "unit" ? "units" : "products"}/${id}`,
              ))!;
              if (row.branchId) u.branch(row.branchId);
              rows.push(
                options.kind === "unit"
                  ? (await getRoute(u, `/inventory/${id}/details`, {})).unit
                  : row,
              );
            }
            const business = (await u.get("config/business"))!;
            return labels(
              actor.shopId,
              rows,
              String(q.size ?? "50x30"),
              options.copies,
              {
                shopName: business.tradeName || business.legalName,
                showPrice: options.showPrice,
              },
            );
          }
          if (path.startsWith("/payments/") && path.endsWith("/receipt/pdf")) {
            u.allow("payments.view");
            const payment = (await u.get(`payments/${path.split("/")[2]}`))!;
            u.branch(payment.branchId);
            const shop = {
              ...(await u.get("config/settings")),
              ...(await u.get("config/business")),
            };
            return pdf(
              payment.isReversed
                ? "Reversed payment receipt"
                : "Payment receipt",
              shop,
              paymentReceiptRows(payment),
              paymentReceiptColumns,
            );
          }
          if (path.startsWith("/repairs/") && path.endsWith("/pdf")) {
            u.allow("repairs.view");
            const job = (await u.get(`repairJobs/${path.split("/")[2]}`))!;
            u.branch(job.branchId);
            const shop = {
              ...(await u.get("config/settings")),
              ...(await u.get("config/business")),
            };
            return pdf(
              "Repair intake / estimate — not a tax invoice",
              shop,
              [
                {
                  number: `${job.number}\n${job.businessDate}`,
                  customer: `${job.customerName}\n${job.phone}`,
                  device: `${job.model}\n${job.imei || job.serial || "Identity not provided"}\n${job.reportedIssue}`,
                  status: job.status,
                  estimate: `INR ${job.estimate}\n${job.approvedEstimate !== null ? "Customer approval recorded" : "Awaiting customer approval"}`,
                },
              ],
              [
                { key: "number", label: "Job / date", width: 90 },
                { key: "customer", label: "Customer", width: 110 },
                { key: "device", label: "Device / reported issue", width: 160 },
                { key: "status", label: "Status", width: 70 },
                { key: "estimate", label: "Estimate", width: 97 },
              ],
            );
          }
          if (path.startsWith("/quotations/") && path.endsWith("/pdf")) {
            u.allow("sales.view");
            const row = (await u.get(`quotations/${path.split("/")[2]}`))!;
            u.branch(row.branchId);
            const { invoiceDocument } = await import("./invoice-document.js");
            return invoiceDocument("QUOTATION", row.sellerSnapshot, {
              ...row,
              isQuotation: true,
            });
          }
          if (
            path.startsWith("/invoices/") ||
            path.startsWith("/credit-notes/")
          ) {
            u.allow("sales.view");
            const row = (await u.get(
              `${path.startsWith("/invoices/") ? "sales" : "creditNotes"}/${path.split("/")[2]}`,
            ))!;
            u.branch(row.branchId);
            check(
              row.status === "Completed" || path.startsWith("/credit-notes/"),
              "Only posted invoices can be printed.",
            );
            const invoiceNotes = path.startsWith("/invoices/")
              ? (await u.list("followups", "customerId", row.partyId))
                  .filter(
                    (n) => n.invoiceId === row.id && !n.initialInvoiceNote,
                  )
                  .sort((a, b) =>
                    String(a.createdAtUtc).localeCompare(
                      String(b.createdAtUtc),
                    ),
                  )
              : [];
            const title = path.startsWith("/invoices/")
                ? row.sellerSnapshot?.gstRegistered
                  ? row.sellerSnapshot?.compositionDealer
                    ? "Bill of Supply"
                    : "Tax Invoice"
                  : "Invoice"
                : "Credit Note";
            if (path.startsWith("/invoices/") && q.paper === "80mm") {
              const { thermalInvoice } = await import("./invoice-document.js");
              return thermalInvoice(title, row.sellerSnapshot, row);
            }
            return pdf(
              title,
              row.sellerSnapshot,
              row.items.map((r: Row) => ({
                ...r,
                description: [r.description, ...(r.identifiers ?? [])].join(
                  "\n",
                ),
              })),
              [
                {
                  key: "description",
                  label: "Description of goods / items",
                  width: 185,
                },
                { key: "hsn", label: "HSN", width: 60 },
                { key: "quantity", label: "Qty", width: 30 },
                { key: "unitPrice", label: "Rate INR", width: 70 },
                { key: "rate", label: "GST %", width: 40 },
                { key: "taxable", label: "Taxable INR", width: 70 },
                { key: "total", label: "Total INR", width: 72 },
              ],
              { ...row, invoiceNotes },
            );
          }
          const rows = await exportRows(u, path, q);
          if (!path.endsWith("/pdf"))
            return csv(
              exportRecordRows(path, rows),
              Object.keys(exportRecordRows(path, [{}])[0] ?? {}),
            );
          const shop = {
            ...(await u.get("config/settings")),
            ...(await u.get("config/business")),
          };
          if (path.includes("call-sheet")) {
            shop.reportContext = `${rows.length} customers · Total to collect INR ${decimal(rows.reduce((n, r) => n + money(r.lenaHai), 0))}\nFilters: ${
              Object.entries(q)
                .filter(([k, v]) => !["page", "pageSize"].includes(k) && v)
                .map(([k, v]) => `${k}: ${v}`)
                .join(" · ") || "All open dues"
            }\nInternally flagged customers are excluded from this call sheet.`;
          }
          return pdf(
            path.includes("call-sheet")
              ? "A4 collection sheet"
              : path.startsWith("/inventory/")
                ? "Stock register"
                : "Shop report",
            shop,
            path.includes("call-sheet") ? collectionRows(rows, q) : rows,
            path.includes("call-sheet")
              ? collectionColumns
              : path.startsWith("/inventory/")
                ? [
                    { key: "originalDate", label: "Received", width: 67 },
                    {
                      key: "description",
                      label: "Model / identity / details",
                      width: 240,
                    },
                    { key: "status", label: "Status", width: 65 },
                    { key: "quantity", label: "Qty", width: 40 },
                    { key: "purchaseValue", label: "Purchase INR", width: 115 },
                  ]
                : [
                    { key: "businessDate", label: "Original date", width: 77 },
                    {
                      key: "description",
                      label: "Description / note",
                      width: 260,
                    },
                    { key: "debit", label: "Given INR", width: 95 },
                    { key: "credit", label: "Received INR", width: 95 },
                  ],
            undefined,
            { repeatHeaders: !path.includes('call-sheet') },
          );
        });
        res
          .type(path.endsWith("/pdf") ? "application/pdf" : "text/csv")
          .send(file);
        return;
      }
      res.json(await read(actor, (u) => getRoute(u, path, q)));
      return;
    }
    check(
      req.method === "POST" || req.method === "PUT",
      "Unsupported request method.",
      405,
    );
    if (
      (path === "/users" || path === "/staff/create") &&
      req.method === "POST"
    ) {
      assertLicensed(await getLicense(actor,false));
      // Deterministic auth identity makes a network retry safe without storing a password.
      const owner = await read(actor, async (u) => {
        u.allow("users.manage");
        return u.actor;
      });
      check(owner.isOwner, "Only the shop owner may create staff.", 403);
      const email = text(b.login, 200).toLowerCase();
      check(
        /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email),
        "Staff login must be an email address.",
      );
      check(
        typeof b.password === "string" &&
          b.password.length >= 12 &&
          b.password.length <= 128,
        "Use a staff password of at least 12 characters.",
      );
      const phone=staffPhone(b.phone,true);
      const support = supportPolicy(b);
      await read(actor,async u=>{
        check(Array.isArray(b.permissions) && b.permissions.every((p:string)=>PERMISSIONS.includes(p)), 'Unknown staff permission.');
        check(Array.isArray(b.branchIds) && b.branchIds.length>0,'Assign at least one branch.');
        for(const branchId of b.branchIds) await u.get(`branches/${branchId}`);
      });
      const alias=await db().doc(phoneAliasPath(phone)).get();
      if(alias.exists) check(alias.get('shopId')===actor.shopId,'This staff phone is already assigned.',409);
      const key = req.get("Idempotency-Key") ?? b.requestKey;
      check(key, "A request key is required.");
      const uid = `staff-${hash([actor.shopId, key]).slice(0, 40)}`;
      check(!alias.exists || alias.get('uid')===uid,'This staff phone is already assigned.',409);
      check(money(b.discountLimitPercent??'0')<=10000,'Discount limit must be between 0 and 100 percent.');
      const fingerprint = hash([
        email,
        b.displayName,
        phone,
        b.permissions,
        b.branchIds,
        b.supportReadOnly??false,
        b.accessExpiresAtUtc??null,
      ]);
      const prior = await db().doc(`profiles/${uid}`).get();
      if (prior.exists)
        check(
          prior.get("provisionFingerprint") === fingerprint,
          "This staff request was already used for other values.",
          409,
        );
      try {
        await getAuth().createUser({
          uid,
          email,
          password: b.password,
          displayName: text(b.displayName, 120),
          emailVerified: false,
        });
      } catch (e: any) {
        check(
          e.code === "auth/uid-already-exists",
          "This staff email cannot be created. Use an unused email address.",
          409,
        );
        const user = await getAuth().getUser(uid);
        check(user.email === email, "Staff identity conflict.", 409);
      }
      await getAuth().setCustomUserClaims(uid, {
        invoraInviteShop: actor.shopId,
      });
      const safe = {
        ...support,
        login: email,
        phone,
        requiresPasswordChange:true,
        displayName: b.displayName,
        permissions: b.permissions.filter((p:string)=>p!=='ledger.adjust' && (p!=='lenden.collect' || b.lendenCollectionEnabled === true)),
        lendenCollectionEnabled: b.lendenCollectionEnabled === true,
        branchIds: b.branchIds,
        discountLimitPercent: String(b.discountLimitPercent ?? "0"),
        requiresInventoryApproval: b.requiresInventoryApproval === true,
      };
      check(
        money(safe.discountLimitPercent) <= 10000,
        "Discount limit must be between 0 and 100 percent.",
      );
      const result = await command(actor, key, path, safe, async (u) => {
        u.allow("users.manage");
        check(
          (safe.permissions ?? []).every((p: string) =>
            PERMISSIONS.includes(p),
          ),
          "Unknown staff permission.",
        );
        check(
          Array.isArray(safe.branchIds) && safe.branchIds.length > 0,
          "Assign at least one branch.",
        );
        for (const branchId of safe.branchIds)
          await u.get(`branches/${branchId}`);
        const profileRef = db().doc(`profiles/${uid}`),
          profile = await u.tx.get(profileRef);
        check(
          !profile.exists || profile.get("shopId") === actor.shopId,
          "Staff belongs to a different shop.",
          409,
        );
        await bindStaffPhone(u,uid,phone);
        const row = { ...safe, id: uid, email, isOwner: false, isActive: true };
        u.put(`members/${uid}`, row);
        u.tx.set(
          profileRef,
          {
            shopId: actor.shopId,
            email,
            provisionFingerprint: fingerprint,
            createdAtUtc: now(),
          },
          { merge: true },
        );
        return { id: uid };
      });
      res.json(result);
      return;
    }
    if (path.startsWith("/users/") && path.endsWith("/access")) {
      const result = await command(
        actor,
        req.get("Idempotency-Key"),
        path,
        b,
        async (u) => {
          u.allow("users.manage");
          check(
            u.actor.isOwner,
            "Only the owner may change staff access.",
            403,
          );
          const uid = path.split("/")[2],
            old = (await u.get(`members/${uid}`))!;
          check(
            !old.isOwner,
            "Owner access cannot be changed through staff controls.",
          );
          check(
            Array.isArray(b.permissions) &&
              b.permissions.every((p: string) => PERMISSIONS.includes(p)),
            "Unknown permission.",
          );
          for (const branchId of b.branchIds ?? [])
            await u.get(`branches/${branchId}`);
          check(
            money(b.discountLimitPercent ?? old.discountLimitPercent ?? "0") <=
              10000,
            "Discount limit must be between 0 and 100 percent.",
          );
          if(b.expectedRevision!==undefined) check(b.expectedRevision===old.revision,'Staff access changed. Reopen the staff member before saving.',409);
          check(Array.isArray(b.branchIds) && b.branchIds.length>0,'Assign at least one branch.');
          const phone=b.phone===undefined?String(old.phone??''):staffPhone(b.phone);
          await bindStaffPhone(u,uid,phone,String(old.phone??''));
          u.put(`members/${uid}`, {
            ...old,
            phone,
            displayName:b.displayName===undefined?old.displayName:text(b.displayName,120),
            ...(b.isActive === false && old.supportReadOnly && b.supportReadOnly !== false
              ? {supportReadOnly:true,accessExpiresAtUtc:old.accessExpiresAtUtc,accessExpiresAtMillis:old.accessExpiresAtMillis}
              : supportPolicy({...b,supportReadOnly:b.supportReadOnly ?? old.supportReadOnly,accessExpiresAtUtc:b.accessExpiresAtUtc ?? old.accessExpiresAtUtc})),
            permissions: b.permissions.filter((p:string)=>p!=='ledger.adjust' && (p!=='lenden.collect' || b.lendenCollectionEnabled === true)),
        lendenCollectionEnabled: b.lendenCollectionEnabled === true,
            branchIds: b.branchIds,
            isActive: b.isActive === true,
            discountLimitPercent: String(
              b.discountLimitPercent ?? old.discountLimitPercent ?? "0",
            ),
            requiresInventoryApproval: b.requiresInventoryApproval === true,
          });
          return { id: uid };
        },
      );
      res.json(result);
      return;
    }
    if (path.endsWith("/quote")) {
      res.json(await read(actor, (u) => postRoute(u, path, b, req.method)));
      return;
    }
    res.json(
      await command(actor, req.get("Idempotency-Key"), path, b, (u) =>
        postRoute(u, path, b, req.method),
      ),
    );
  } catch (e: any) {
    let ownerReviewId: string | undefined;
    if (e instanceof CollectionAccessDenied && signedInActor) {
      try {
        const review = await recordBlockedCollection(signedInActor, e, req.get('Idempotency-Key'));
        ownerReviewId = review.id;
      } catch {
        console.error('Could not record blocked collection review', {shopId: signedInActor.shopId, actorId: signedInActor.id});
      }
    }
    const status =
      e instanceof Problem
        ? e.status
        : String(e.code ?? "").startsWith("auth/")
          ? 401
          : 500;
    res.status(status).json({
      title:
        status === 500
          ? "Invora could not confirm this request. Check Pending actions before retrying."
          : e.message,
      detail: status === 500 ? undefined : e.message,
      ...(ownerReviewId ? {ownerReviewId, ownerNotified: true} : {}),
    });
    if (status === 500)
      console.error("Invora request failed", {
        name: e.name,
        code: e.code ?? "",
        message: String(e.message ?? "").replace(/Bearer\s+\S+/g, "[redacted]"),
      });
  }
});
