import { check, type Row } from "./core.js";
export const SUPPORT_READ_PERMISSIONS = [
  "inventory.view",
  "sales.view",
  "customers.view",
  "repairs.view",
];
export function supportPolicy(body: Row, clock = Date.now()): Row {
  if (body.supportReadOnly !== true)
    return {
      supportReadOnly: false,
      accessExpiresAtUtc: null,
      accessExpiresAtMillis: null,
    };
  const expires = Date.parse(body.accessExpiresAtUtc);
  check(
    Number.isFinite(expires) &&
      expires > clock &&
      expires <= clock + 24 * 3600000 + 60000,
    "Support access must expire within 24 hours.",
  );
  check(
    Array.isArray(body.permissions) &&
      body.permissions.length > 0 &&
      body.permissions.every((p: string) =>
        SUPPORT_READ_PERMISSIONS.includes(p),
      ),
    "Temporary support permits selected read-only views only.",
  );
  return {
    supportReadOnly: true,
    accessExpiresAtUtc: new Date(expires).toISOString(),
    accessExpiresAtMillis: expires,
  };
}
export function activeAccess(member: Row, clock = Date.now()) {
  if (member.accessExpiresAtUtc)
    check(
      Number.isFinite(Date.parse(member.accessExpiresAtUtc)) &&
        Date.parse(member.accessExpiresAtUtc) > clock,
      "Temporary access expired. Ask the owner for a new approval.",
      403,
    );
}
