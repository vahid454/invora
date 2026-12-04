import { check, decimal, hash, money, type Row } from "./core.js";

const headers = {
  register: [
    "Entry ID",
    "Original Date",
    "Customer ID",
    "Customer Name",
    "Mobile Number",
    "Original Payment",
    "Source Mark",
    "Given Later",
    "Received",
    "Other Credits",
    "Remaining Payment",
    "Status",
    "Written Baki",
    "Notes",
    "Review Note",
    "On Hold",
  ],
  customers: [
    "Customer ID",
    "Customer Name",
    "Mobile Number",
    "Supporting Contacts",
    "Register Entries",
    "Open Due",
    "On Hold",
    "Check",
    "Borrowing History",
    "Later Credit ₹",
  ],
};
function table(source: Row, name: string, expected: string[]): Row[] {
  const values = source.tabs?.[name]?.values;
  check(
    Array.isArray(values) &&
      JSON.stringify(values[0]) === JSON.stringify(expected),
    `Unexpected ${name} headers. Review the source before importing.`,
  );
  return values
    .slice(1)
    .filter((r: any[]) => r.length)
    .map((r: any[]) =>
      Object.fromEntries(expected.map((k, i) => [k, r[i] ?? ""])),
    );
}
function sheetDate(v: any): string {
  if (typeof v === "string") {
    const m = /^(\d{1,2})\/(\d{1,2})\/(\d{4})$/.exec(v.trim());
    check(m, "Source transaction date needs review.");
    const iso = `${m[3]}-${m[2].padStart(2, "0")}-${m[1].padStart(2, "0")}`;
    check(
      new Date(iso).toISOString().slice(0, 10) === iso,
      "Source date is not a calendar date.",
    );
    return iso;
  }
  check(
    Number.isInteger(v) && v > 40000 && v < 100000,
    "Source original date is missing or invalid.",
  );
  return new Date(Date.UTC(1899, 11, 30) + v * 86400000)
    .toISOString()
    .slice(0, 10);
}
const amount = (v: any) => money(String(v || 0));
export function prepareRegisterMigration(source: Row, clock: string): Row {
  check(
    source.spreadsheetId === "16hK5MBUDYcad-78OAqZyCp7pk7regxs77im7NUtpvjc",
    "Unexpected source workbook.",
  );
  const register = table(source, "Digital Register", headers.register),
    customers = table(source, "Customer Details", headers.customers);
  const customerIds = new Set(customers.map((c) => c["Customer ID"])),
    entryIds = new Set(register.map((r) => r["Entry ID"]));
  check(
    customerIds.size === customers.length && entryIds.size === register.length,
    "Duplicate source IDs; reconcile before importing.",
  );
  const transactions = source.tabs?.Transactions?.values ?? [];
  check(
    transactions[0]?.[3] === "Entry ID" &&
      transactions[0]?.[8] === "Transaction ID",
    "Unexpected transaction headers.",
  );
  const history = transactions.slice(1).filter((t: any[]) => t.length);
  check(
    history.every((t: any[]) => entryIds.has(t[3])),
    "History refers to an unknown source entry.",
  );
  const docs: Row[] = [],
    phones = new Map<string, string[]>();
  let total = 0,
    open = 0,
    badPhone = 0,
    review = 0,
    blocked = 0;
  for (const c of customers) {
    const sourceId = String(c["Customer ID"]),
      id = `register-${sourceId}`;
    const rows = register.filter((r) => r["Customer ID"] === sourceId);
    check(rows.length > 0, "Customer has no matching register record.");
    const due = rows.reduce((n, r) => n + amount(r["Remaining Payment"]), 0);
    check(
      due === amount(c["Open Due"]),
      `Customer ${sourceId} balance does not reconcile.`,
    );
    const raw = String(c["Mobile Number"] ?? "").trim(),
      phone = /^\d{10,15}$/.test(raw) ? raw : "";
    if (!phone) badPhone++;
    if (phone) phones.set(phone, [...(phones.get(phone) ?? []), id]);
    const notes = rows
      .map((r) => [r["Notes"], r["Review Note"]].filter(Boolean).join(" · "))
      .filter(Boolean)
      .join("\n");
    const unsafe = /\b(fraud|defaulter|gangster)\b/i.test(
      notes + " " + c["Customer Name"],
    );
    if (unsafe) blocked++;
    const party = {
      id,
      name: String(c["Customer Name"]),
      phone,
      alternatePhone: "",
      companionName: String(c["Supporting Contacts"] ?? ""),
      companionPhone: "",
      address: "",
      type: "Customer",
      stateCode: "23",
      safetyStatus: unsafe ? "Blocked" : "Clear",
      safetyNote: unsafe
        ? "Source register contains an internal caution; owner review required."
        : "",
      notes,
      sourceCustomerId: sourceId,
      sourcePhone: raw,
      contactNeedsReview: !phone,
      createdAtUtc: clock,
      updatedAtUtc: clock,
    };
    docs.push({ path: `parties/${id}`, value: party });

    docs.push({
      path: `accounts/${hash([id, "main"])}`,
      value: {
        id: hash([id, "main"]),
        partyId: id,
        branchId: "main",
        netBalance: decimal(due),
        updatedAtUtc: clock,
      },
    });
    total += due;
  }
  for (const [phone, ids] of phones)
    docs.push({
      path: `phones/${hash(["Customer", phone])}`,
      value: {
        partyId: ids[0],
        ...(ids.length > 1 ? { partyIds: ids, needsReview: true } : {}),
      },
    });
  register.forEach((r, i) => {
    check(
      customerIds.has(r["Customer ID"]),
      "Entry refers to an unknown source customer.",
    );
    const remaining = amount(r["Remaining Payment"]);
    check(
      ["Due", "Paid", "Closed", "Hold"].includes(r.Status),
      "Unknown source status.",
    );
    check(
      !["Paid", "Closed", "Hold"].includes(r.Status) || remaining === 0,
      "A closed or held source entry has an unexpected outstanding amount.",
    );
    if (remaining > 0) open++;
    if (r["Review Note"]) review++;
    const id = `register-${r["Entry ID"]}`,
      originalDate = sheetDate(r["Original Date"]);
    // The opening amount is the source's current remaining balance. Historical
    // receipts stay as evidence, not fabricated cash receipts in today's books.
    docs.push({
      path: `ledger/${id}`,
      value: {
        id,
        partyId: `register-${r["Customer ID"]}`,
        branchId: "main",
        businessDate: originalDate,
        kind: "OpeningDue",
        sourceId: r["Entry ID"],
        sourceReference: r["Entry ID"],
        note: [r.Notes, r["Review Note"] ? `Review: ${r["Review Note"]}` : ""]
          .filter(Boolean)
          .join(" · "),
        debit: decimal(remaining),
        credit: "0.00",
        createdAtUtc: clock,
        recordedOrder: i,
        sourceOriginalAmount: decimal(amount(r["Original Payment"])),
        sourceReceivedAmount: decimal(amount(r.Received)),
        sourceStatus: r.Status,
        sourceRecord: r,
        sourceTransactions: history
          .filter((t: any[]) => t[3] === r["Entry ID"])
          .map((t: any[]) => ({
            date: t[0] ? sheetDate(t[0]) : null,
            action: t[5],
            amount: decimal(amount(t[6])),
            method: t[7],
            reference: t[8],
            source: t[9],
            note: t[10],
          })),
      },
    });
  });
  return {
    documents: docs,
    summary: {
      customers: customers.length,
      entries: register.length,
      openEntries: open,
      totalDue: decimal(total),
      historicalTransactions: history.length,
      customersWithMissingOrInvalidPhone: badPhone,
      entriesWithReviewNotes: review,
      internallyBlockedCustomers: blocked,
      sharedPhoneGroups: [...phones.values()].filter((ids) => ids.length > 1)
        .length,
      sourceWorkbookUnchanged: true,
      historicalReceiptsPostedAsNewCash: false,
    },
    sourceHash: hash(source),
  };
}
