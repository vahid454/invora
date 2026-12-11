import { check, filtered, page, type Row } from "./core.js";
import type { UnitOfWork } from "./store.js";
import { presentationDate } from "./date-presentation.js";

// Only business-display fields enter audit history. Credentials, tokens, bank
// details, command bodies and integration configuration are never copied.
const fields: Record<string, string> = {
  legalName: "Shop name",
  address: "Address",
  gstin: "GSTIN",
  hsn: "HSN",
  name: "Name",
  displayName: "Name",
  phone: "Phone",
  alternatePhone: "Alternate phone",
  description: "Description",
  brand: "Brand",
  model: "Model",
  category: "Category",
  color: "Colour",
  ram: "RAM",
  storage: "Storage",
  imei1: "IMEI 1",
  imei2: "IMEI 2",
  serial: "Serial",
  quantity: "Quantity",
  sellingPrice: "Selling price",
  cost: "Purchase cost",
  number: "Reference",
  businessDate: "Original date",
  amount: "Amount",
  total: "Total",
  discount: "Discount",
  debit: "Given / due",
  credit: "Received / applied",
  netBalance: "Balance",
  note: "Note",
  notes: "Notes",
  reason: "Reason",
  status: "Status",
  safetyStatus: "Contact status",
  safetyReason: "Contact reason",
  kind: "Type",
  promiseDate: "Promise date",
  nextContactDate: "Next contact",
  isActive: "Active",
  isReversed: "Reversed",
  method: "Payment method",
  direction: "Direction",
  permissions: "Permissions",
  branchIds: "Branches",
  lendenCollectionEnabled: "Existing LenDen collection",
  discountLimitPercent: "Discount limit",
  requiresInventoryApproval: "Stock approval required",
};
const names: Record<string, string> = {
  config: "Shop settings",
  accounts: "Customer balance",
  parties: "Customer / supplier",
  products: "Product model",
  units: "Device",
  balances: "Stock",
  sales: "Invoice",
  payments: "Payment",
  ledger: "LenDen entry",
  followups: "Note / promise",
  corrections: "Correction",
  members: "Team member",
  expenses: "Expense",
  approvals: "Review request",
  purchases: "Purchase",
  creditNotes: "Return",
  financeSettlements: "Finance receipt",
  dailyClosings: "Daily closing",
};
const value = (v: unknown, key?: string): string =>
  key && ["businessDate", "promiseDate", "nextContactDate"].includes(key) && v
    ? presentationDate(v)
    : key === "method" && v
      ? ((
          {
            1: "Cash",
            2: "UPI",
            3: "Card",
            4: "Bank transfer",
            5: "Cheque",
            6: "Other",
          } as Row
        )[String(v)] ?? String(v))
      : v == null
        ? "—"
        : (typeof v === "object" ? JSON.stringify(v) : String(v)).slice(
            0,
            2000,
          );
export function activityChange(
  path: string,
  before: Row | null | undefined,
  after: Row,
): Row | null {
  const collection = path.split("/")[0];
  if (!names[collection]) return null;
  const changes = Object.entries(fields)
    .filter(
      ([k]) =>
        JSON.stringify(before?.[k]) !== JSON.stringify(after[k]) &&
        (before?.[k] !== undefined || after[k] !== undefined),
    )
    .map(([k, label]) => ({
      field: k,
      label,
      before: value(before?.[k], k),
      after: value(after[k], k),
    }));
  if (!changes.length) return null;
  const subject =
    after._auditSubject ??
    after.name ??
    after.displayName ??
    after.number ??
    after.description ??
    after.partyName ??
    after.customerName ??
    after.imei1 ??
    after.serial ??
    names[collection];
  return {
    collection,
    recordId: after.id ?? path.split("/")[1],
    operation: before ? "Updated" : "Added",
    subject: String(subject),
    changes: changes.slice(0, 30),
  };
}
export function activityTitle(route: string): string {
  const p = route.split("/").filter(Boolean);
  if (p[0] === "lenden")
    return p.includes("corrections")
      ? "Corrected LenDen entry"
      : p.includes("note")
        ? "Updated entry note"
        : p[1] === "followups"
          ? p[2]
            ? "Updated note"
            : "Added note / promise"
          : "Recorded LenDen";
  return (
    (
      {
        sales: "Invoice activity",
        payments: "Payment activity",
        products: "Product details",
        inventory: "Stock activity",
        customers: "Customer activity",
        users: "Staff access",
        staff: "Staff account",
        purchases: "Purchase activity",
        settings: "Shop settings",
        expenses: "Expense activity",
        approvals: "Owner review",
        repairs: "Repair activity",
        finance: "Finance activity",
      } as Row
    )[p[0]] ?? "Shop activity"
  );
}
export async function activityGet(
  u: UnitOfWork,
  path: string,
  q: Row,
): Promise<Row> {
  check(u.actor.isOwner, "Only the owner can review team activity.", 403);
  const members = await u.list("members"),
    events = filtered(await u.list("audit"), { branchId: q.branchId });
  if (path === "/staff-activity")
    return {
      items: members
        .map((m) => {
          const rows = events
            .filter((e) => e.actorId === m.id)
            .sort((a, b) =>
              String(b.createdAtUtc).localeCompare(String(a.createdAtUtc)),
            );
          return {
            id: m.id,
            name: m.displayName ?? m.login ?? "Team member",
            role: m.isOwner ? "Owner" : (m.roleName ?? "Staff"),
            isActive: m.isActive !== false,
            count: rows.length,
            lastActivity: rows[0]?.createdAtUtc ?? null,
          };
        })
        .sort(
          (a, b) =>
            Number(b.role === "Owner") - Number(a.role === "Owner") ||
            a.name.localeCompare(b.name),
        ),
    };
  const rows: Row[] = filtered(events, q)
    .filter(
      (e) =>
        (!q.actorId || e.actorId === q.actorId) &&
        (!q.from || String(e.createdAtUtc).slice(0, 10) >= q.from) &&
        (!q.to || String(e.createdAtUtc).slice(0, 10) <= q.to),
    )
    .map((e) => ({
      ...e,
      title: e.title ?? activityTitle(e.action ?? ""),
      actorName:
        e.actorName ??
        members.find((m) => m.id === e.actorId)?.displayName ??
        "Former team member",
      legacyDetails: !e.changes?.length,
    }));
  rows.sort((a, b) =>
    String(b.createdAtUtc).localeCompare(String(a.createdAtUtc)),
  );
  return page(rows, q);
}
