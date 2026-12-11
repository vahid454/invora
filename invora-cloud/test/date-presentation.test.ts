import { test } from "node:test";
import assert from "node:assert/strict";
import {
  canonicalDay,
  presentationDate,
  normalizeDateFields,
  sheetDateNumber,
  normalizedSheetDay,
} from "../src/date-presentation.js";
import { csv, date } from "../src/core.js";
import { validateImport } from "../src/imports.js";
test("DD/MM dates normalize without ambiguity and invalid days never become valid postings", () => {
  assert.equal(canonicalDay("04/03/2024"), "2024-03-04");
  assert.equal(canonicalDay("29/02/2024"), "2024-02-29");
  for (const d of ["31/02/2024", "29/02/2025", "01/13/2024"])
    assert.throws(() => date(canonicalDay(d)));
  const input = {
    businessDate: "31/12/2026",
    from: "01/02/2026",
    note: "2026-12-31",
    items: [{ dueDate: "04/03/2027" }],
  };
  assert.deepEqual(normalizeDateFields(input), {
    businessDate: "2026-12-31",
    from: "2026-02-01",
    note: "2026-12-31",
    items: [{ dueDate: "2027-03-04" }],
  });
  assert.equal(input.businessDate, "31/12/2026");
});
test("presentation and CSV dates are DD/MM while structured originals and free notes remain unchanged", () => {
  assert.equal(presentationDate("2026-12-07"), "07/12/2026");
  assert.equal(
    presentationDate("2026-12-07T15:30:00Z"),
    "07/12/2026 15:30 UTC",
  );
  assert.equal(presentationDate("Not set"), "Not set");
  const rows = [
    { Date: "2026-12-07", Phone: "00123456789", Notes: "2026-12-07" },
  ];
  assert(
    csv(rows).toString().includes('"07/12/2026","00123456789","2026-12-07"'),
  );
  assert.equal(rows[0].Date, "2026-12-07");
  assert(sheetDateNumber("2024-12-01")! < sheetDateNumber("2025-01-01")!);
  assert.equal(sheetDateNumber("not a date"), undefined);
  assert(
    normalizedSheetDay("$B$5").includes('TEXT(daySerial,"dd/mm/yyyy")=$B$5'),
  );
});
test("register import accepts DD/MM/YYYY and stores the canonical ledger business date", () => {
  const r = validateImport(
    "originalDate,name,phone,amount,reference,dueDate,promiseDate,notes\n04/03/2024,Customer,9876543210,100,Old register,05/04/2024,06/04/2024,Test",
  );
  assert.equal(r.errors.length, 0);
  assert.equal(r.rows[0].businessDate, "2024-03-04");
  assert.equal(r.rows[0].dueDate, "2024-04-05");
  assert.equal(r.rows[0].promiseDate, "2024-04-06");
});
