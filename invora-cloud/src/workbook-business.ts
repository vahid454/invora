import { catalogStock, decimal, money, type Row } from "./core.js";
import { exportRecordRows } from "./reporting.js";
import { closingFigures, financePosition } from "./business-workspace.js";
export type Grid = (string | number | boolean)[][];
const numeric = (v: unknown): string | number => (v == null ? "" : Number(v));
export function businessGrids(snap: Row): Record<string, Grid> {
  const c = snap.collections ?? {},
    parties: Row[] = c.parties ?? [];
  const branch = (id: string) =>
    (c.branches ?? []).find((b: Row) => b.id === id)?.name ?? id ?? "";
  const table = (rows: Row[], headers: string[]): Grid => [
    headers,
    ...rows.map((r) =>
      headers.map((k) => {
        const v = r[k];
        return v == null
          ? ""
          : /INR$/.test(k)
            ? numeric(v)
            : typeof v === "boolean" || typeof v === "number"
              ? v
              : String(v);
      }),
    ),
  ];
  const stocks = [
    ...(c.units ?? []).map((r: Row) => ({
      ...catalogStock(
        r,
        (c.products ?? []).find((p: Row) => p.id === r.productVariantId),
      ),
      quantity: 1,
    })),
    ...(c.balances ?? []).map((r: Row) => ({
      ...catalogStock(
        r,
        (c.products ?? []).find((p: Row) => p.id === r.productVariantId),
      ),
      status: "Quantity stock",
    })),
  ];
  const directory = parties
    .filter((p) => p.type === "Customer")
    .map((p) => ({
      Customer: p.name,
      Phone: p.phone,
      "Alternate phone": p.alternatePhone,
      Address: p.address,
      "Supporting person": p.companionName,
      "Supporting phone": p.companionPhone,
      Email: p.email,
      "Safety status": p.safetyStatus ?? "Clear",
      Notes: p.notes,
      "Net balance INR": decimal(
        (c.accounts ?? [])
          .filter((a: Row) => a.partyId === p.id)
          .reduce((n: number, a: Row) => n + money(a.netBalance, true), 0),
      ),
      "Customer ID": p.id,
    }));
  const stockRows = stocks.map((r: Row) => ({
    Item: r.description ?? r.name,
    Brand: r.brand,
    Category: r.category,
    RAM: r.ram,
    ROM: r.storage,
    Colour: r.color,
    "IMEI 1": r.imei1 ?? r.identifiers?.[0] ?? "",
    "IMEI 2": r.imei2 ?? "",
    Serial: r.serial ?? "",
    Quantity: r.quantity,
    Status: r.status,
    Branch: branch(r.branchId),
    "Purchase cost INR": r.purchaseValue ?? r.cost ?? r.unitCost,
    "Selling price INR": r.sellingPrice,
    HSN: r.hsn,
    "Stock ID": r.id,
  }));
  const invoices = (kind: string) => {
    const headers = [
      "Date",
      "Number",
      "Status",
      "Customer / supplier",
      "Account customer",
      "Bill to GSTIN",
      "Phone",
      "Address",
      "Items",
      "Taxable INR",
      "CGST INR",
      "SGST INR",
      "IGST INR",
      "Discount INR",
      "Total INR",
      "Received at checkout INR",
      "Exchange INR",
      "Finance provider",
      "Finance reference",
      "Assigned to finance INR",
      "Current customer due INR",
      "Staff",
      "Note",
      "Branch",
    ];
    return table(
      exportRecordRows("/" + kind, c[kind] ?? []).map((r, i) => ({
        ...r,
        Branch: branch(c[kind][i].branchId),
      })),
      headers,
    );
  };
  const payments = [
    ...(c.payments ?? []).map((r: Row) => ({ ...r, sourceType: "Payment" })),
    ...(c.financeSettlements ?? []).map((r: Row) => ({
      ...r,
      sourceType: "Finance settlement",
    })),
    ...(c.expenses ?? []).map((r: Row) => ({
      ...r,
      direction: "Out",
      sourceType: "Expense",
    })),
  ];
  const moneyRows = exportRecordRows(
    "/payments",
    payments.map((p: Row) => ({
      ...p,
      partyName:
        parties.find((r) => r.id === p.partyId)?.name ??
        p.provider ??
        p.description,
      phone: parties.find((r) => r.id === p.partyId)?.phone,
    })),
  ).map((r, i) => ({
    ...r,
    Type: payments[i].sourceType,
    Branch: branch(payments[i].branchId),
    "Record ID": payments[i].id,
  }));
  const operations = [
    "quotations",
    "repairJobs",
    "inventoryLosses",
    "shifts",
    "dailyClosings",
    "approvals",
    "transfers",
    "creditNotes",
  ].flatMap((kind) =>
    (c[kind] ?? []).map((r: Row) => ({
      Type: kind,
      Date: r.businessDate ?? String(r.createdAtUtc ?? "").slice(0, 10),
      Reference: r.number ?? r.id,
      Customer:
        r.customerSnapshot?.name ??
        r.customerName ??
        parties.find((p) => p.id === (r.customerId ?? r.partyId))?.name ??
        "",
      Status: r.status,
      Description: r.description ?? r.issue ?? r.note,
      "Amount INR": r.total ?? r.amount ?? r.estimate,
      Branch: branch(r.branchId),
      Staff: r.actorName,
      "Record ID": r.id,
    })),
  );
  return {
    "Customer Directory": table(directory, [
      "Customer",
      "Phone",
      "Alternate phone",
      "Address",
      "Supporting person",
      "Supporting phone",
      "Email",
      "Safety status",
      "Notes",
      "Net balance INR",
      "Customer ID",
    ]),
    "Stock Register": table(stockRows, [
      "Item",
      "Brand",
      "Category",
      "RAM",
      "ROM",
      "Colour",
      "IMEI 1",
      "IMEI 2",
      "Serial",
      "Quantity",
      "Status",
      "Branch",
      "Purchase cost INR",
      "Selling price INR",
      "HSN",
      "Stock ID",
    ]),
    "Sales Register": invoices("sales"),
    "Purchase Register": invoices("purchases"),
    "Money Register": table(moneyRows, [
      "Date",
      "Type",
      "Customer / supplier",
      "Account customer",
      "Bill to GSTIN",
      "Phone",
      "Direction",
      "Amount INR",
      "Method",
      "Reference",
      "Reversed",
      "Note",
      "Staff",
      "Branch",
      "Record ID",
    ]),
    Operations: table(operations, [
      "Type",
      "Date",
      "Reference",
      "Customer",
      "Status",
      "Description",
      "Amount INR",
      "Branch",
      "Staff",
      "Record ID",
    ]),
  };
}
export function shopMetrics(snap: Row): Grid {
  const c = snap.collections ?? {},
    sums = (rows: Row[], key: string) =>
      rows.reduce((n, r) => n + money(r[key]), 0);
  const sales = (c.sales ?? []).filter((r: Row) => r.status === "Completed");
  const figures = closingFigures(
    c.payments ?? [],
    c.expenses ?? [],
    c.financeSettlements ?? [],
    "0",
  );
  const net =
    sales.reduce((n: number, r: Row) => n + money(r.total), 0) -
    sums(c.creditNotes ?? [], "total");
  const finance = (c.sales ?? [])
    .filter((r: Row) => r.finance)
    .map((r: Row) => financePosition(r, c.financeSettlements ?? []));
  return [
    ["Sales net of returns INR", Number(decimal(net))],
    ["Completed invoices", sales.length],
    [
      "Product models",
      (c.products ?? []).filter((r: Row) => r.isActive !== false).length,
    ],
    ["Brands", (c.brands ?? []).length],
    ["Categories", (c.categories ?? []).length],
    [
      "Active staff",
      (c.members ?? []).filter((r: Row) => r.isActive && !r.isOwner).length,
    ],
    [
      "Stock purchase value INR",
      Number(
        decimal(
          (c.units ?? [])
            .filter((r: Row) => r.status === "InStock")
            .reduce(
              (n: number, r: Row) => n + money(r.purchaseValue ?? r.cost),
              0,
            ) +
            (c.balances ?? []).reduce(
              (n: number, r: Row) => n + money(r.purchaseValue ?? r.costValue),
              0,
            ),
        ),
      ),
    ],
    [
      "Recorded receipts INR",
      Number(
        decimal(
          (c.payments ?? [])
            .filter((r: Row) => !r.isReversed && r.direction === "In")
            .reduce((n: number, r: Row) => n + money(r.amount), 0),
        ),
      ),
    ],
    [
      "Completed purchases",
      (c.purchases ?? []).filter((r: Row) => r.status === "Completed").length,
    ],
    [
      "Devices in stock",
      (c.units ?? []).filter((r: Row) => r.status === "InStock").length,
    ],
    [
      "Quantity items in stock",
      (c.balances ?? []).reduce(
        (n: number, r: Row) => n + Number(r.quantity ?? 0),
        0,
      ),
    ],
    ["Cash net movement INR", Number(figures.methods[0].net)],
    ["UPI net movement INR", Number(figures.methods[1].net)],
    ["Card net movement INR", Number(figures.methods[2].net)],
    ["Expenses INR", Number(decimal(sums(c.expenses ?? [], "amount")))],
    [
      "Finance remaining INR",
      Number(
        decimal(
          finance.reduce(
            (n: number, r: Row) => n + money(r.remaining, true),
            0,
          ),
        ),
      ),
    ],
    [
      "Open repairs",
      (c.repairJobs ?? []).filter(
        (r: Row) => !["Delivered", "Cancelled"].includes(r.status),
      ).length,
    ],
  ];
}
