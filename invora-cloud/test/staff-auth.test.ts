import { test } from "node:test";
import assert from "node:assert/strict";
import { staffPhone, strongStaffPassword } from "../src/staff-auth.js";
test("staff phone aliases use a single canonical identity and reject malformed inputs", () => {
  assert.equal(staffPhone("98765 00001"), "+919876500001");
  assert.equal(staffPhone("919876500001"), "+919876500001");
  assert.equal(staffPhone("+91 (98765)-00001"), "+919876500001");
  assert.equal(staffPhone("+442071234567"), "+442071234567");
  assert.equal(staffPhone(""), "");
  for (const p of ["123", "abc9876500001", "+000123456789"])
    assert.throws(() => staffPhone(p, true));
  assert.throws(() => staffPhone("", true));
});
test("temporary passwords preserve whitespace and enforce server length bounds", () => {
  assert.equal(strongStaffPassword(" temporary-secret "), " temporary-secret ");
  assert.throws(() => strongStaffPassword("short"));
  assert.throws(() => strongStaffPassword("x".repeat(129)));
});
