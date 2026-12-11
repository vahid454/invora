import { test } from "node:test";
import assert from "node:assert/strict";
import {
  contactPhone,
  billingIdentity,
  planContacts,
} from "../src/customer-tools.js";

test("contact phone normalization matches phonebook and pasted Indian numbers", () => {
  for (const value of [
    "+91 98765 00001",
    "09876500001",
    "'9876500001",
    "tel:98765-00001",
  ])
    assert.equal(contactPhone(value), "9876500001");
  for (const value of ["", "1234", "9876500001 ext 2", "<script>"])
    assert.throws(() => contactPhone(value));
});
test("contact plans match every saved number without merging names or changing blocked accounts", () => {
  const existing = [
    {
      id: "a",
      name: "Old name",
      phone: "9876500001",
      alternatePhone: "9876500002",
      additionalPhones: ["9876500003"],
      safetyStatus: "Fraud",
      balance: "500",
    },
  ];
  const before = structuredClone(existing);
  const plan = planContacts(
    [
      { name: "New name", phone: "+91 9876500003" },
      { name: "Old name", phone: "9876500004" },
      { name: "Duplicate", phone: "9876500004" },
      { name: "Missing", phone: "123" },
    ],
    existing,
    "23",
  );
  assert.deepEqual(
    plan.rows.map((r: any) => r.status),
    ["Existing", "Create", "Duplicate", "Invalid"],
  );
  assert.equal(plan.created, 1);
  assert.equal(plan.skipped, 2);
  assert.equal(plan.invalid, 1);
  assert.deepEqual(existing, before);
});
test("review token binds contact selection and state, not a concurrent existing match", () => {
  const rows = [{ name: "A", phone: "9876500001" }],
    a = planContacts(rows, [], "23");
  assert.equal(
    a.importToken,
    planContacts(rows, [{ id: "new", phone: "9876500001" }], "23").importToken,
  );
  assert.notEqual(a.importToken, planContacts(rows, [], "27").importToken);
  assert.throws(() => planContacts(Array(51).fill(rows[0]), [], "23"));
});
test("billing identities whitelist fields and require GST identity consistency", () => {
  const data = {
    name: "Recipient",
    businessName: "Legal business",
    phone: "+91 9876500002",
    address: "Market",
    stateCode: "23",
    gstin: "23ABCDE1234F1Z5",
    email: "a@example.test",
    balance: "0",
    safetyStatus: "Clear",
  };
  const clean = billingIdentity(data);
  assert.equal(clean.phone, "9876500002");
  assert.equal(clean.balance, undefined);
  assert.equal(clean.safetyStatus, undefined);
  assert.throws(() => billingIdentity({ ...data, stateCode: "27" }));
  assert.throws(() => billingIdentity({ ...data, address: "" }));
  assert.throws(() => billingIdentity({ ...data, businessName: "" }));
  assert.throws(() => billingIdentity({ ...data, email: "bad" }));
  assert.equal(
    billingIdentity({ name: "Family member", phone: "", stateCode: "23" })
      .phone,
    "",
  );
});
