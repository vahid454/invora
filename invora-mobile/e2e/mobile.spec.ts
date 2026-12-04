import { test, expect } from "@playwright/test";
const branch = "11111111-1111-4111-8111-111111111111";
const customer = "22222222-2222-4222-8222-222222222222";
const unit = "33333333-3333-4333-8333-333333333333";
const product = "44444444-4444-4444-8444-444444444444";
const person = {
  id: customer,
  name: "Demo customer",
  phone: "9000000001",
  alternatePhone: "9000000002",
  address: "Demo town",
  safetyStatus: "Clear",
};
const account = {
  ...person,
  netBalance: "3500",
  lenaHai: "3500",
  denaHai: "0",
  originalDate: "2024-01-01",
  promiseDate: null,
};
const stock = {
  id: unit,
  productVariantId: product,
  description: "Galaxy S24 FE 8GB 128GB Blue",
  identifiers: ["IMEI1: 123456789012345"],
  sellingPrice: "25000.00",
  status: "InStock",
  condition: "New",
  receivedAtUtc: "2026-11-20T10:00:00Z",
};
test("real Invora startup, unified ledger, inline customer and reviewed sale work on a phone viewport", async ({
  page,
}, testInfo) => {
  const errors: string[] = [];
  page.on("pageerror", (error) => errors.push(error.message));
  const mutations: { path: string; body: any; key?: string }[] = [];
  await page.route("https://mobile-test.invora.invalid/**", async (route) => {
    const req = route.request();
    const path = new URL(req.url()).pathname.replace("/api/v1", "");
    const method = req.method();
    let data: unknown = {};
    if (method === "OPTIONS") {
      await route.fulfill({
        status: 204,
        headers: {
          "access-control-allow-origin": "*",
          "access-control-allow-headers": "*",
          "access-control-allow-methods": "*",
        },
      });
      return;
    }
    if (method === "POST" || method === "PUT")
      mutations.push({
        path,
        body: req.postDataJSON(),
        key: req.headers()["idempotency-key"],
      });
    const paged = (items: unknown[]) => ({
      items,
      totalItems: items.length,
      page: 1,
      pageSize: 20,
    });
    if (path === "/auth/mobile/login")
      data = {
        accessToken: "test-access",
        refreshToken: "test-refresh",
        expiresAtUtc: "2099-01-01T00:00:00Z",
        user: {
          id: "owner",
          login: "owner",
          displayName: "Demo Owner",
          isOwner: true,
          isActive: true,
          permissions: [],
          branchIds: [branch],
        },
      };
    else if (path === "/branches")
      data = [{ id: branch, code: "MAIN", name: "Demo shop", isActive: true }];
    else if (path === "/dashboard/summary")
      data = {
        netSales: "25000",
        paymentsReceived: "2100",
        expenses: "0",
        stockPurchaseValue: "84999",
        customerOutstanding: "3500",
        customerCredit: "0",
        financeAssigned: "22900",
      };
    else if (path === "/lenden/accounts") data = paged([account]);
    else if (path === "/lenden/summary")
      data = { accounts: 1, lenaHai: "3500", denaHai: "0" };
    else if (path === "/lenden/accounts/" + customer) data = account;
    else if (path === "/customers" && method === "POST") data = customer;
    else if (path === "/customers") data = paged([person]);
    else if (path === "/customers/" + customer)
      data = { party: person, balance: "3500" };
    else if (path.endsWith("/ledger"))
      data = {
        ...paged([
          {
            id: "entry-1",
            kind: "LenDenGiven",
            businessDate: "2024-01-01",
            debit: "3500",
            credit: "0",
            note: "Phone down payment",
          },
        ]),
        openingBalance: "0",
      };
    else if (path.endsWith("/followups"))
      data = { ...paged([]), shop: { name: "Demo shop", phone: "9000000099" } };
    else if (path === "/inventory") data = paged([stock]);
    else if (path === "/inventory/balances") data = paged([]);
    else if (path === "/brands") data = ["Samsung", "Apple"];
    else if (path === "/tax-rates")
      data = [{ id: "tax-18", name: "GST 18", rate: "18", isActive: true }];
    else if (path === "/categories")
      data = [
        { name: "Mobile", requiresImei: true, group: "Mobile" },
        { name: "Accessories", requiresImei: false, group: "Accessory" },
      ];
    else if (path === "/sales/quote")
      data = {
        total: "25000",
        received: "2100",
        cgst: "1906.78",
        sgst: "1906.78",
        igst: "0",
        financePending: "22900",
        outstanding: "0",
      };
    else if (path === "/sales" && method === "POST")
      data = { id: "sale-1", status: "Draft", total: "0" };
    else if (path === "/sales/sale-1/complete")
      data = {
        id: "sale-1",
        status: "Completed",
        number: "INV-MAIN-1",
        total: "25000",
      };
    else if (path === "/sales/sale-1")
      data = {
        id: "sale-1",
        customerId: customer,
        number: "INV-MAIN-1",
        businessDate: "2026-11-22",
        status: "Completed",
        total: "25000",
        paid: "2100",
        outstanding: "0",
        financeProvider: "BAJAJ",
        items: [
          {
            id: "line-1",
            description: stock.description,
            quantity: 1,
            unitPrice: "25000",
            discount: "0",
            total: "25000",
            returnedQuantity: 0,
          },
        ],
        returns: [],
      };
    else if (path === "/invoices/sale-1")
      data = {
        customerName: "New inline customer",
        customerPhone: "9000000088",
      };
    else if (
      [
        "/sales",
        "/purchases",
        "/payments",
        "/expenses",
        "/audit-logs",
        "/suppliers/accounts",
        "/users",
      ].includes(path)
    )
      data = paged([]);
    else if (path === "/reports/operations")
      data = { topProducts: [], aging: [] };
    else if (path === "/reports/gst") data = { sales: [], creditNotes: [] };
    else if (path === "/stock-transfers" || path === "/role-templates")
      data = [];
    else if (path === "/settings")
      data = { legalName: "Demo shop", stateCode: "23", gstRegistered: false };
    await route.fulfill({
      status: 200,
      contentType: "application/json",
      headers: { "access-control-allow-origin": "*" },
      body: JSON.stringify(data),
    });
  });
  await page.goto("/");
  await expect(page.getByText("Your shop.", { exact: false })).toBeVisible();
  await expect(page.getByText("Welcome to Expo", { exact: false })).toHaveCount(
    0,
  );
  await page.screenshot({
    path: testInfo.outputPath("01-login.png"),
    fullPage: true,
  });
  await page.getByLabel("Owner / staff login").fill("owner");
  await page.getByLabel("Password", { exact: true }).fill("synthetic-password");
  await page.getByRole("button", { name: "Open my shop" }).click();
  await expect(page.getByText("Hello, Demo.")).toBeVisible();
  await page.screenshot({
    path: testInfo.outputPath("02-dashboard.png"),
    fullPage: true,
  });
  await page.getByRole("tab", { name: "LenDen" }).click();
  await page.getByRole("button", { name: /^Filters · / }).click();
  await expect(page.getByText("Rows per page", { exact: true })).toBeVisible();
  await page
    .getByRole("button", { name: "Close filters", exact: true })
    .click();
  await expect(
    page.getByRole("button", { name: /^Original · 01 Jan 2024 Demo customer/ }),
  ).toBeVisible();
  await expect(
    page
      .getByText("Original · 01 Jan 2024", { exact: true })
      .filter({ visible: true }),
  ).toBeVisible();
  await page.screenshot({
    path: testInfo.outputPath("03-ledger.png"),
    fullPage: true,
  });
  await page
    .getByRole("button", { name: /^Original · 01 Jan 2024 Demo customer/ })
    .click();
  await expect(page.getByText("Phone down payment")).toBeVisible();
  await expect(
    page
      .getByText("₹3,500.00", { exact: false })
      .filter({ visible: true })
      .first(),
  ).toBeVisible();
  await page.getByRole("button", { name: "Go back" }).click();
  await page.getByRole("tab", { name: "Sell", exact: true }).click();
  await page.getByLabel("Model, IMEI, serial or item name").fill("Galaxy");
  await page.getByText("Add to sale", { exact: true }).click();
  await expect(page.getByText("1 phone", { exact: true })).toBeVisible();
  await page
    .getByRole("button", { name: "+ Add customer", exact: true })
    .click();
  await page
    .getByLabel("Full name", { exact: true })
    .fill("New inline customer");
  await page.getByLabel("Primary mobile").fill("9000000088");
  await page.getByRole("button", { name: "Save and select" }).click();
  await expect(
    page.getByText("New inline customer", { exact: true }),
  ).toBeVisible();
  await page
    .getByRole("button", { name: "Review & collect", exact: true })
    .click();
  await page.getByLabel("Cash received").fill("2100");
  await page.getByRole("button", { name: "BAJAJ", exact: true }).click();
  await page.getByRole("button", { name: "Review exact totals" }).click();
  await expect(
    page.getByText("Customer LenDen due: ₹0.00. Discount is already deducted."),
  ).toBeVisible();
  await page.getByRole("button", { name: "Post invoice", exact: true }).click();
  await page
    .getByRole("button", { name: "Post invoice now", exact: true })
    .click();
  await expect(page.getByText("INV-MAIN-1", { exact: true })).toBeVisible();
  await expect(
    page.getByRole("button", { name: "Print invoice", exact: true }),
  ).toBeVisible();
  await page.screenshot({
    path: testInfo.outputPath("04-invoice.png"),
    fullPage: true,
  });
  const sent = mutations.find((x) => x.path === "/sales");
  expect(sent?.body.payments).toEqual([
    { amount: "2100.00", method: 1, reference: "", note: "Mobile checkout" },
  ]);
  expect(sent?.body.items[0].stockUnitId).toBe(unit);
  expect(sent?.body.finance.provider).toBe("BAJAJ");
  expect(sent?.key).toBeTruthy();
  await page.getByRole("button", { name: "Go back" }).click();
  await page.getByRole("tab", { name: "More", exact: true }).click();
  for (const [label, heading] of [
    ["Sales & invoices", "Sales & invoices."],
    ["Purchases", "Purchases."],
    ["Payments", "Payments."],
    ["Customers & suppliers", "Customers."],
    ["Stock transfers", "Stock transfers."],
    ["Shop expenses", "Shop expenses."],
    ["Reports & exports", "Shop reports."],
    ["Shop management", "Shop management."],
  ]) {
    await page.getByRole("button", { name: label, exact: true }).click();
    await expect(
      page.getByRole("heading", { name: heading, exact: true }),
    ).toBeVisible();
    await page.getByRole("button", { name: "Go back" }).click();
  }
  await page.getByRole("tab", { name: "Stock", exact: true }).click();
  await page
    .getByRole("button", { name: "+ Receive stock", exact: true })
    .click();
  await expect(page.getByLabel("IMEI 1 *", { exact: true })).toHaveCount(1);
  await page
    .getByRole("button", { name: "+ Add another device", exact: true })
    .click();
  await expect(page.getByLabel("IMEI 1 *", { exact: true })).toHaveCount(2);
  await page
    .getByRole("button", { name: "Remove", exact: true })
    .last()
    .click();
  await expect(page.getByLabel("IMEI 1 *", { exact: true })).toHaveCount(1);
  await page.screenshot({
    path: testInfo.outputPath("06-receiving.png"),
    fullPage: true,
  });
  expect(errors).toEqual([]);
  await page.setViewportSize({ width: 360, height: 800 });
  await page.screenshot({
    path: testInfo.outputPath("05-small-phone.png"),
    fullPage: true,
  });
  expect(
    await page.evaluate(
      () => document.documentElement.scrollWidth <= window.innerWidth,
    ),
  ).toBe(true);
});
