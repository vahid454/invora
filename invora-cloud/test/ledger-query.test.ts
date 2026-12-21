import { test } from "node:test";
import assert from "node:assert/strict";
import { ledgerAccounts, ledgerSearchMatches, followupState, ledgerTimeline } from "../src/ledger-query.js";
import { collectionRows, collectionColumns, pdf } from "../src/documents.js";
import { exportRecordRows } from "../src/reporting.js";
import { today } from "../src/core.js";
const party = {
  id: "p",
  type: "Customer",
  name: "Vahid Mansuri",
  phone: "9876500001",
  alternatePhone: "9876500002",
  companionName: "Reference Person",
  companionPhone: "9876500003",
  address: "Main Road",
  sourceCustomerId: "C0001",
};
const account = { partyId: "p", branchId: "main", netBalance: "3000.00" };
const entries = [
  {
    id: "a",
    partyId: "p",
    branchId: "main",
    businessDate: "2024-01-01",
    createdAtUtc: "2024-01-01",
    debit: "2000.00",
    credit: "0.00",
    sourceId: "P01-01",
    sourceOriginalAmount: "2500.00",
    note: "Phone F15 8/128",
  },
  {
    id: "paid",
    partyId: "p",
    branchId: "main",
    businessDate: "2024-02-01",
    createdAtUtc: "2024-02-01",
    debit: "0.00",
    credit: "1000.00",
    sourceId: "receipt",
    note: "First partial payment",
  },
  {
    id: "b",
    partyId: "p",
    branchId: "main",
    businessDate: "2025-06-06",
    createdAtUtc: "2025-06-06",
    debit: "2000.00",
    credit: "0.00",
    sourceId: "P02-01",
    note: "Cooler for village",
  },
];
const query = (q = {}) => ledgerAccounts([account], [party], entries, [], q);
test("ledger search handles partial names, formatted phones, multiple words, contacts and literal punctuation", () => {
  for (const search of [
    "mansuri",
    "vahid phone",
    "+91 (98765) 00001",
    "98765-00002",
    "Reference Person",
    "9876500003",
    "C0001",
    "P02-01",
    "village",
    "Main Road",
    "8/128",
  ])
    assert.equal(query({ search }).length, 1, search);
  assert.equal(query({ search: "Mansuri village" })[0].lenaHai, "2000.00");
  assert.equal(query({ search: "not a customer" }).length, 0);
  assert(!ledgerSearchMatches(".*", [party.name]));
  assert(!ledgerSearchMatches("debit", [party.name]));
});
test("dates select the later loan after full repayment allocation without changing full customer balance", () => {
  const r = query({ originalFrom: "2025-01-01", originalTo: "2025-12-31" })[0];
  assert.equal(r.lenaHai, "2000.00");
  assert.equal(r.accountNetBalance, "3000.00");
  assert.equal(r.filteredSources, true);
  assert.equal(r.originalDate, "2025-06-06");
  assert.equal(r.origins.length, 1);
  assert.equal(query({ originalTo: "2024-01-01" })[0].lenaHai, "1000.00");
  assert.equal(
    query({ originalFrom: "2025-06-06", originalTo: "2025-06-06" }).length,
    1,
  );
  assert.equal(query({ originalFrom: "2026-01-01" }).length, 0);
  assert.equal(account.netBalance, "3000.00");
});
test("every follow-up note is searchable; search is not restricted to latest note", () => {
  const notes = [
    {
      customerId: "p",
      branchId: "main",
      kind: "Note",
      note: "Call after market closes",
      createdAtUtc: "2026-01-01",
    },
    {
      customerId: "p",
      branchId: "main",
      kind: "Note",
      note: "Newer unrelated note",
      createdAtUtc: "2026-02-01",
    },
  ];
  assert.equal(
    ledgerAccounts([account], [party], entries, notes, {
      search: "market closes",
    }).length,
    1,
  );
});
test("date and amount limits validate on the server and apply to matching balances", () => {
  assert.equal(
    query({ originalFrom: "2025-01-01", amountMin: "2000", amountMax: "2000" })
      .length,
    1,
  );
  assert.equal(query({ amountMax: "2999.99" }).length, 0);
  for (const q of [
    { originalFrom: "2026-02-30" },
    { originalFrom: "2025-01-01", originalTo: "2024-01-01" },
    { amountMin: "3", amountMax: "2" },
    { amountMin: "-1" },
    { search: "a".repeat(201) },
  ])
    assert.throws(() => query(q));
});
test("A4 and CSV show each source original and remaining amounts with global original-date sorting", () => {
  const r = query()[0],
    b = {
      ...r,
      id: "other",
      name: "Other",
      origins: [
        {
          businessDate: "2025-01-01",
          originalAmount: "4000.00",
          remaining: "500.00",
          note: "Other due",
        },
      ],
    };
  const rows = collectionRows([r, b]);
  assert.deepEqual(
    rows.map((r) => r.originalDate),
    ["2024-01-01", "2025-01-01", "2025-06-06"],
  );
  assert.equal(rows[0].originalAmount, "2500.00");
  assert.equal(rows[0].lenaHai, "1000.00");
  const csv = exportRecordRows("/lenden/accounts/export", [r]);
  assert.equal(csv[0]["Original amount INR"], "2500.00");
  assert.equal(csv[0]["Remaining for this entry INR"], "1000.00");
});
test("large collection notes continue on A4 pages with first-page headings instead of overflowing cells", async () => {
  const r = query()[0];
  r.origins[0].note =
    "A long collection note with clear source details. ".repeat(150);
  const bytes = await pdf(
    "A4 collection sheet",
    { tradeName: "TEST SHOP" },
    collectionRows([r]),
    collectionColumns,
    undefined,
    {repeatHeaders:false},
  );
  const pages = (bytes.toString("latin1").match(/\/Type \/Page\b/g) ?? [])
    .length;
  assert(pages > 1 && pages < 10);
  assert(bytes.length > 5000);
});

test("follow-up state uses recorded order and clearing instructions across tied timestamps",()=>{
 const at='2026-12-01T12:00:00Z';
 const notes=[{id:'old',kind:'Promise',promiseDate:'2026-11-01',nextContactDate:'2026-12-01',createdAtUtc:at,revision:1},
 {id:'new',kind:'ClearPromise',note:'Customer contacted',createdAtUtc:at,revision:2}];
 assert.equal(followupState(notes).promiseDate,null);
 assert.equal(followupState(notes).nextContactDate,'2026-12-01');
 assert.equal(followupState([...notes,{kind:'Contacted',createdAtUtc:'2026-12-02'}]).nextContactDate,null);
 assert.equal(followupState([...notes,{kind:'ClearContact',createdAtUtc:'2026-12-02'}]).nextContactDate,null);
 assert.equal(followupState([...notes,{kind:'Unreachable',nextContactDate:'2026-12-03',createdAtUtc:'2026-12-02'}]).lastOutcome,'Unreachable');
});
test("collection focus isolates branches, excludes flagged calls and respects source filters",()=>{
 const notes=[{customerId:'p',branchId:'main',kind:'Promise',promiseDate:'2020-01-01',nextContactDate:'2020-01-02',createdAtUtc:'2020-01-01'},
 {customerId:'p',branchId:'other',kind:'ClearPromise',createdAtUtc:'2030-01-01'}];
 const result=(q={})=>ledgerAccounts([account],[party],entries,notes,q);
 for(const collection of ['overdue','contact_due'])assert.equal(result({collection,originalFrom:'2025-01-01'})[0].netBalance,'2000.00');
 assert.equal(result({collection:'no_promise'}).length,0);
 assert.equal(ledgerAccounts([account],[{...party,safetyStatus:'Blocked'}],entries,notes,{collection:'contact_due'}).length,0);
 assert.equal(ledgerAccounts([account],[{...party,safetyStatus:'Blocked'}],entries,notes,{collection:'flagged'}).length,1);
 assert.throws(()=>ledgerAccounts([],[],[],[],{collection:'wrong'}));
 const cleared=[...notes,{customerId:'p',branchId:'main',kind:'ClearPromise',createdAtUtc:'2030-01-01'}];
 assert.equal(ledgerAccounts([account],[party],entries,cleared,{collection:'overdue'}).length,0);
 assert.equal(ledgerAccounts([account],[party],entries,cleared,{collection:'no_promise'}).length,1);
});
test("overdue promise filter includes today's promises and excludes future promises", () => {
  const matching = (promiseDate: string) => ledgerAccounts(
    [account], [party], entries,
    [{ customerId: party.id, branchId: account.branchId, kind: "Promise", promiseDate }],
    { collection: "overdue" },
  );
  assert.equal(matching(today()).length, 1);
  assert.equal(matching("2099-01-01").length, 0);
});
test("running balances include earlier receipts before search, dates and pagination narrow history",()=>{
 const original=JSON.stringify(entries),all=ledgerTimeline([...entries].reverse(),{});
 assert.deepEqual(all.map(e=>e.runningBalance),['2000.00','1000.00','3000.00']);
 assert.equal(ledgerTimeline(entries,{search:'Cooler',from:'2025-01-01'})[0].runningBalance,'3000.00');
 assert.equal(JSON.stringify(entries),original);
 assert.throws(()=>ledgerTimeline(entries,{from:'2026-02-30'}));
 assert.throws(()=>ledgerTimeline(entries,{from:'2026-01-01',to:'2025-01-01'}));
});
test("collection exports carry active promise, next contact and outcome without losing original sources",()=>{
 const r={...query()[0],promiseDate:'2026-12-10',nextContactDate:'2026-12-08',lastOutcome:'Unreachable'};
 const rows=collectionRows([r]);
 assert.match(rows[0].details,/Next contact: 08\/12\/2026/);
 assert.match(rows[0].details,/Promise: 10\/12\/2026/);
 const csv=exportRecordRows('/lenden/accounts/export',[r]);
 assert.equal(csv[0]['Next contact date'],'2026-12-08');
});


test('a date-only promise preserves the previous nonempty note',()=>{
 const result=followupState([{id:'n',kind:'Note',note:'Earlier customer note',createdAtUtc:'2026-12-08'}, {id:'p',kind:'Promise',note:'',promiseDate:'2026-12-20',createdAtUtc:'2026-12-09'}]);
 assert.equal(result.promiseDate,'2026-12-20');assert.equal(result.latestNote,'Earlier customer note');
});

test("collection print hides internal source IDs while retaining notes and amounts", () => {
 const rows = collectionRows([{name:"Customer",phone:"9876500000",lenaHai:"100",
 origins:[{businessDate:"2024-01-01",sourceId:"d13591f1-cc55-4317-b663-2612311a5139",sourceReference:"internal-record-key",note:"Phone down payment",debit:"200",remaining:"100"}]}]);
 assert.equal(rows[0].details,"Entry\nPhone down payment");
 assert.equal(rows[0].originalAmount,"200");
 assert.equal(rows[0].lenaHai,"100");
});

test("six collection columns fit portrait A4 and reserve handwritten notes", () => {
 assert.equal(collectionColumns.reduce((n,c)=>n+c.width,0),527);
 assert.deepEqual(collectionColumns.map(c=>c.label),["Original Date","Customer & Contact","Entry Notes","Original Payment INR","Remaining Payment INR","Notes"]);
 const row=collectionRows([{name:"Customer",phone:"9876500000",address:"Private address",latestNote:"Call in evening",origins:[{businessDate:"2024-01-01",note:"Phone due",remaining:"100"}]}])[0];
 assert.equal(row.collectionNotes,"");
 assert.equal(row.name,"Customer\n9876500000");
 assert.match(row.details,/Call in evening/);
});
