import { verifiedLicenseOwner } from "./license-access.js";
import { manualPaymentQr, submitManualClaim } from "./licensing-manual.js";
import {
  createHash,
  createHmac,
  randomBytes,
  timingSafeEqual,
} from "node:crypto";
import {
  Router,
  json,
  raw,
  urlencoded,
  type Request,
  type Response,
} from "express";
import { getAuth } from "firebase-admin/auth";
import { db, context } from "./store.js";
import {
  ANNUAL_PLAN,
  licenseFromPayments,
  licenseStatus,
} from "./licensing-policy.js";
import { check, hash, now, Problem, type Row } from "./core.js";

export interface LicenseGateway {
  createOrder(body: Row): Promise<Row>;
  order(id: string): Promise<Row>;
  payment(id: string): Promise<Row>;
  orderPayments(id: string): Promise<Row[]>;
}
export class RazorpayGateway implements LicenseGateway {
  constructor(
    readonly keyId: string,
    private readonly secret: string,
  ) {}
  private async request(path: string, body?: Row): Promise<Row> {
    const response = await fetch(`https://api.razorpay.com/v1/${path}`, {
      method: body ? "POST" : "GET",
      headers: {
        Authorization: `Basic ${Buffer.from(`${this.keyId}:${this.secret}`).toString("base64")}`,
        "Content-Type": "application/json",
      },
      body: body ? JSON.stringify(body) : undefined,
      signal: AbortSignal.timeout(20000),
    });
    check(
      response.ok,
      "The payment provider could not confirm this request. Check license payment status before trying again.",
      502,
    );
    return response.json() as Promise<Row>;
  }
  createOrder(body: Row) {
    return this.request("orders", body);
  }
  order(id: string) {
    check(/^order_[a-zA-Z0-9]+$/.test(id), "Invalid payment order.");
    return this.request(`orders/${id}`);
  }
  payment(id: string) {
    check(/^pay_[a-zA-Z0-9]+$/.test(id), "Invalid payment identifier.");
    return this.request(`payments/${id}`);
  }
  async orderPayments(id: string) {
    check(/^order_[a-zA-Z0-9]+$/.test(id), "Invalid payment order.");
    return (await this.request(`orders/${id}/payments`)).items ?? [];
  }
}
const digest = (value: string) =>
  createHash("sha256").update(value).digest("hex");
export function verifySignature(
  body: Buffer | string,
  signature: unknown,
  secret: string,
) {
  check(
    typeof signature === "string" && /^[a-f0-9]{64}$/i.test(signature),
    "Invalid payment signature.",
    400,
  );
  check(
    timingSafeEqual(
      Buffer.from(signature, "hex"),
      createHmac("sha256", secret).update(body).digest(),
    ),
    "Payment signature verification failed.",
    400,
  );
}
const project = () => process.env.GCLOUD_PROJECT ?? "smartplaza-12656";
const publicBase = () => `https://invora-shop.web.app/api/v1/licensing`;
const cache = new Map<string, { value: string; expires: number }>();
async function secret(name: string) {
  if (process.env.FUNCTIONS_EMULATOR === "true" && process.env[name])
    return process.env[name]!;
  const prior = cache.get(name);
  if (prior && prior.expires > Date.now()) return prior.value;
  const { google } = await import("googleapis");
  const auth = await google.auth.getClient({
    scopes: ["https://www.googleapis.com/auth/cloud-platform"],
  });
  const result = await google
    .secretmanager({ version: "v1", auth })
    .projects.secrets.versions.access({
      name: `projects/${project()}/secrets/${name}/versions/latest`,
    });
  check(
    result.data.payload?.data,
    "Payment configuration needs attention.",
    503,
  );
  const value = Buffer.from(result.data.payload.data, "base64")
    .toString("utf8")
    .trim();
  cache.set(name, { value, expires: Date.now() + 300000 });
  return value;
}
export async function billingConfig(): Promise<Row> {
  return (await db().doc("platformBilling/config").get()).data() ?? {};
}
async function gateway(config: Row) {
  check(
    config.paymentsReady === true,
    "License payments are being set up. Contact Invora support.",
    503,
  );
  return new RazorpayGateway(
    config.keyId,
    await secret("INVORA_RAZORPAY_KEY_SECRET"),
  );
}
export async function getLicense(actor: Row, withHistory = true): Promise<Row> {
  const root = db().doc(`shops/${actor.shopId}`);
  const [config, shop, license, trial] = await Promise.all([
    billingConfig(),
    root.get(),
    root.collection("subscriptions").doc("current").get(),
    root.collection("subscriptions").doc("trial").get(),
  ]);
  const ownerEmail = await db().runTransaction((tx) =>
    verifiedLicenseOwner(tx, root, config),
  );
  const status = licenseStatus(
    config,
    license.data() ?? {},
    shop.data() ?? {},
    Date.now(),
    ownerEmail,
    trial.data() ?? {},
  );
  const history =
    actor.isOwner && withHistory
      ? (
          await root
            .collection("licensePayments")
            .orderBy("paidAtUtc", "desc")
            .limit(20)
            .get()
        ).docs.map((d) => ({ id: d.id, ...d.data() }))
      : [];
  const manualRequests =
    actor.isOwner && withHistory
      ? (
          await root
            .collection("manualLicenseRequests")
            .orderBy("createdAtUtc", "desc")
            .limit(10)
            .get()
        ).docs.map((d) => ({ id: d.id, ...d.data() }))
      : [];
  return {
    ...status,
    history,
    manualRequests,
    paymentsReady:
      status.paymentsReady &&
      (config.mode !== "test" ||
        !config.enabled ||
        config.testShopId === actor.shopId),
    mode:
      config.mode === "test" &&
      config.enabled &&
      config.testShopId !== actor.shopId
        ? "setup"
        : status.mode,
    manualPaymentsReady:
      !status.complimentary && config.manualPaymentsEnabled === true,
    canPay: actor.isOwner === true,
  };
}
export async function createLicenseOrder(
  actor: Row,
  key: unknown,
  client: LicenseGateway,
  config: Row,
): Promise<Row> {
  check(
    actor.isOwner,
    "Only the shop owner can purchase an Invora license.",
    403,
  );
  check(
    typeof key === "string" && /^[a-zA-Z0-9_-]{8,150}$/.test(key),
    "A stable payment request key is required.",
  );
  check(
    config.paymentsReady === true,
    "License payments are not configured.",
    503,
  );
  check(
    ["live", "test"].includes(config.mode) &&
      String(config.keyId).startsWith(`rzp_${config.mode}_`),
    "Payment mode configuration does not match.",
    503,
  );
  check(
    !config.enabled ||
      config.mode === "live" ||
      config.testShopId === actor.shopId,
    "Live payments are required before licensing is enforced.",
    503,
  );
  const intentId = hash([actor.shopId, key]).slice(0, 36),
    ref = db().doc(`shops/${actor.shopId}/licenseOrders/${intentId}`);
  const reservation: Row = await db().runTransaction(async (tx) => {
    const [member, prior, shop] = await tx.getAll(
      db().doc(`shops/${actor.shopId}/members/${actor.id}`),
      ref,
      db().doc(`shops/${actor.shopId}`),
    );
    check(
      !shop.get("maintenance"),
      "Shop maintenance is in progress. Retry shortly.",
      503,
    );
    check(
      member.get("isOwner") === true &&
        member.get("isActive") === true &&
        !member.get("supportReadOnly"),
      "Only the active owner can purchase a license.",
      403,
    );
    const verifiedOwner = await verifiedLicenseOwner(
      tx,
      db().doc(`shops/${actor.shopId}`),
      config,
    );
    check(
      !licenseStatus(config, {}, {}, Date.now(), verifiedOwner).complimentary,
      "This shop has complimentary access. No payment is required.",
      409,
    );
    if (prior.exists) {
      check(
        prior.get("mode") === config.mode,
        "Start a new checkout for this payment mode.",
      );
      return { fresh: false, ...prior.data() };
    }
    const row = {
      id: intentId,
      shopId: actor.shopId,
      ownerId: actor.id,
      amount: ANNUAL_PLAN.amount,
      currency: "INR",
      planId: ANNUAL_PLAN.id,
      mode: config.mode,
      keyId: config.keyId,
      status: "Creating",
      createdAtUtc: now(),
    };
    tx.create(ref, row);
    return { fresh: true, ...row };
  });
  let orderId = reservation.orderId;
  if (!orderId) {
    check(
      reservation.fresh,
      "An earlier checkout is still being confirmed. Refresh payment status before starting another.",
      409,
    );
    const order = await client.createOrder({
      amount: ANNUAL_PLAN.amount,
      currency: "INR",
      receipt: intentId,
      notes: {
        invoraIntent: intentId,
        invoraShop: actor.shopId,
        plan: ANNUAL_PLAN.id,
      },
    });
    check(
      order.id &&
        order.amount === ANNUAL_PLAN.amount &&
        order.currency === "INR" &&
        order.receipt === intentId,
      "Payment provider returned an unexpected order.",
      502,
    );
    orderId = order.id;
    await ref.update({ orderId, status: "Created" });
  }
  const token = randomBytes(32).toString("hex");
  await ref.update({
    checkoutTokenHash: digest(token),
    checkoutExpiresAtUtc: new Date(Date.now() + 30 * 60000).toISOString(),
  });
  return {
    id: intentId,
    orderId,
    amount: ANNUAL_PLAN.amount,
    currency: "INR",
    mode: config.mode,
    checkoutUrl: `${publicBase()}/checkout/${intentId}?shop=${actor.shopId}&token=${token}`,
  };
}
export function checkedPayment(payment: Row, order: Row, intent: Row) {
  check(
    payment.order_id === order.id &&
      order.id === (intent.orderId ?? order.id) &&
      order.receipt === intent.id &&
      order.notes?.invoraShop === intent.shopId &&
      order.notes?.invoraIntent === intent.id,
    "Payment belongs to a different license order.",
    400,
  );
  check(
    payment.amount === ANNUAL_PLAN.amount &&
      order.amount === ANNUAL_PLAN.amount &&
      payment.currency === "INR" &&
      order.currency === "INR",
    "License payment amount or currency does not match.",
    400,
  );
  const refunded =
    payment.status === "refunded" &&
    Number(payment.amount_refunded) >= ANNUAL_PLAN.amount;
  check(
    refunded ||
      (payment.status === "captured" &&
        payment.captured === true &&
        order.status === "paid"),
    "Payment is not yet captured. Refresh license status after confirmation.",
    409,
  );
  return refunded ? "Refunded" : "Captured";
}
export async function settleLicensePayment(
  client: LicenseGateway,
  paymentId: string,
  orderId: string,
  config: Row,
  source: "callback" | "webhook" | "reconcile" = "reconcile",
): Promise<Row> {
  const [payment, order] = await Promise.all([
    client.payment(paymentId),
    client.order(orderId),
  ]);
  check(
    payment.id === paymentId && order.id === orderId,
    "Payment identifiers do not match.",
    400,
  );
  const intentId = String(order.notes?.invoraIntent ?? ""),
    shopId = String(order.notes?.invoraShop ?? "");
  check(
    /^[a-f0-9]{36}$/.test(intentId) && /^[a-f0-9]{32}$/.test(shopId),
    "Unknown Invora payment order.",
  );
  return db().runTransaction(async (tx) => {
    const root = db().doc(`shops/${shopId}`),
      intentRef = root.collection("licenseOrders").doc(intentId),
      receiptRef = root.collection("licensePayments").doc(paymentId);
    const [intent, receipts, shop] = await Promise.all([
      tx.get(intentRef),
      tx.get(root.collection("licensePayments").limit(1001)),
      tx.get(root),
    ]);
    check(
      shop.exists && !shop.get("maintenance"),
      "Shop maintenance is in progress. Retry payment confirmation shortly.",
      503,
    );
    check(
      intent.exists &&
        intent.get("mode") === config.mode &&
        intent.get("keyId") === config.keyId,
      "Payment mode or order configuration changed. Contact support.",
      409,
    );
    check(receipts.size <= 1000, "License history needs support review.", 409);
    const state = checkedPayment(payment, order, intent.data()!);
    const previous = receipts.docs.map(
        (d) => ({ id: d.id, ...d.data() }) as Row,
      ),
      same = previous.find((r) => r.orderId === orderId);
    check(
      !same || same.id === paymentId,
      "A different captured payment already settled this order.",
      409,
    );
    const old = previous.find((r) => r.id === paymentId);
    // A delayed captured event must not resurrect a refunded entitlement.
    if (old?.status === "Refunded" && state === "Captured")
      return { status: "Refunded", mode: config.mode, duplicate: true };
    if (config.mode === "test" && state === "Captured" && source === "webhook")
      tx.set(
        db().doc("platformBilling/config"),
        { testWebhookVerifiedAtUtc: now() },
        { merge: true },
      );
    if (old?.status === state)
      return { status: state, mode: config.mode, duplicate: true };
    const capturedTime = Number(payment.created_at) * 1000;
    check(
      Number.isFinite(capturedTime) && capturedTime > 0,
      "Payment date is unavailable.",
      502,
    );
    const row = {
      id: paymentId,
      orderId,
      intentId,
      amount: ANNUAL_PLAN.amount,
      currency: "INR",
      status: state,
      mode: config.mode,
      planId: ANNUAL_PLAN.id,
      paidAtUtc: old?.paidAtUtc ?? now(),
      providerCreatedAtUtc: new Date(capturedTime).toISOString(),
      confirmedAtUtc: now(),
      method: payment.method ?? "gateway",
    };
    const license = licenseFromPayments([
      ...previous.filter((r) => r.id !== paymentId),
      row,
    ]);
    tx.set(receiptRef, row);
    tx.update(intentRef, { orderId, status: state, paymentId });
    if (config.mode === "live")
      tx.set(root.collection("subscriptions").doc("current"), {
        ...license,
        updatedAtUtc: now(),
      });
    tx.create(root.collection("licenseAudit").doc(), {
      action: state,
      paymentId,
      orderId,
      mode: config.mode,
      createdAtUtc: now(),
    });
    return {
      status: state,
      mode: config.mode,
      expiresAtUtc: config.mode === "live" ? license.expiresAtUtc : null,
    };
  });
}
export async function reconcileLicenses(
  actor: Row,
  client: LicenseGateway,
  config: Row,
) {
  check(actor.isOwner, "Only the owner can refresh license payments.", 403);
  const orders = await db()
    .collection(`shops/${actor.shopId}/licenseOrders`)
    .orderBy("createdAtUtc", "desc")
    .limit(5)
    .get();
  for (const doc of orders.docs) {
    const row = doc.data();
    if (!row.orderId || row.mode !== config.mode || row.status === "Refunded")
      continue;
    const payments = await client.orderPayments(row.orderId);
    for (const payment of payments)
      if (payment.status === "captured" || payment.status === "refunded")
        await settleLicensePayment(client, payment.id, row.orderId, config);
  }
  return getLicense(actor);
}
const escaped = (s: unknown) =>
  String(s ?? "").replace(
    /[&<>"']/g,
    (c) =>
      ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[
        c
      ]!,
  );
function page(res: Response, title: string, content: string) {
  res
    .set({
      "Content-Type": "text/html; charset=utf-8",
      "Cache-Control": "no-store",
      "Referrer-Policy": "no-referrer",
      "X-Content-Type-Options": "nosniff",
      "Content-Security-Policy":
        "default-src 'none'; style-src 'unsafe-inline'; script-src https://checkout.razorpay.com; frame-src https://api.razorpay.com https://checkout.razorpay.com; form-action https://api.razorpay.com https://smartplaza-12656.web.app https://invora-shop.web.app; img-src https: data:; connect-src https://api.razorpay.com https://checkout.razorpay.com; base-uri 'none'; frame-ancestors 'none'",
    })
    .send(
      `<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>${escaped(title)} · Invora</title><style>body{font:16px system-ui;background:#f4f7f5;color:#183a38;margin:0;padding:28px}main{max-width:480px;margin:8vh auto;background:white;padding:28px;border-radius:24px}h1{font-size:28px}button,a{display:inline-block;background:#187b70;color:white;border:0;border-radius:12px;padding:14px 20px;text-decoration:none;font:inherit}.muted{color:#617370}small{line-height:1.6}</style><main><strong>INVORA</strong><h1>${escaped(title)}</h1>${content}</main></html>`,
    );
}
export const licensingRouter = Router();
licensingRouter.post(
  "/webhook",
  raw({ type: "application/json", limit: "256kb" }),
  async (req, res) => {
    try {
      const config = await billingConfig();
      check(config.paymentsReady === true, "Payments not configured.", 503);
      const bytes = Buffer.isBuffer((req as any).rawBody)
        ? (req as any).rawBody
        : Buffer.isBuffer(req.body)
          ? req.body
          : Buffer.alloc(0);
      verifySignature(
        bytes,
        req.get("x-razorpay-signature"),
        await secret("INVORA_RAZORPAY_WEBHOOK_SECRET"),
      );
      const event = JSON.parse(bytes.toString("utf8"));
      if (
        ["payment.captured", "order.paid", "payment.refunded"].includes(
          event.event,
        )
      ) {
        const p = event.payload?.payment?.entity;
        check(p?.id && p?.order_id, "Payment event is incomplete.");
        await settleLicensePayment(
          await gateway(config),
          p.id,
          p.order_id,
          config,
          "webhook",
        );
      }
      res.json({ received: true });
    } catch (e) {
      failure(res, e);
    }
  },
);
licensingRouter.get("/checkout/:intent", async (req, res) => {
  try {
    const shop = String(req.query.shop ?? ""),
      intent = String(req.params.intent),
      token = String(req.query.token ?? "");
    check(
      /^[a-f0-9]{32}$/.test(shop) &&
        /^[a-f0-9]{36}$/.test(intent) &&
        /^[a-f0-9]{64}$/.test(token),
      "Invalid checkout link.",
    );
    const row = (
      await db().doc(`shops/${shop}/licenseOrders/${intent}`).get()
    ).data();
    check(
      row &&
        row.checkoutTokenHash === digest(token) &&
        Date.parse(row.checkoutExpiresAtUtc) > Date.now(),
      "Checkout expired. Return to Invora and start checkout again.",
      410,
    );
    const config = await billingConfig();
    check(
      config.paymentsReady &&
        row.mode === config.mode &&
        row.keyId === config.keyId,
      "Payment setup changed. Return to Invora.",
      409,
    );
    check(
      row.status === "Created",
      "This checkout has already been processed. Return to Invora and refresh the license.",
      409,
    );
    check(!(await getLicense({shopId:shop,id:row.ownerId,isOwner:true},false)).complimentary,'This shop has complimentary access. No payment is required.',409);
    page(
      res,
      "₹499 for one year",
      `<p>One Invora shop · 12 months · No automatic renewal.</p><p class="muted">${row.mode === "test" ? "TEST MODE — this payment will not activate a live license." : "Secure checkout powered by Razorpay."}</p><form action="https://api.razorpay.com/v1/checkout/embedded" method="post"><input type="hidden" name="amount" value="49900"><input type="hidden" name="currency" value="INR"><input type="hidden" name="key_id" value="${escaped(config.keyId)}"><input type="hidden" name="order_id" value="${escaped(row.orderId)}"><input type="hidden" name="name" value="Invora"><input type="hidden" name="description" value="Annual shop license"><input type="hidden" name="callback_url" value="${publicBase()}/callback"><button type="submit">Continue to secure payment</button></form><p><small>Activation follows server confirmation of a captured payment. Return to License &amp; renewal and tap Refresh payment status if this window closes.</small></p>`,
    );
  } catch (e) {
    failure(res, e);
  }
});
licensingRouter.post(
  "/callback",
  urlencoded({ extended: false, limit: "16kb" }),
  json({ limit: "16kb" }),
  async (req, res) => {
    try {
      const config = await billingConfig(),
        b = req.body ?? {},
        order = String(b.razorpay_order_id ?? ""),
        payment = String(b.razorpay_payment_id ?? "");
      verifySignature(
        `${order}|${payment}`,
        b.razorpay_signature,
        await secret("INVORA_RAZORPAY_KEY_SECRET"),
      );
      const result = await settleLicensePayment(
        await gateway(config),
        payment,
        order,
        config,
        "callback",
      );
      page(
        res,
        result.mode === "test"
          ? "Test payment verified"
          : result.status === "Refunded"
            ? "Payment refunded"
            : "License activated",
        `<p>${result.mode === "test" ? "Test payments do not activate live shop access." : "Return to Invora and refresh your license status."}</p><a href="https://invora-shop.web.app/">Open Invora</a>`,
      );
    } catch (e) {
      failure(res, e);
    }
  },
);
licensingRouter.use(json({ limit: "16kb" }));
licensingRouter.use(async (req, res) => {
  try {
    const token = req.get("authorization")?.match(/^Bearer (.+)$/)?.[1];
    check(token, "Sign in to Invora.", 401);
    const identity = await getAuth().verifyIdToken(token, true);
    check(identity.email_verified, "Verify your email first.", 403);
    const actor = await context(identity.uid);
    if (req.method === "GET" && req.path === "/status") {
      res.json(await getLicense(actor));
      return;
    }
    if (req.method === "GET" && req.path === "/manual-qr") {
      res.json(await manualPaymentQr(actor, await billingConfig()));
      return;
    }
    if (req.method === "POST" && req.path === "/manual-claims") {
      res.json(
        await submitManualClaim(
          actor,
          req.get("Idempotency-Key") ?? req.body?.requestKey,
          req.body ?? {},
          await billingConfig(),
        ),
      );
      return;
    }
    if (req.method === "POST" && req.path === "/orders") {
      const config = await billingConfig();
      check(
        !config.enabled ||
          config.mode !== "test" ||
          config.testShopId === actor.shopId,
        "Razorpay setup is not available for this shop.",
        503,
      );
      res.json(
        await createLicenseOrder(
          actor,
          req.get("Idempotency-Key") ?? req.body?.requestKey,
          await gateway(config),
          config,
        ),
      );
      return;
    }
    if (req.method === "POST" && req.path === "/reconcile") {
      const config = await billingConfig();
      res.json(await reconcileLicenses(actor, await gateway(config), config));
      return;
    }
    check(false, "License route not found.", 404);
  } catch (e) {
    failure(res, e);
  }
});
function failure(res: Response, error: unknown) {
  const e = error as Problem;
  const status = e instanceof Problem ? e.status : 500;
  res.status(status).json({
    title:
      status === 500
        ? "Payment confirmation is temporarily unavailable. Refresh license status before retrying."
        : e.message,
  });
}
