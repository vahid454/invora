import { verifiedLicenseOwner } from "./license-access.js";
import { licenseStatus } from "./licensing-policy.js";
import { randomBytes } from "node:crypto";
import QRCode from "qrcode";
import { db } from "./store.js";
import { ANNUAL_PLAN, licenseFromPayments } from "./licensing-policy.js";
import { check, hash, now, type Row } from "./core.js";

export function manualUpiDetails(config: Row): Row {
  check(
    config.manualPaymentsEnabled === true,
    "UPI QR payments are being set up.",
    503,
  );
  const upi = String(config.manualUpiId ?? "").trim(),
    name = String(config.manualPayeeName ?? "").trim();
  check(
    /^[a-zA-Z0-9._-]{2,100}@[a-zA-Z0-9.-]{2,40}$/.test(upi) &&
      name.length >= 2 &&
      name.length <= 100,
    "UPI recipient configuration needs attention.",
    503,
  );
  const fields = new URLSearchParams({
    pa: upi,
    pn: name,
    am: "499.00",
    cu: "INR",
    tn: "Invora annual shop license",
  });
  return {
    upiId: upi,
    payeeName: name,
    amount: ANNUAL_PLAN.amount,
    currency: "INR",
    upiUri: `upi://pay?${fields}`,
    verification: "Manual",
    price: "499.00",
  };
}
export function upiReference(input: unknown): string {
  check(typeof input === "string", "Enter the 12-digit UPI reference / UTR.");
  const value = input.trim().replace(/[ -]/g, "");
  check(
    /^\d{12}$/.test(value),
    "Enter the 12-digit UPI reference / UTR from your payment app.",
  );
  return value;
}
export async function manualPaymentQr(actor: Row, config: Row) {
  check(actor.isOwner, "Only the owner can purchase a shop license.", 403);
  const ownerEmail = await db().runTransaction((tx) =>
    verifiedLicenseOwner(tx, db().doc(`shops/${actor.shopId}`), config),
  );
  check(
    !licenseStatus(config, {}, {}, Date.now(), ownerEmail).complimentary,
    "This shop has complimentary access. No payment is required.",
    409,
  );
  const pending = await db()
    .doc(`shops/${actor.shopId}/subscriptions/manualPending`)
    .get();
  check(
    pending.get("status") !== "Pending",
    "Your UPI payment is awaiting review. Please do not pay again.",
    409,
  );
  const details = manualUpiDetails(config);
  const uri = new URL(details.upiUri);
  uri.searchParams.set("tr", "INVORA" + randomBytes(10).toString("hex"));
  details.upiUri = uri.toString();
  return {
    ...details,
    qrBase64: (
      await QRCode.toDataURL(details.upiUri, {
        width: 360,
        margin: 3,
        errorCorrectionLevel: "M",
      })
    ).split(",")[1],
  };
}
export async function submitManualClaim(
  actor: Row,
  key: unknown,
  input: Row,
  config: Row,
): Promise<Row> {
  check(actor.isOwner, "Only the owner can submit a license payment.", 403);
  const details = manualUpiDetails(config),
    reference = upiReference(input.reference);
  check(
    typeof key === "string" && /^[a-zA-Z0-9_-]{8,150}$/.test(key),
    "A stable payment request key is required.",
  );
  const id = hash([actor.shopId, "upi-license", key]).slice(0, 36),
    referenceId = hash([details.upiId.toLowerCase(), reference]);
  return db().runTransaction(async (tx) => {
    const root = db().doc(`shops/${actor.shopId}`),
      claim = root.collection("manualLicenseRequests").doc(id),
      index = db().doc(`platformManualClaims/${referenceId}`),
      slot = root.collection("subscriptions").doc("manualPending");
    const [member, shop, old, used, pending] = await tx.getAll(
      root.collection("members").doc(actor.id),
      root,
      claim,
      index,
      slot,
    );
    check(
      member.get("isOwner") === true &&
        member.get("isActive") === true &&
        !member.get("supportReadOnly"),
      "Only the active owner can submit a license payment.",
      403,
    );
    check(
      !shop.get("maintenance"),
      "Shop maintenance is in progress. Retry shortly.",
      503,
    );
    if (old.exists) {
      check(
        old.get("reference") === reference,
        "This request key already belongs to another payment.",
        409,
      );
      return old.data()!;
    }
    if (used.exists) {
      check(
        used.get("shopId") === actor.shopId,
        "This UPI reference has already been submitted. Contact support.",
        409,
      );
      return (
        await tx.get(
          root.collection("manualLicenseRequests").doc(used.get("claimId")),
        )
      ).data()!;
    }
    check(
      !pending.exists || pending.get("status") !== "Pending",
      "Your previous UPI payment is awaiting review. Check its status before paying again.",
      409,
    );
    const verifiedOwner = await verifiedLicenseOwner(tx, root, config);
    check(
      !licenseStatus(config, {}, {}, Date.now(), verifiedOwner).complimentary,
      "This shop has complimentary access. No payment is required.",
      409,
    );
    const row = {
      id,
      shopId: actor.shopId,
      ownerId: actor.id,
      shopName: shop.get("tradeName") ?? "Invora shop",
      reference,
      referenceId,
      amount: ANNUAL_PLAN.amount,
      currency: "INR",
      payeeName: details.payeeName,
      upiId: details.upiId,
      planId: ANNUAL_PLAN.id,
      status: "Pending",
      createdAtUtc: now(),
    };
    tx.create(claim, row);
    tx.create(index, {
      shopId: actor.shopId,
      shopName: row.shopName,
      claimId: id,
      reference,
      status: "Pending",
      amount: row.amount,
      createdAtUtc: row.createdAtUtc,
    });
    tx.set(slot, { claimId: id, status: "Pending", updatedAtUtc: now() });
    return row;
  });
}
/** Operator only: never register this function as a shop-facing route. Confirm bank receipt separately. */
export async function reviewManualClaim(
  shopId: string,
  claimId: string,
  decision: "Approve" | "Reject" | "Refunded",
  verification: Row,
): Promise<Row> {
  check(
    /^[a-f0-9]{32}$/.test(shopId) && /^[a-f0-9]{36}$/.test(claimId),
    "Choose a valid shop and claim.",
  );
  check(
    verification.operator && verification.reason?.trim(),
    "An operator and review reason are required.",
  );
  if (decision === "Approve")
    check(
      verification.confirmedReceived === true && verification.amount === 49900,
      "Confirm receipt of exactly INR 499 before approving.",
    );
  if (decision === "Refunded")
    check(
      verification.confirmedRefunded === true &&
        verification.refundReference?.trim(),
      "Confirm the external refund and enter its reference.",
    );
  return db().runTransaction(async (tx) => {
    const root = db().doc(`shops/${shopId}`),
      claim = root.collection("manualLicenseRequests").doc(claimId),
      receipt = root.collection("licensePayments").doc(`upi_${claimId}`);
    const [request, receipts, shop] = await Promise.all([
      tx.get(claim),
      tx.get(root.collection("licensePayments").limit(1001)),
      tx.get(root),
    ]);
    check(
      shop.exists && !shop.get("maintenance"),
      "Shop maintenance is in progress. Retry payment review shortly.",
      503,
    );
    check(request.exists, "Payment request not found.", 404);
    check(receipts.size <= 1000, "License history needs support review.", 409);
    const row = request.data()!,
      previous = receipts.docs.map((d) => ({ id: d.id, ...d.data() }) as Row);
    if (decision === "Approve")
      check(
        upiReference(verification.reference) === row.reference,
        "The bank reference does not match this request.",
      );
    const status =
      decision === "Approve"
        ? "Approved"
        : decision === "Reject"
          ? "Rejected"
          : "Refunded";
    if (row.status === status) return { status, duplicate: true };
    check(
      row.status !== "Refunded",
      "A refunded payment cannot activate another year.",
      409,
    );
    if (decision === "Reject")
      check(
        row.status === "Pending",
        "An approved payment cannot be rejected. Record an actual refund instead.",
        409,
      );
    if (decision === "Refunded")
      check(
        row.status === "Approved",
        "Only an approved payment can be marked refunded.",
        409,
      );
    let license: Row | undefined;
    if (decision !== "Reject") {
      const old = previous.find((p) => p.id === receipt.id);
      const payment = {
        id: receipt.id,
        claimId,
        orderId: `manual_${claimId}`,
        amount: 49900,
        currency: "INR",
        planId: ANNUAL_PLAN.id,
        method: "UPI-manual",
        mode: "live",
        status: decision === "Approve" ? "Captured" : "Refunded",
        paidAtUtc: old?.paidAtUtc ?? now(),
        confirmedAtUtc: now(),
        reference: row.reference,
        verifiedBy: verification.operator,
        ...(decision === "Refunded"
          ? { refundReference: verification.refundReference }
          : {}),
      };
      license = licenseFromPayments([
        ...previous.filter((p) => p.id !== receipt.id),
        payment,
      ]);
      tx.set(receipt, payment);
      tx.set(root.collection("subscriptions").doc("current"), {
        ...license,
        updatedAtUtc: now(),
      });
    }
    tx.update(claim, {
      status,
      reviewedAtUtc: now(),
      reviewedBy: verification.operator,
      reviewNote: verification.reason,
    });
    tx.update(db().doc(`platformManualClaims/${row.referenceId}`), {
      status,
      reviewedAtUtc: now(),
    });
    tx.set(root.collection("subscriptions").doc("manualPending"), {
      claimId,
      status,
      updatedAtUtc: now(),
    });
    tx.create(root.collection("licenseAudit").doc(), {
      action: `Manual${status}`,
      claimId,
      operator: verification.operator,
      reason: verification.reason,
      createdAtUtc: now(),
    });
    return {
      status,
      ...(license ? { expiresAtUtc: license.expiresAtUtc } : {}),
    };
  });
}
