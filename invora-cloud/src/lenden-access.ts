import { check, type Row } from "./core.js";
export function canCreateLenDen(actor: Row): boolean {
  const p: string[] = actor.permissions ?? [];
  return (
    actor.isOwner === true ||
    (["payments.create", "customers.view"].every((code) => p.includes(code)) &&
      (p.includes("lenden.create") || p.includes("sales.create")))
  );
}
export function requireLenDenOwner(
  actor: Row,
  action = "change existing LenDen",
): void {
  check(
    actor.isOwner,
    `Only the owner may ${action}. Staff can view existing LenDen and create new entries.`,
    403,
  );
}

export function canCollectLenDen(actor: Row): boolean {
  return actor.isOwner === true || (actor.lendenCollectionEnabled === true &&
    ['lenden.collect','payments.create','customers.view','customers.credit.view'].every(p => actor.permissions?.includes(p)));
}
export function canFollowUpLenDen(actor: Row): boolean {
  return actor.isOwner === true || ['customers.manage','customers.credit.view'].every(p => actor.permissions?.includes(p));
}
