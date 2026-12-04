import { check, type Row } from "./core.js";
export const ANNUAL_PLAN = {
  id: "invora-annual-inr-499",
  name: "Invora Annual",
  amount: 49900,
  currency: "INR",
  price: "499.00",
  months: 12,
};
export function addLicenseYear(iso: string): string {
  const d = new Date(iso);
  check(Number.isFinite(d.getTime()), "Invalid license date.");
  const month = d.getUTCMonth(),
    day = d.getUTCDate();
  d.setUTCDate(1);
  d.setUTCFullYear(d.getUTCFullYear() + 1);
  d.setUTCMonth(month);
  const last = new Date(
    Date.UTC(d.getUTCFullYear(), month + 1, 0),
  ).getUTCDate();
  d.setUTCDate(Math.min(day, last));
  return d.toISOString();
}
export function licenseFromPayments(payments: Row[]): Row {
  let expires: string | null = null;
  const valid = payments
    .filter((p) => p.status === "Captured" && p.mode === "live")
    .sort(
      (a, b) =>
        String(a.paidAtUtc).localeCompare(String(b.paidAtUtc)) ||
        a.id.localeCompare(b.id),
    );
  for (const p of valid)
    expires = addLicenseYear(
      expires && expires > p.paidAtUtc ? expires : p.paidAtUtc,
    );
  return {
    planId: ANNUAL_PLAN.id,
    expiresAtUtc: expires,
    paidYears: valid.length,
  };
}
export function freeOwnerEmails(config: Row): Set<string> {
  return new Set(
    (Array.isArray(config.freeOwnerEmails) ? config.freeOwnerEmails : [])
      .filter(
        (e: unknown) =>
          typeof e === "string" && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(e.trim()),
      )
      .map((e: string) => e.trim().toLowerCase()),
  );
}
export function accessDate(value: unknown): number {
  if (typeof value === "string") return Date.parse(value);
  if (value && typeof (value as any).toDate === "function")
    return (value as any).toDate().getTime();
  if (value && typeof (value as any)._seconds === "number")
    return (
      (value as any)._seconds * 1000 +
      Number((value as any)._nanoseconds ?? 0) / 1000000
    );
  return NaN;
}
function graceDate(config: Row, shop: Row) {
  return config.enabled === true &&
    accessDate(shop.createdAtUtc) < accessDate(config.enforceFromUtc)
    ? accessDate(config.existingGraceUntilUtc)
    : NaN;
}
export function extendTrialUntil(
  config: Row,
  license: Row,
  shop: Row,
  trial: Row,
  days: number,
  clock = Date.now(),
): string {
  check(
    Number.isInteger(days) && days >= 1 && days <= 365,
    "Choose 1 to 365 extra trial days.",
  );
  const dates = [
    clock,
    accessDate(license.expiresAtUtc),
    graceDate(config, shop),
    trial.enabled === false ? NaN : accessDate(trial.trialUntilUtc),
  ].filter(Number.isFinite);
  return new Date(Math.max(...dates) + days * 86400000).toISOString();
}
export function licenseStatus(
  config: Row = {},
  license: Row = {},
  shop: Row = {},
  clock = Date.now(),
  verifiedOwnerEmail?: string,
  trial: Row = {},
): Row {
  const enabled = config.enabled === true,
    expires = accessDate(license.expiresAtUtc),
    grace = graceDate(config, shop),
    extraTrial =
      trial.enabled === false ? NaN : accessDate(trial.trialUntilUtc);
  const complimentary =
    !!verifiedOwnerEmail &&
    freeOwnerEmails(config).has(verifiedOwnerEmail.trim().toLowerCase());
  const active = Number.isFinite(expires) && expires > clock,
    inGrace = Number.isFinite(grace) && grace > clock,
    inTrial = Number.isFinite(extraTrial) && extraTrial > clock;
  const accessEnd = Math.max(
    clock,
    ...[expires, grace, extraTrial].filter(Number.isFinite),
  );
  const status = complimentary
    ? "Complimentary"
    : active
      ? "Active"
      : !enabled
        ? "Setup"
        : inTrial && (!inGrace || extraTrial > grace)
          ? "Trial"
          : inGrace
            ? "Grace"
            : license.expiresAtUtc || trial.trialUntilUtc
              ? "Expired"
              : "PaymentRequired";
  return {
    ...ANNUAL_PLAN,
    status,
    complimentary,
    enforced: enabled,
    writeAllowed: !enabled || complimentary || active || inGrace || inTrial,
    expiresAtUtc: license.expiresAtUtc ?? null,
    graceUntilUtc:
      inGrace && !complimentary ? new Date(grace).toISOString() : null,
    trialUntilUtc: Number.isFinite(extraTrial)
      ? new Date(extraTrial).toISOString()
      : null,
    accessUntilUtc: complimentary ? null : new Date(accessEnd).toISOString(),
    daysRemaining: complimentary
      ? null
      : Math.max(0, Math.ceil((accessEnd - clock) / 86400000)),
    paymentsReady:
      !complimentary &&
      config.paymentsReady === true &&
      /^rzp_(live|test)_/.test(config.keyId ?? ""),
    mode: config.mode ?? "setup",
    supportEmail: "vahidmansuri702@gmail.com",
    autoRenew: false,
  };
}
export function assertLicensed(status: Row) {
  check(
    status.writeAllowed,
    "Your Invora license needs renewal. Shop records remain available to view and export. Ask the owner to open Workspace → License & renewal.",
    402,
  );
}
