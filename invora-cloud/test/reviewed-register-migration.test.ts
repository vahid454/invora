import test from "node:test";
import assert from "node:assert/strict";
import { prepareReviewedRegisterMigration } from "../src/reviewed-register-migration.js";
import { openOrigins, money } from "../src/core.js";

function source() {
  return {
    spreadsheetId: "16hK5MBUDYcad-78OAqZyCp7pk7regxs77im7NUtpvjc",
    tabs: {
      "Digital Register": {
        values: [
          [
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
            "Net Before Closure",
            "Posting Eligibility",
            "Borrowing History",
          ],
          [
            "P01-07",
            45598,
            "C1",
            "Customer One",
            "9876500001",
            4000,
            "",
            0,
            0,
            0,
            0,
            "Check entry",
            "",
            "",
            "",
            4000,
            4000,
            "Check entry",
            "",
          ],
          [
            "P01-07",
            45630,
            "C2",
            "Customer Two",
            "9876500002",
            6300,
            "",
            0,
            0,
            0,
            1350,
            "Due",
            "",
            "",
            "",
            6300,
            6300,
            "Check entry",
            "",
          ],
        ],
      },
      "Customer Details": {
        values: [
          [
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
          ["C1", "Customer One", "9876500001", "", 1, 0, 4000, "", "", 0],
          ["C2", "Customer Two", "9876500002", "", 1, 1350, 6300, "", "", 0],
        ],
      },
      Transactions: {
        values: [
          [
            "Payment Date",
            "Customer Name",
            "Mobile Number",
            "Entry ID",
            "Original Date",
            "Action",
            "Amount",
            "Method",
            "Transaction ID",
            "Source",
            "Notes",
            "Balance Change",
          ],
        ],
      },
    },
  };
}
const prepare = (s: any) =>
  prepareReviewedRegisterMigration(s, "2026-12-07T12:00:00Z");
test("duplicate paper references stay separate and review-blocked without adding held debt or replaying cash", () => {
  const s = source(),
    before = JSON.stringify(s),
    r = prepare(s);
  assert.equal(JSON.stringify(s), before);
  assert.equal(r.summary.customers, 2);
  assert.equal(r.summary.entries, 2);
  assert.equal(r.summary.totalDue, "1350.00");
  assert.equal(r.summary.sourceOnHoldEvidence, "10300.00");
  assert.equal(r.summary.duplicateSourceReferenceGroups, 1);
  const ledger = r.documents
    .filter((d: any) => d.path.startsWith("ledger/"))
    .map((d: any) => d.value);
  assert.equal(new Set(ledger.map((e: any) => e.id)).size, 2);
  assert(ledger.every((e: any) => e.sourceReference === "P01-07"));
  assert.equal(ledger[0].sourceStatus, "Check entry");
  assert.equal(ledger[0].sourceRecord.Status, "Check entry");
  assert.equal(ledger[0].debit, "0.00");
  assert.equal(ledger[1].debit, "1350.00");
  assert.equal(
    openOrigins(ledger).reduce((n, e) => n + e.remaining, 0),
    money("1350"),
  );
  assert(
    r.documents
      .filter((d: any) => d.path.startsWith("parties/"))
      .every((d: any) => d.value.safetyStatus === "Blocked"),
  );
  assert.equal(
    r.documents.filter((d: any) => d.path.startsWith("payments/")).length,
    0,
  );
});
test("a duplicate-reference historical receipt is assigned only to the exact matching name and phone", () => {
  const s = source();
  s.tabs.Transactions.values.push([
    "01/12/2026",
    "Customer Two",
    "9876500002",
    "P01-07",
    "04/12/2024",
    "Receive",
    100,
    "Cash",
    "T1",
    "Paper",
    "",
    -100,
  ] as any);
  const r = prepare(s),
    ledger = r.documents.filter((d: any) => d.path.startsWith("ledger/"));
  assert.equal(ledger[0].value.sourceTransactions.length, 0);
  assert.equal(ledger[1].value.sourceTransactions.length, 1);
  assert.equal(ledger[1].value.sourceTransactions[0].date, "2026-12-01");
  assert.equal(r.summary.totalDue, "1350.00");
});
test("ambiguous duplicate-reference history fails closed instead of applying a receipt twice", () => {
  const s = source();
  s.tabs.Transactions.values.push([
    "",
    "Other Name",
    "9876500002",
    "P01-07",
    "",
    "Receive",
    100,
    "Cash",
    "T1",
    "Paper",
    "",
    -100,
  ] as any);
  assert.throws(() => prepare(s), /needs owner reconciliation/);
});
test("two duplicate rows for the same customer require reconciliation", () => {
  const s = source();
  s.tabs["Digital Register"].values[2][2] = "C1";
  assert.throws(() => prepare(s), /same customer/);
});
test("customer/source balance differences are rejected", () => {
  const s = source();
  s.tabs["Customer Details"].values[2][5] = 1300;
  assert.throws(() => prepare(s), /reconcile/);
});
test("incomplete or duplicated transaction references are rejected", () => {
  const s = source();
  s.tabs.Transactions.values.push([
    "",
    "Customer Two",
    "9876500002",
    "P01-07",
    "",
    "Receive",
    100,
    "Cash",
    "",
    "Paper",
    "",
    -100,
  ] as any);
  assert.throws(() => prepare(s), /missing/);
  s.tabs.Transactions.values[1][8] = "T1";
  s.tabs.Transactions.values.push([...s.tabs.Transactions.values[1]]);
  assert.throws(() => prepare(s), /Duplicate source transaction/);
});
test("unknown source eligibility schema cannot silently drop hold flags", () => {
  const s = source();
  s.tabs["Digital Register"].values[0][17] = "Changed";
  assert.throws(() => prepare(s), /eligibility/);
});
