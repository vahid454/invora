import { check, hash, money, decimal, type Row } from "./core.js";
import { prepareRegisterMigration } from "./register-migration.js";

/** Operator-only source preparation. Never rewrites the reference workbook.
 * Duplicate paper references are scoped by source customer; held/ambiguous
 * sources retain the displayed balance but cannot enter reminder queues.
 */
export function prepareReviewedRegisterMigration(
  source: Row,
  clock: string,
): Row {
  const copy = structuredClone(source),
    tabs = copy.tabs;
  check(
    tabs && Array.isArray(tabs["Digital Register"]?.values),
    "Missing source register.",
  );
  const original: any[][] = tabs["Digital Register"].values;
  check(
    original[0]?.[16] === "Net Before Closure" &&
      original[0]?.[17] === "Posting Eligibility",
    "Review source eligibility columns before importing.",
  );
  const records = original
    .slice(1)
    .map((r, i) => ({ r, row: i + 7 }))
    .filter(({ r }) => r.some((v) => v !== "" && v != null));
  const groups = new Map<string, typeof records>();
  for (const item of records) {
    const id = String(item.r[0] ?? "");
    check(/^[A-Za-z0-9_-]{1,100}$/.test(id), "Invalid source entry reference.");
    groups.set(id, [...(groups.get(id) ?? []), item]);
  }
  const aliases = new Map<
    string,
    { r: any[]; row: number; reviewed: boolean; duplicate: boolean }
  >();
  const normalized = records.map(({ r, row }) => {
    const duplicate = groups.get(String(r[0]))!.length > 1;
    const alias = duplicate ? `${r[0]}--${r[2]}` : String(r[0]);
    check(
      !aliases.has(alias),
      "Repeated entry for the same customer needs owner reconciliation.",
    );
    const reviewed =
      duplicate ||
      r[11] === "Check entry" ||
      r[17] === "Check entry" ||
      money(String(r[15] || 0)) > 0;
    aliases.set(alias, { r, row, reviewed, duplicate });
    const values = Array.from({ length: 16 }, (_, i) => r[i] ?? "");
    values[0] = alias;
    if (values[11] === "Check entry") {
      values[11] = money(String(values[10] || 0)) === 0 ? "Hold" : "Due";
    }
    return values;
  });
  tabs["Digital Register"].values = [original[0].slice(0, 16), ...normalized];
  const transactionValues: any[][] = tabs.Transactions?.values ?? [];
  const history = transactionValues
    .slice(1)
    .filter((r) => r.some((v) => v !== "" && v != null));
  const references = new Set<string>();
  const phone = (v: any) => String(v ?? "").replace(/\D/g, "");
  const transactions = history.map((r) => {
    check(
      r[3] && r[8],
      "A source transaction is missing its entry or transaction reference.",
    );
    check(
      !references.has(String(r[8])),
      "Duplicate source transaction reference.",
    );
    references.add(String(r[8]));
    const group = groups.get(String(r[3]));
    check(group, "History refers to an unknown source entry.");
    const out = [...r];
    if (group.length > 1) {
      const matches = group.filter(
        ({ r: entry }) =>
          phone(r[2]) &&
          phone(r[2]) === phone(entry[4]) &&
          String(r[1]).trim().toLowerCase() ===
            String(entry[3]).trim().toLowerCase(),
      );
      check(
        matches.length === 1,
        "History for a duplicate entry needs owner reconciliation; no transaction was assigned.",
      );
      out[3] = `${r[3]}--${matches[0].r[2]}`;
    }
    return out;
  });
  tabs.Transactions.values = [transactionValues[0], ...transactions];
  const result = prepareRegisterMigration(copy, clock),
    reviewCustomers = new Set<string>();
  let onHold = 0;
  for (const document of result.documents.filter((d: Row) =>
    d.path.startsWith("ledger/"),
  )) {
    const info = aliases.get(document.value.sourceId)!;
    const sourceRecord = Object.fromEntries(
      original[0].map((k, i) => [k, info.r[i] ?? ""]),
    );
    document.value.sourceRecord = sourceRecord;
    document.value.sourceId = info.r[0];
    document.value.sourceReference = info.r[0];
    document.value.sourceStatus = info.r[11];
    document.value.sourceRowNumber = info.row;
    document.value.sourceNeedsReview = info.reviewed;
    onHold += money(String(info.r[15] || 0));
    if (info.reviewed) {
      reviewCustomers.add(document.value.partyId);
      document.value.note = [
        document.value.note,
        `Source review required: ${info.r[0]} / ${info.r[2]}; displayed balance retained, held figures are evidence only.`,
      ]
        .filter(Boolean)
        .join(" · ");
    }
  }
  for (const document of result.documents.filter((d: Row) =>
    d.path.startsWith("parties/"),
  )) {
    if (reviewCustomers.has(document.value.id)) {
      document.value.safetyStatus = "Blocked";
      document.value.sourceNeedsReview = true;
      document.value.safetyNote =
        "Reference Sheet marks a held or duplicate source entry. Owner review required before customer reminders.";
    }
  }
  result.normalizedSourceHash = result.sourceHash;
  result.sourceHash = hash(source);
  result.summary = {
    ...result.summary,
    sourceReviewCustomers: reviewCustomers.size,
    duplicateSourceReferenceGroups: [...groups.values()].filter(
      (g) => g.length > 1,
    ).length,
    sourceOnHoldEvidence: decimal(onHold),
    internallyBlockedCustomers: result.documents.filter(
      (d: Row) =>
        d.path.startsWith("parties/") && d.value.safetyStatus === "Blocked",
    ).length,
  };
  check(
    new Set(result.documents.map((d: Row) => d.path)).size ===
      result.documents.length,
    "Duplicate generated document paths.",
  );
  return result;
}
