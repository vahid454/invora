import { test } from "node:test";
import assert from "node:assert/strict";
import { exportRecordRows, matchesInvoice } from "../src/reporting.js";
import { prepareRegisterMigration } from "../src/register-migration.js";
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
          ],
          [
            "P01-01",
            45586,
            "C1",
            "Person One",
            "9876500001",
            3100,
            "",
            0,
            1000,
            0,
            2100,
            "Due",
            "",
            "Original phone sale",
            "",
            "0",
          ],
          [
            "P02-01",
            45605,
            "C1",
            "Person One",
            "9876500001",
            500,
            "",
            0,
            0,
            0,
            500,
            "Due",
            "",
            "Second advance",
            "",
            "0",
          ],
          [
            "P03-01",
            45607,
            "C2",
            "Person Two",
            "9876500001",
            1000,
            "Closed",
            0,
            0,
            0,
            0,
            "Closed",
            "",
            "Closed in source",
            "Verify name",
            0,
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
          [
            "C1",
            "Person One",
            "9876500001",
            "Reference person",
            2,
            2600,
            0,
            "",
            "",
            0,
          ],
          ["C2", "Person Two", "9876500001", "", 1, 0, 0, "", "", 0],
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
          [
            "",
            "Person One",
            "9876500001",
            "P01-01",
            45586,
            "Receive",
            1000,
            "Cash",
            "T1",
            "Old paper",
            "Date absent",
            -1000,
          ],
        ],
      },
    },
  };
}
test("source migration reconciles repeated loans without replaying old cash or merging shared phones", () => {
  const s = source(),
    original = JSON.stringify(s),
    r = prepareRegisterMigration(s, "2026-11-29T10:00:00Z");
  assert.equal(JSON.stringify(s), original);
  assert.equal(r.summary.totalDue, "2600.00");
  assert.equal(r.summary.sharedPhoneGroups, 1);
  assert.equal(
    r.documents.filter((d: any) => d.path.startsWith("parties/")).length,
    2,
  );
  const ledger = r.documents
    .filter((d: any) => d.path.startsWith("ledger/"))
    .map((d: any) => d.value);
  assert.equal(ledger[0].businessDate, "2024-10-21");
  assert.equal(ledger[0].sourceTransactions[0].date, null);
  assert.equal(ledger[0].sourceReceivedAmount, "1000.00");
  const origins = openOrigins(ledger);
  assert.equal(origins.length, 2);
  assert.equal(
    origins.reduce((n, o) => n + o.remaining, 0),
    money("2600"),
  );
  assert.equal(
    r.documents.filter((d: any) => d.path.startsWith("payments/")).length,
    0,
  );
});
test("source import refuses unknown IDs, edited headers and unreconciled balances", () => {
  let s = source();
  s.tabs["Customer Details"].values[1][5] = 2601;
  assert.throws(() => prepareRegisterMigration(s, ""), /reconcile/);
  s = source();
  s.tabs["Digital Register"].values[1][2] = "unknown";
  assert.throws(() => prepareRegisterMigration(s, ""));
  s = source();
  s.tabs["Digital Register"].values[0][0] = "Wrong ID";
  assert.throws(() => prepareRegisterMigration(s, ""), /headers/);
});
test("missing source phone remains missing, and source transaction dates are explicit", () => {
  const s = source();
  s.tabs["Customer Details"].values[1][2] = "";
  s.tabs.Transactions.values[1][0] = "21/11/2026";
  const r = prepareRegisterMigration(s, "2026-11-29T00:00:00Z");
  const party = r.documents.find(
    (d: any) => d.path === "parties/register-C1",
  ).value;
  assert.equal(party.phone, "");
  assert.equal(party.contactNeedsReview, true);
  assert.equal(
    r.documents.find((d: any) => d.path === "ledger/register-P01-01").value
      .sourceTransactions[0].date,
    "2026-11-21",
  );
});
test("report filters match whole invoices, with immutable category and brand snapshots", () => {
  const row = {
    actorId: "a",
    finance: { provider: "BAJAJ" },
    items: [
      { productVariantId: "p", brand: "Original", category: "Mobile" },
      { productVariantId: "q", brand: "Cable", category: "Accessories" },
    ],
  };
  assert(
    matchesInvoice(row, { brand: "Original", finance: "BAJAJ", actorId: "a" }),
  );
  assert(!matchesInvoice(row, { finance: "DMI" }));
  assert(!matchesInvoice(row, { actorId: "b" }));
  assert(
    !matchesInvoice(row, { brand: "Renamed" }, [{ id: "p", brand: "Renamed" }]),
  );
});
test("CSV schemas flatten source dates, customer contact and per-entry dues without JSON blobs", () => {
  const rows = exportRecordRows("/lenden/export", [
    {
      name: "Customer",
      phone: "9876500001",
      address: "Main road",
      lenaHai: "30.00",
      origins: [
        { businessDate: "2024-01-01", remaining: "10.00", note: "Phone" },
        { businessDate: "2025-06-06", remaining: "20.00", note: "Cash" },
      ],
    },
  ]);
  assert.equal(rows.length, 2);
  assert.equal(Object.keys(rows[0])[0], "Original date");
  assert.equal(rows[1]["Original date"], "2025-06-06");
  assert.equal(rows[1]["Address"], "Main road");
  const sales = exportRecordRows("/exports/sales", [
    {
      customerSnapshot: { name: "Customer", phone: "9876500001" },
      items: [{ description: "Phone", quantity: 1 }],
      taxable: "100",
      total: "118",
      outstanding: "10",
    },
  ]);
  assert.equal(sales[0]["Customer / supplier"], "Customer");
  assert.equal(sales[0]["Current customer due INR"], "10");
});
