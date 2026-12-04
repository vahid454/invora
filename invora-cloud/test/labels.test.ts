import { test } from "node:test";
import assert from "node:assert/strict";
import { labels, labelFields, labelRequest } from "../src/documents.js";
const row = {
  id: "stock-1",
  name: "USB-C charger",
  sku: "CH-01",
  sellingPrice: "399.00",
  cost: "123.45",
  notes: "private supplier note",
};
test("label price is opt-in, uses selling price and never includes cost or notes", () => {
  const hidden = labelFields(row);
  assert.equal(hidden.price, "");
  const shown = labelFields(row, true);
  assert.equal(shown.price, "₹399.00");
  assert.equal(shown.identity, "CH-01");
  assert(!JSON.stringify(shown).includes("123.45"));
  assert(!JSON.stringify(shown).includes("supplier"));
  assert.equal(labelFields({ ...row, sellingPrice: "0" }, true).price, "₹0.00");
  assert.throws(
    () => labelFields({ ...row, sellingPrice: undefined }, true),
    /selling price/,
  );
  assert.throws(
    () => labelFields({ ...row, sellingPrice: "-5" }, true),
    /nonnegative/,
  );
});
test("label request validates explicit flags, kind and whole copy counts", () => {
  assert.deepEqual(labelRequest({ kind: "unit" }), {
    kind: "unit",
    copies: 1,
    showPrice: false,
  });
  assert.equal(
    labelRequest({ kind: "product", showPrice: "true", copies: "50" })
      .showPrice,
    true,
  );
  assert.equal(
    labelRequest({ kind: "unit", showPrice: "false" }).showPrice,
    false,
  );
  for (const q of [
    { kind: "other" },
    { kind: "unit", copies: "1.5" },
    { kind: "unit", copies: 0 },
    { kind: "unit", copies: 51 },
    { kind: "unit", showPrice: "yes" },
    { kind: "unit", showPrice: ["true", "false"] },
  ])
    assert.throws(() => labelRequest(q));
});
test("thermal labels have exact page sizes and copies without blank pages", async () => {
  for (const size of ["50x30", "40x20", "30x20"]) {
    for (const showPrice of [true, false]) {
      const bytes = await labels("test-shop", [row], size, 2, {
        shopName: "SMART PLAZA",
        showPrice,
      });
      assert.equal(bytes.subarray(0, 4).toString(), "%PDF");
      assert.equal(
        (bytes.toString("latin1").match(/\/Type \/Page\b/g) ?? []).length,
        2,
      );
      const [w, h] = size.split("x").map((v) => (Number(v) * 72) / 25.4);
      const box = bytes
        .toString("latin1")
        .match(/\/MediaBox \[0 0 ([\d.]+) ([\d.]+)\]/)!;
      assert(Math.abs(Number(box[1]) - w) < 0.001);
      assert(Math.abs(Number(box[2]) - h) < 0.001);
    }
  }
});
test("label generation rejects fractional copies, excess batches and missing prices", async () => {
  for (const copies of [0, 1.1, 51, NaN])
    await assert.rejects(() => labels("s", [row], "50x30", copies));
  await assert.rejects(
    () => labels("s", Array(5).fill(row), "50x30", 50),
    /200/,
  );
  await assert.rejects(() => labels("s", [row], "bad", 1), /50×30/);
  await assert.rejects(() => labels("s", [], "50x30", 1));
  await assert.rejects(
    () =>
      labels("s", [{ id: "x", name: "Unknown" }], "50x30", 1, {
        showPrice: true,
      }),
    /selling price/,
  );
});
