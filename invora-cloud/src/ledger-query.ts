import {
  check,
  date,
  decimal,
  money,
  openOrigins,
  today,
  type Row,
} from "./core.js";

const fold = (v: unknown) =>
  String(v ?? "")
    .normalize("NFKC")
    .toLocaleLowerCase("en")
    .replace(/\s+/g, " ")
    .trim();
/** Literal, token-based search over business fields, never over internal JSON keys. */
export function ledgerSearchMatches(query: string, values: unknown[]): boolean {
  const q = fold(query);
  if (!q) return true;
  const text = values.map(fold).join(" ");
  // A formatted phone paste (+91 / spaces / hyphens) should find saved digits.
  if (/^[+\d\s().-]+$/.test(q)) {
    const digits = q.replace(/\D/g, "").replace(/^91(?=\d{10}$)/, "");
    return (
      !!digits &&
      values.some((v) =>
        String(v ?? "")
          .replace(/\D/g, "")
          .includes(digits),
      )
    );
  }
  return q.split(" ").every((token) => text.includes(token));
}
export function ledgerAccounts(
  all: Row[],
  parties: Row[],
  entries: Row[],
  followups: Row[],
  q: Row,
): Row[] {
  check(
    !q.search || (typeof q.search === "string" && q.search.length <= 200),
    "Search must contain at most 200 characters.",
  );
  const collection = String(q.collection ?? "all");
  const asOf = today();
  check(
    ["all", "overdue", "contact_due", "no_promise", "flagged"].includes(
      collection,
    ),
    "Choose a valid collection filter.",
  );
  const search = String(q.search ?? "").trim(),
    from = q.originalFrom || q.from,
    to = q.originalTo || q.to;
  if (from) date(from);
  if (to) date(to);
  check(
    !from || !to || from <= to,
    "Original date from must not follow its end date.",
  );
  const min =
    q.amountMin !== undefined && q.amountMin !== "" ? money(q.amountMin) : null;
  const max =
    q.amountMax !== undefined && q.amountMax !== "" ? money(q.amountMax) : null;
  check(
    min === null || max === null || min <= max,
    "Maximum amount must be at least the minimum.",
  );
  // Index once: repeated scans of every party/entry made large registers quadratic.
  const partiesById = new Map(parties.map((p) => [p.id, p]));
  const accountKey = (party: unknown, branch: unknown) =>
    JSON.stringify([party, branch]);
  const group = (source: Row[], partyField: string) => {
    const groups = new Map<string, Row[]>();
    for (const row of source) {
      const key = accountKey(row[partyField], row.branchId);
      const rows = groups.get(key) ?? [];
      rows.push(row);
      groups.set(key, rows);
    }
    return groups;
  };
  const entriesByAccount = group(entries, "partyId"),
    notesByAccount = group(followups, "customerId");
  const rows: Row[] = [];
  for (const a of all) {
    const p = partiesById.get(a.partyId);
    if (!p || p.type === "Supplier") continue;
    const full = money(a.netBalance, true);
    if (full === 0) continue;
    if (
      (q.filter === "owed" && full <= 0) ||
      (q.filter === "credit" && full >= 0)
    )
      continue;
    const key = accountKey(a.partyId, a.branchId);
    const related = entriesByAccount.get(key) ?? [];
    const notes = notesByAccount.get(key) ?? [];
    const common = [
      p.name,
      p.phone,
      p.alternatePhone,
      p.companionName,
      p.companionPhone,
      p.address,
      p.notes,
      p.sourceCustomerId,
      p.sourcePhone,
      p.safetyNote,
      p.safetyStatus,
      ...notes.filter((n) => !n.invoiceId).map((n) => n.note),
    ];
    const origins = openOrigins(full > 0 ? related : []).filter(
      (o) =>
        (!from || o.businessDate >= from) &&
        (!to || o.businessDate <= to) &&
        ledgerSearchMatches(search, [
          ...common,
          o.note,
          o.description,
          o.sourceReference,
          o.sourceId,
          o.sourceRecord?.Notes,
          o.sourceRecord?.["Review Note"],
          ...notes.filter((n) => n.invoiceId === o.sourceId).map((n) => n.note),
        ]),
    );
    // Filtering selects outstanding sources; repayments always settle against the
    // complete ledger first. A date range must never resurrect an old paid loan.
    if (full > 0 && !origins.length) continue;
    if (
      full < 0 &&
      (from ||
        to ||
        !ledgerSearchMatches(search, [
          ...common,
          ...related.map((e) => e.note),
        ]))
    )
      continue;
    const amount =
      full > 0 ? origins.reduce((n, o) => n + o.remaining, 0) : full;
    if (
      (min !== null && Math.abs(amount) < min) ||
      (max !== null && Math.abs(amount) > max)
    )
      continue;
    const original = origins[0]?.businessDate ?? null;
    const state = followupState(notes);
    const flagged = !!p.safetyStatus && p.safetyStatus !== "Clear";
    if (collection === "flagged" && !flagged) continue;
    if (
      ["overdue", "contact_due", "no_promise"].includes(collection) &&
      (flagged || full <= 0)
    )
      continue;
    if (
      collection === "overdue" &&
      (!state.promiseDate || state.promiseDate > asOf)
    )
      continue;
    if (
      collection === "contact_due" &&
      (!state.nextContactDate || state.nextContactDate > asOf)
    )
      continue;
    if (collection === "no_promise" && state.promiseDate) continue;
    rows.push({
      ...p,
      id: p.id,
      branchId: a.branchId,
      netBalance: decimal(amount),
      accountNetBalance: a.netBalance,
      lenaHai: decimal(Math.max(0, amount)),
      denaHai: decimal(Math.max(0, -amount)),
      originalDate: original,
      firstOriginalDate: original,
      promiseDate: state.promiseDate,
      nextDueOrPromise: state.promiseDate,
      nextContactDate: state.nextContactDate,
      lastOutcome: state.lastOutcome,
      latestNote: state.latestNote,
      filteredSources: amount !== full,
      origins: origins.map((o) => ({
        ...o,
        originalAmount: o.sourceOriginalAmount ?? o.debit,
        remaining: decimal(o.remaining),
      })),
    });
  }
  const by = ["originalDate", "name", "amount"].includes(q.sortBy)
      ? q.sortBy
      : "originalDate",
    dir = q.sortDirection === "desc" ? -1 : 1;
  return rows.sort(
    (a, b) =>
      dir *
        (by === "amount"
          ? money(a.netBalance, true) - money(b.netBalance, true)
          : String(a[by] ?? "9999").localeCompare(String(b[by] ?? "9999"))) ||
      a.id.localeCompare(b.id),
  );
}

/** Recorded order, not the promised date, determines whether an instruction is current. */
export function followupState(notes: Row[]) {
  const ordered = [...notes].sort(
    (a, b) =>
      String(b.createdAtUtc ?? "").localeCompare(
        String(a.createdAtUtc ?? ""),
      ) ||
      Number(b.revision ?? 0) - Number(a.revision ?? 0) ||
      Number(b.recordedOrder ?? 0) - Number(a.recordedOrder ?? 0) ||
      String(b.id ?? "").localeCompare(String(a.id ?? "")),
  );
  const promise = ordered.find((n) =>
    ["Promise", "ClearPromise"].includes(n.kind),
  );
  const contact = ordered.find(
    (n) =>
      n.nextContactDate ||
      ["ClearContact", "Contacted", "Call"].includes(n.kind),
  );
  return {
    promiseDate:
      promise?.kind === "Promise" ? (promise.promiseDate ?? null) : null,
    nextContactDate: contact?.nextContactDate ?? null,
    latestNote:
      ordered.find((n) => n.note && !n.initialInvoiceNote)?.note ?? "",
    lastOutcome:
      ordered.find((n) =>
        ["Contacted", "Call", "Unreachable", "Disputed"].includes(n.kind),
      )?.kind ?? null,
  };
}
export function ledgerTimeline(entries: Row[], q: Row): Row[] {
  if (q.from) date(q.from);
  if (q.to) date(q.to);
  check(
    !q.from || !q.to || q.from <= q.to,
    "Date from must not follow its end date.",
  );
  let balance = 0;
  const ordered = [...entries].sort(
    (a, b) =>
      String(a.businessDate).localeCompare(String(b.businessDate)) ||
      String(a.createdAtUtc ?? "").localeCompare(
        String(b.createdAtUtc ?? ""),
      ) ||
      Number(a.revision ?? 0) - Number(b.revision ?? 0) ||
      Number(a.recordedOrder ?? 0) - Number(b.recordedOrder ?? 0) ||
      String(a.id).localeCompare(String(b.id)),
  );
  const rows: Row[] = ordered.map((e) => {
    balance += money(e.debit) - money(e.credit);
    return { ...e, runningBalance: decimal(balance) };
  });
  return rows.filter(
    (e) =>
      (!q.from || e.businessDate >= q.from) &&
      (!q.to || e.businessDate <= q.to) &&
      ledgerSearchMatches(String(q.search ?? ""), [
        e.note,
        e.kind,
        e.sourceReference,
        e.sourceId,
        e.debit,
        e.credit,
      ]),
  );
}
