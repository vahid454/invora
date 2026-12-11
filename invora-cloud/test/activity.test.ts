import { test } from "node:test";
import assert from "node:assert/strict";
import { activityChange } from "../src/activity.js";
test("audit snapshots include readable business changes and exclude credentials and bank details", () => {
  const result = activityChange(
    "members/u",
    { displayName: "Rahul", password: "old-secret", bankAccount: "123" },
    {
      id: "u",
      displayName: "Rahul Kumar",
      password: "new-secret",
      accessToken: "private",
      bankAccount: "456",
    },
  )!;
  assert.equal(result.subject, "Rahul Kumar");
  assert.deepEqual(result.changes, [
    {
      field: "displayName",
      label: "Name",
      before: "Rahul",
      after: "Rahul Kumar",
    },
  ]);
  assert(!JSON.stringify(result).includes("secret"));
  assert(!JSON.stringify(result).includes("123"));
  assert(!JSON.stringify(result).includes("private"));
  assert.equal(
    activityChange("integrations/sheets", null, { accessToken: "private" }),
    null,
  );
});
