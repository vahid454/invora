import { decimal, money, type Row } from "./core.js";
import type { Grid } from "./workbook-business.js";

/** A reporting projection only; historical receipts never become new cash movements. */
export function ledgerWorkbookGrids(snap: Row): Record<string, Grid> {
  const c = snap.collections ?? {},
    parties: Row[] = c.parties ?? [],
    entries: Row[] = c.ledger ?? [],
    accounts: Row[] = c.accounts ?? [];
  const partyMap = new Map(
    parties.filter((p) => p.type === "Customer").map((p) => [p.id, p]),
  );
  const branch = (id: string) =>
    (c.branches ?? []).find((b: Row) => b.id === id)?.name ?? id;
  const active = new Set([
    ...entries.map((e) => e.partyId),
    ...accounts
      .filter((a) => money(a.netBalance, true) !== 0)
      .map((a) => a.partyId),
  ]);
  const people = [...partyMap.values()]
    .filter((p) => active.has(p.id))
    .sort(
      (a, b) =>
        String(a.name).localeCompare(String(b.name)) ||
        String(a.id).localeCompare(String(b.id)),
    );
  const label = (p: Row) => `${p.name} · ${p.phone || "No phone"}`;
  const labels = new Map<string, number>();
  people.forEach((p) => labels.set(label(p), (labels.get(label(p)) ?? 0) + 1));
  const customerIndex: Grid = [
    [
      "Choose customer",
      "Customer ID",
      "Customer",
      "Phone",
      "Address",
      "Current net balance INR",
      "Contact status",
    ],
  ];
  for (const p of people)
    customerIndex.push([
      label(p) + (labels.get(label(p))! > 1 ? ` · ${p.id}` : ""),
      p.id,
      p.name,
      String(p.phone ?? ""),
      p.address ?? "",
      Number(
        decimal(
          accounts
            .filter((a) => a.partyId === p.id)
            .reduce((n, a) => n + money(a.netBalance, true), 0),
        ),
      ),
      p.safetyStatus ?? "Clear",
    ]);
  const ordered = entries
    .filter((e) => partyMap.has(e.partyId))
    .sort(
      (a, b) =>
        String(a.businessDate ?? "").localeCompare(
          String(b.businessDate ?? ""),
        ) ||
        String(a.createdAtUtc ?? "").localeCompare(
          String(b.createdAtUtc ?? ""),
        ) ||
        Number(a.recordedOrder ?? 0) - Number(b.recordedOrder ?? 0) ||
        String(a.id).localeCompare(String(b.id)),
    );
  const running = new Map<string, number>(),
    byBranch = new Map<string, number>();
  const trace: Grid = [
    [
      "Date",
      "Customer",
      "Phone",
      "Movement",
      "Give / added INR",
      "Receive / reduced INR",
      "Running all branches INR",
      "Reference",
      "Note",
      "Branch",
      "Customer ID",
      "Original source INR",
      "Historical receipts INR",
      "Running branch INR",
      "Entry ID",
    ],
  ];
  for (const e of ordered) {
    const p = partyMap.get(e.partyId)!,
      debit = money(e.debit ?? "0"),
      credit = money(e.credit ?? "0"),
      key = JSON.stringify([e.partyId, e.branchId]);
    running.set(e.partyId, (running.get(e.partyId) ?? 0) + debit - credit);
    byBranch.set(key, (byBranch.get(key) ?? 0) + debit - credit);
    const original = e.sourceOriginalAmount,
      received = e.sourceReceivedAmount;
    const kind =
      original != null
        ? "Opening / old due"
        : String(e.kind ?? (debit > 0 ? "Give" : "Receive"));
    trace.push([
      e.businessDate,
      p.name,
      String(p.phone ?? ""),
      kind,
      Number(decimal(debit)),
      Number(decimal(credit)),
      Number(decimal(running.get(e.partyId)!)),
      e.sourceReference ?? e.sourceId ?? "",
      e.note ?? "",
      branch(e.branchId),
      e.partyId,
      original == null ? "" : Number(decimal(money(original))),
      received == null ? "" : Number(decimal(money(received))),
      Number(decimal(byBranch.get(key)!)),
      e.id,
    ]);
  }
  return {
    "Customer Index": customerIndex,
    "Ledger Trace": trace,
    "Account Index": [
      ["Customer ID", "Branch", "Current net balance INR"],
      ...accounts
        .filter((a) => partyMap.has(a.partyId))
        .map((a) => [
          a.partyId,
          branch(a.branchId),
          Number(decimal(money(a.netBalance, true))),
        ]),
    ],
  };
}
