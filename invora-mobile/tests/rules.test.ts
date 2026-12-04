import assert from "node:assert/strict";
import { test } from "node:test";
import {
  parseMoney,
  normalizeServer,
  canContact,
  addDraftItem,
  paise,
} from "../src/lib/rules.ts";
test("money preserves paise and rejects negative, fractional precision, exponents and overflow", () => {
  assert.equal(parseMoney("2100"), "2100.00");
  assert.equal(parseMoney("0.10"), "0.10");
  for (const value of [
    "-1",
    "1.001",
    "1e4",
    "NaN",
    "Infinity",
    "100000000000000",
    "1,000",
  ])
    assert.throws(() => parseMoney(value));
  assert.throws(() => parseMoney("0", "Payment", true));
  assert.equal(paise("0.29"), 29);
});
test("a physical phone is never added to a sale twice", () => {
  const phone = {
    key: "imei-unit",
    stockUnitId: "imei-unit",
    quantity: 1,
    available: 1,
  };
  const basket = addDraftItem([phone], phone);
  assert.equal(basket.length, 1);
  assert.equal(basket[0].quantity, 1);
});
test("quantity stock can increment only up to available stock", () => {
  const cable = { key: "cable", stockUnitId: null, quantity: 1, available: 2 };
  const basket = addDraftItem([cable], cable);
  assert.equal(basket[0].quantity, 2);
  assert.equal(addDraftItem(basket, cable)[0].quantity, 2);
});
test("flagged customers are excluded from contact actions", () => {
  assert.equal(canContact("Clear"), true);
  assert.equal(canContact("Blocked"), false);
  assert.equal(canContact("FraudConcern"), false);
});
test("shop addresses normalize without leaking secrets or accepting insecure public hosts", () => {
  assert.equal(
    normalizeServer("https://shop.example.com/api/v1/"),
    "https://shop.example.com",
  );
  assert.equal(
    normalizeServer("http://192.168.1.5:8080"),
    "http://192.168.1.5:8080",
  );
  for (const url of [
    "http://public.example.com",
    "ftp://shop.example.com",
    "https://user:secret@shop.example.com",
    "https://shop.example.com?token=secret",
  ])
    assert.throws(() => normalizeServer(url));
});
