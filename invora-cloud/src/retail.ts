import {canCreateLenDen,canFollowUpLenDen,requireLenDenOwner} from "./lenden-access.js";
import {activityGet} from './activity.js';
import {updateLenDenNote} from "./lenden-notes.js";
import {getDueCorrection, correctDue} from "./ledger-correction.js";
import {paymentAllocations} from "./payment-allocation.js";
import { billingIdentity, contactImport } from "./customer-tools.js";
import { businessGet, businessPost } from "./business-workspace.js";
import {
  check,
  catalogStock,
  csv,
  date,
  decimal,
  filtered,
  hash,
  id,
  money,
  MIRROR_SCHEMA_VERSION,
  now,
  openOrigins,
  page,
  PERMISSIONS,
  Problem,
  quantity,
  quote,
  ratio,
  text,
  today,
  type Row,
} from "./core.js";
import { UnitOfWork } from "./store.js";
import { matchesInvoice, invoiceFiltered } from "./reporting.js";
import { ledgerAccounts, ledgerTimeline } from "./ledger-query.js";
import { validateImport } from "./imports.js";
import {customerDealingsAllowed, customerStatusChange} from './customer-status.js';
import {createCollectionReview, requireCollectionAccess} from './collection-review.js';

import { STATES } from "./gst.js";
import { operationsGet, operationsPost } from "./operations.js";
export { STATES } from "./gst.js";
const branchRows = (u: UnitOfWork, rows: Row[], q: Row) =>
  filtered(
    rows.filter(
      (r) =>
        !r.branchId ||
        u.actor.isOwner ||
        u.actor.branchIds?.includes(r.branchId),
    ),
    q,
  );
const requireRecord = async (u: UnitOfWork, c: string, r: string) =>
  (await u.get(`${c}/${r}`))!;
function cleanParty(b: Row): Row {
  const name = text(b.name, 120),
    phone = String(b.phone ?? "").replace(/\D/g, "");
  check(/^\d{10,15}$/.test(phone), "Enter a valid customer phone number.");
  const alternatePhone = String(b.alternatePhone ?? "").replace(/\D/g, "");
  check(
    !alternatePhone || /^\d{10,15}$/.test(alternatePhone),
    "Enter a valid alternate phone number.",
  );
  const stateCode = String(b.stateCode ?? "");
  check(
    STATES.some((s) => s.code === stateCode),
    "Choose the customer state.",
  );
  const gstin = String(b.gstin ?? "")
    .trim()
    .toUpperCase();
  check(
    !gstin ||
      (/^\d{2}[A-Z0-9]{13}$/.test(gstin) && gstin.startsWith(stateCode)),
    "GSTIN must match the selected state.",
  );
  return {
    name,
    phone,
    alternatePhone,
    address: String(b.address ?? "").slice(0, 1000),
    email: String(b.email ?? "").slice(0, 200),
    stateCode,
    gstin,
    companionName: String(b.companionName ?? "").slice(0, 120),
    companionPhone: String(b.companionPhone ?? "").replace(/\D/g, ""),
    notes: String(b.notes ?? "").slice(0, 2000),
  };
}
async function product(u: UnitOfWork, b: Row, recordId?: string): Promise<Row> {
  const name = text(b.name, 150),
    category = text(b.category),
    brand = text(b.brand),
    tax = await requireRecord(u, "taxRates", text(b.taxRateId));
  const categoryRow = (await u.list("categories")).find(
    (c) => c.name === category,
  );
  check(categoryRow, "Choose an existing category.");
  check(
    (await u.list("brands")).some((c) => c.name === brand),
    "Choose an existing brand.",
  );
  const hsn = text(b.hsn, 8);
  check(/^\d{4,8}$/.test(hsn), "Enter the correct 4–8 digit HSN.");
  const serialized =
    b.serialized === true ||
    b.requiresImei === true ||
    categoryRow?.requiresImei === true ||
    categoryRow?.group === "Mobile" ||
    category === "Mobile";
  const row: Row = {
    ...b,
    id: recordId ?? id(),
    name,
    category,
    brand,
    hsn,
    taxRateId: tax.id,
    rate: tax.rate,
    serialized,
    requiresImei:
      b.requiresImei === true ||
      categoryRow?.requiresImei === true ||
      categoryRow?.group === "Mobile" ||
      category === "Mobile",
    sellingPrice: decimal(money(b.sellingPrice)),
    mrp: decimal(money(b.mrp ?? b.sellingPrice)),
    warrantyMonths: Math.max(0, Number(b.warrantyMonths) || 0),
    sku: String(b.sku || `SKU-${id().slice(0, 8)}`),
    isActive: true,
    ...(b.printedDescription === undefined ? {} : {
      printedDescription: String(b.printedDescription ?? "").trim().slice(0, 240),
    }),
  };
  delete row.repairServiceJobId;
  delete row.branchId; // Catalog models are shared; branchId only scopes approval requests.
  delete row.expectedRevision;
  delete row.changeReason;
  row.reorderLevel = Math.min(
    10000,
    Math.max(0, Math.floor(Number(b.reorderLevel ?? 3))),
  );
  if (row.barcode)
    check(
      !(await u.list("products")).some(
        (p) => p.id !== row.id && p.barcode === row.barcode,
      ),
      "This barcode already belongs to another product model.",
      409,
    );
  if (recordId) {
    const old = await requireRecord(u, "products", recordId);
    check(
      !old.repairServiceJobId,
      "Repair billing items are controlled by their repair job.",
    );
    if (b.expectedRevision !== undefined)
      check(
        Number(b.expectedRevision) === old.revision,
        "This model changed on another device. Reload before saving.",
        409,
      );
    const financialChange =
      old.sellingPrice !== row.sellingPrice ||
      old.taxRateId !== row.taxRateId ||
      old.hsn !== row.hsn;
    if (!u.actor.isOwner && financialChange) {
      const review = u.create("approvals", {
        kind: "ProductCorrection",
        branchId: u.branch(b.branchId ?? u.actor.branchIds?.[0]),
        route: `/products/${recordId}`,
        request: { ...b, expectedRevision: old.revision },
        requesterId: u.actor.id,
        requesterName: u.actor.displayName,
        status: "Pending",
        reason: "Product selling price / GST correction",
        expiresAtUtc: new Date(Date.parse(u.clock) + 86400000).toISOString(),
      });
      return { id: old.id, pendingApproval: true, approvalId: review.id };
    }
    if (old.serialized !== serialized) {
      check(
        !(await u.list("units", "productVariantId", old.id)).length &&
          !(await u.list("balances", "productVariantId", old.id)).length,
        "Tracking mode is locked once stock has been received. Keep its identities, or create a different model.",
      );
    }
    u.create("corrections", {
      productId: old.id,
      kind: "ProductMetadata",
      reason: String(b.changeReason ?? "Product details updated").slice(0, 500),
      before: old,
      after: row,
    });
  }
  u.put(`products/${row.id}`, row);
  return row;
}
async function ledger(
  u: UnitOfWork,
  partyId: string,
  branchId: string,
  debit: number,
  credit: number,
  businessDate: string,
  kind: string,
  note: string,
  sourceId: string,
) {
  const person = await requireRecord(u, "parties", partyId);
  const accountId = hash([partyId, branchId]),
    old = await u.get(`accounts/${accountId}`, false),
    balance = money(old?.netBalance, true) + debit - credit;
  money(decimal(balance), true);
  const entry = u.create("ledger", {
    partyId,
    branchId,
    debit: decimal(debit),
    credit: decimal(credit),
    businessDate: date(businessDate),
    kind,
    note,
    sourceId,
  });
  u.put(`accounts/${accountId}`, {
    ...(old ?? {}),
    id: accountId,
    partyId,
    branchId,
    name: person.name,
    phone: person.phone,
    netBalance: decimal(balance),
    updatedAtUtc: u.clock,
  });
  return entry;
}
async function receipt(
  u: UnitOfWork,
  b: Row,
  sourceId?: string,
  origin: Row = {},
  scope: "Ledger" | "Checkout" = "Ledger",
  entryKind?: string,
): Promise<Row> {
  u.allow("payments.create");
  const branch = u.branch(b.branchId),
    p = await requireRecord(u, "parties", text(b.partyId));
  // Only the posted draft's trusted completion path may receive checkout money.
  // A sourceId/allocations field supplied to /payments cannot grant that scope.
  const amount = money(b.amount);
  check(amount > 0, "Payment must be greater than zero.");
  check([1, 2, 3, 4, 5, 6].includes(b.method), "Choose a payment method.");
  date(b.businessDate);
  if (p.type === "Customer" && b.refund !== true && scope !== "Checkout")
    requireCollectionAccess(u, p, {branchId: branch, amount: decimal(amount), businessDate: b.businessDate, operation: 'Receipt'});
  const refund = b.refund === true;
  if (p.type === 'Customer' && refund && !sourceId) requireLenDenOwner(u.actor,'pay out against an existing customer account');
  const eligible = p.type === "Customer" && !refund && scope === "Ledger";
  check(b.allocations == null || Array.isArray(b.allocations), "Choose valid payment allocations.");
  check(eligible || !b.allocations?.length, "Selected dues are only supported for customer collections.");
  const allocations = eligible ? paymentAllocations(
    b.allocations?.length ? await u.list("ledger", "partyId", p.id) : [], b, p.id, branch,
  ) : [];
  const payment = u.create("payments", {
      partyId: p.id,
      partyName: p.name,
      partyType: p.type,
      branchId: branch,
      amount: decimal(amount),
      method: b.method,
      businessDate: b.businessDate,
      reference: String(b.reference ?? ""),
      note: String(b.note ?? ""),
      refund,
      direction: (p.type === "Supplier" ? !refund : refund) ? "Out" : "In",
      isReversed: false,
      canReverse: !(refund && sourceId),
      sourceId: sourceId ?? null,
      allocationMode: allocations.length ? "Selected" : "Automatic",
      allocations,
      ...(entryKind ? {sourceKind: "LenDen"} : {}),
    });
  if (allocations.length) {
    for (const a of allocations) {
      const entry = await ledger(u, p.id, branch, 0, money(a.amount), b.businessDate,
        entryKind ?? "PaymentReceived", b.note ?? "", payment.id);
      u.put(`ledger/${entry.id}`, {...entry, allocationMode: "Selected", targetEntryId: a.entryId,
        targetSourceId: a.sourceId, allocationOriginalDate: a.originalDate, allocationLabel: a.label});
    }
    return payment;
  }
  const supplier = p.type === "Supplier";
  const entry = await ledger(
    u,
    p.id,
    branch,
    supplier ? (!refund ? 0 : amount) : refund ? amount : 0,
    supplier ? (!refund ? amount : 0) : refund ? 0 : amount,
    b.businessDate,
    entryKind ?? (refund ? "PaymentRefund" : "PaymentReceived"),
    b.note ?? "",
    payment.id,
  );
  if (Object.keys(origin).length)
    u.put(`ledger/${entry.id}`, { ...entry, ...origin });
  return payment;
}
async function receiveStock(
  u: UnitOfWork,
  p: Row,
  branch: string,
  qty: number,
  cost: number,
  devices: Row[],
  source: string,
  purchaseValue = cost,
  totals?: { cost: number; purchase: number },
) {
  check(
    !p.repairServiceJobId,
    "A repair service is billed from its job, not received as physical stock.",
  );
  const received: Row[] = [];
  const totalCost = totals?.cost ?? cost * qty,
    totalPurchase = totals?.purchase ?? purchaseValue * qty;
  money(decimal(totalCost));
  money(decimal(totalPurchase));
  const share = (total: number, index: number) =>
    Math.floor(total / qty) + (index < total % qty ? 1 : 0);
  check(
    !p.serialized || qty <= 40,
    "Receive at most 40 identified devices per batch.",
  );
  check(
    !p.serialized || devices.length === qty,
    "Enter identity details for every phone.",
  );
  if (p.serialized) {
    for (const [index, raw] of devices.entries()) {
      const d = raw.device ?? raw;
      const imei = String(d.imei1 ?? "").trim(),
        imei2 = String(d.imei2 ?? "").trim(),
        serial = String(d.serial ?? "").trim();
      check(
        !p.requiresImei || /^\d{15}$/.test(imei),
        "Each mobile needs a 15-digit IMEI.",
      );
      check(!imei2 || /^\d{15}$/.test(imei2), "IMEI 2 must contain 15 digits.");
      check(imei || serial, "Enter IMEI or serial for each tracked item.");
      for (const identifier of [imei, imei2, serial].filter(Boolean)) {
        const identity = hash(identifier.toUpperCase());
        check(
          !(await u.get(`identities/${identity}`, false)),
          "IMEI or serial already exists in this shop.",
          409,
        );
        u.put(`identities/${identity}`, {
          productVariantId: p.id,
          unitId: null,
          value: identifier,
        });
      }
      const unit = u.create("units", {
        productVariantId: p.id,
        branchId: branch,
        description: [
          p.brand,
          p.name,
          raw.ram ?? p.ram,
          raw.storage ?? p.storage,
          raw.color ?? p.color,
        ]
          .filter(Boolean)
          .join(" "),
        name: p.name,
        brand: p.brand,
        category: p.category,
        sku: p.sku,
        modelCode: String(raw.modelCode || p.modelCode || "").slice(0, 80),
        manufactured: String(raw.manufactured ?? "").slice(0, 80),
        manufacturerPartNumber: String(raw.manufacturerPartNumber ?? "").slice(
          0,
          80,
        ),
        labelSource: raw.labelSource ?? p.labelSource ?? null,
        printedDescription: String(raw.printedDescription ?? "").trim().slice(0, 240),
        manufacturerSku: raw.manufacturerSku ?? p.manufacturerSku ?? "",
        ram: raw.ram ?? p.ram ?? "",
        storage: raw.storage ?? p.storage ?? "",
        color: raw.color ?? p.color ?? "",
        imei1: imei,
        imei2,
        serial,
        identifiers: [
          imei ? `IMEI: ${imei}` : "",
          imei2 ? `IMEI2: ${imei2}` : "",
          serial ? `Serial: ${serial}` : "",
        ].filter(Boolean),
        cost: decimal(share(totalCost, index)),
        purchaseValue: decimal(share(totalPurchase, index)),
        sellingPrice: decimal(money(raw.sellingPrice ?? p.sellingPrice)),
        condition: p.condition ?? "New",
        status: "InStock",
        receivedAtUtc: u.clock,
        sourceId: source,
        notes: p.notes ?? "",
        batteryHealth: p.batteryHealth ?? null,
      });
      received.push(unit);
      for (const identifier of [imei, imei2, serial].filter(Boolean))
        u.put(`identities/${hash(identifier.toUpperCase())}`, {
          productVariantId: p.id,
          unitId: unit.id,
          value: identifier,
        });
    }
  } else {
    const balanceId = hash([p.id, branch]),
      old = await u.get(`balances/${balanceId}`, false);
    u.put(`balances/${balanceId}`, {
      ...(old ?? {}),
      id: balanceId,
      productVariantId: p.id,
      branchId: branch,
      name: p.name,
      brand: p.brand,
      category: p.category,
      quantity: Number(old?.quantity ?? 0) + qty,
      purchaseValue: decimal(money(old?.purchaseValue) + totalPurchase),
      costValue: decimal(money(old?.costValue) + totalCost),
      sellingPrice: p.sellingPrice,
    });
  }
  return received;
}
export async function saleQuote(
  u: UnitOfWork,
  b: Row,
  purchase = false,
  completingDraftId?: string,
): Promise<Row> {
  if (b.dueDate) date(b.dueDate);
  if (!purchase && b.exchange) {
    u.allow("used-devices.manage");
    check(
      String(b.exchange.oldDevice?.name ?? "").trim().length > 0,
      "Enter the old phone model for the exchange.",
    );
    check(
      String(b.exchange.oldDevice?.name ?? "").length <= 150,
      "Old phone model must be 150 characters or fewer.",
    );
    check(
      String(b.exchange.oldDevice?.brand ?? "").length <= 200,
      "Old phone brand is too long.",
    );
    check(money(b.exchange.amount) > 0, "Enter the exchange value.");
    check(
      !b.exchange.device?.imei1 || /^\d{15}$/.test(b.exchange.device.imei1),
      "Old phone IMEI must contain 15 digits.",
    );
    check(
      !b.exchange.aadhaarLastFour || /^\d{4}$/.test(b.exchange.aadhaarLastFour),
      "Store only the last four Aadhaar digits.",
    );
  }
  if (!purchase && b.customerId) {
    const customer = await requireRecord(u, "parties", b.customerId);
    check(
      customerDealingsAllowed(customer),
      "New sales are blocked for this internally flagged customer.",
      403,
    );
  }
  u.branch(b.branchId);
  const settings = await requireRecord(u, "config", "settings");
  check(
    !settings.gstRegistered ||
      (/^\d{2}[A-Z0-9]{13}$/.test(settings.gstin ?? "") &&
        String(settings.gstin).startsWith(settings.stateCode)),
    "Complete the shop GSTIN/state settings before GST billing.",
  );
  if (!purchase)
    check(
      STATES.some((s) => s.code === b.supplyStateCode),
      "Choose the delivery / place-of-supply state.",
    );
  const products: Row[] = [];
  for (const line of b.items ?? [])
    products.push(
      await requireRecord(u, "products", text(line.productVariantId)),
    );
  const q = quote(b, products, settings, purchase);
  const seenUnits = new Set<string>(),
    counted = new Map<string, number>();
  let priceReduction = 0;
  if (!purchase)
    for (const line of q.items) {
      const p = products.find((p) => p.id === line.productVariantId)!;
      if (p.serialized)
        check(
          line.stockUnitId,
          "Choose the individual device IMEI / serial before billing.",
        );
      if (line.stockUnitId) {
        check(
          !seenUnits.has(line.stockUnitId),
          "The same device was added twice.",
        );
        seenUnits.add(line.stockUnitId);
      } else if (!p.repairServiceJobId) {
        const required = (counted.get(p.id) ?? 0) + line.quantity;
        counted.set(p.id, required);
        const balance = await u.get(
          `balances/${hash([p.id, b.branchId])}`,
          false,
        );
        check(
          Number(balance?.quantity ?? 0) >= required,
          "Not enough quantity remains for this item.",
          409,
        );
      }
      let price = products.find(
        (p) => p.id === line.productVariantId,
      )!.sellingPrice;
      if (line.stockUnitId) {
        const unit = await requireRecord(u, "units", line.stockUnitId);
        check(
          unit.productVariantId === line.productVariantId &&
            unit.branchId === b.branchId &&
            unit.status === "InStock",
          "This phone is no longer available.",
          409,
        );
        line.description = catalogStock(unit, p).description;
        line.identifiers = unit.identifiers;
        price = unit.sellingPrice ?? price;
      }
      const actual = money(line.unitPrice),
        rate =
          settings.gstRegistered && !settings.compositionDealer
            ? money(p.rate)
            : 0;
      const actualGross =
        line.taxInclusive === false
          ? actual + ratio(actual, rate, 10000)
          : actual;
      priceReduction +=
        Math.max(0, money(price) - actualGross) * line.quantity +
        (line.taxInclusive === false
          ? money(line.discount) + ratio(money(line.discount), rate, 10000)
          : money(line.discount));
      if (p.repairServiceJobId) {
        check(
          b.repairJobId === p.repairServiceJobId,
          "Bill this service from its repair job.",
        );
        const job = await requireRecord(u, "repairJobs", p.repairServiceJobId);
        u.branch(job.branchId);
        check(
          job.status === "Ready" &&
            !job.billedSaleId &&
            job.customerId === b.customerId &&
            job.branchId === b.branchId &&
            job.serviceProductId === p.id &&
            job.approvedEstimate === job.estimate,
          "Repair must be ready, approved and not already invoiced.",
          409,
        );
        check(
          line.quantity === 1 &&
            money(line.total) <= money(job.approvedEstimate),
          "Repair charge exceeds the approved estimate. Obtain customer approval first.",
        );
      }
    }
  const accountCustomer =
    !purchase && b.customerId
      ? await requireRecord(u, "parties", b.customerId)
      : null;
  const billToSnapshot = purchase
    ? null
    : b.billingDetails
      ? billingIdentity(b.billingDetails)
      : accountCustomer;
  const { quoteToken: ignored, approvalId: ignoredApproval, ...request } = b;
  const quoteToken = hash({
    request,
    billToSnapshot,
    accountContact: accountCustomer
      ? {
          id: accountCustomer.id,
          name: accountCustomer.name,
          phone: accountCustomer.phone,
        }
      : null,
    settings: {
      stateCode: settings.stateCode,
      gstRegistered: settings.gstRegistered,
      compositionDealer: settings.compositionDealer,
      gstin: settings.gstin ?? "",
    },
    products: products.map((p) => ({
      id: p.id,
      rate: p.rate,
      hsn: p.hsn,
      sellingPrice: p.sellingPrice,
    })),
    lines: q.items.map(({ id, ...l }: Row) => l),
  });
  const discountValue = money(b.checkoutDiscount) + priceReduction;
  const basis = money(q.total) + discountValue;
  const limit = u.actor.permissions?.includes("sales.discount")
    ? money(u.actor.discountLimitPercent ?? "100")
    : 0;
  let requiresApproval =
    !purchase &&
    !u.actor.isOwner &&
    discountValue > 0 &&
    BigInt(discountValue) * 10000n > BigInt(basis) * BigInt(limit);
  if (requiresApproval && b.approvalId) {
    const a = await u.get(`approvals/${text(b.approvalId)}`, false);
    if (
      a?.kind === "SaleDiscount" &&
      a.status === "Approved" &&
      a.requesterId === u.actor.id &&
      a.branchId === b.branchId &&
      a.quoteToken === quoteToken &&
      a.expiresAtUtc >= u.clock &&
      (!a.boundSaleId || a.boundSaleId === completingDraftId)
    )
      requiresApproval = false;
  }
  return {
    ...q,
    billToSnapshot,
    accountCustomer: accountCustomer
      ? {
          id: accountCustomer.id,
          name: accountCustomer.name,
          phone: accountCustomer.phone,
        }
      : null,
    gstMode: settings.compositionDealer
      ? "Composition"
      : settings.gstRegistered
        ? "Regular"
        : "Unregistered",
    gstNotice: settings.compositionDealer
      ? "Bill of supply; GST is not charged separately."
      : settings.gstRegistered
        ? "GST calculated from the item rate and place of supply."
        : "Shop is not configured as GST registered. GST has not been charged.",
    requiresApproval,
    discountValue: decimal(discountValue),
    quoteToken,
    supplyStateCode: b.supplyStateCode,
    supplyStateName:
      STATES.find((s) => s.code === b.supplyStateCode)?.name ?? "",
    cess: "0.00",
    received: q.paid,
    exchange: decimal(money(b.exchange?.amount)),
    financePending: q.financeAssigned,
    customerDownPayment: decimal(money(q.total) - money(q.financeAssigned)),
    beforeDiscountTotal: decimal(money(q.total) + money(q.checkoutDiscount)),
  };
}
async function accounts(u: UnitOfWork, q: Row): Promise<Row[]> {
  const scope = { branchId: q.branchId };
  const [balances, parties, entries, followups] = await Promise.all([
    u.list("accounts"),
    u.list("parties"),
    u.list("ledger"),
    u.list("followups"),
  ]);
  return ledgerAccounts(
    branchRows(u, balances, scope),
    parties,
    branchRows(u, entries, scope),
    branchRows(u, followups, scope),
    q,
  );
}
export async function getRoute(
  u: UnitOfWork,
  path: string,
  q: Row,
): Promise<any> {
  const parts = path.split("/").filter(Boolean),
    base = parts[0],
    recordId = parts[1];
  if(base==='staff-activity'||base==='audit-logs')return activityGet(u,path,q);
  if (
    ["daily-closing", "finance", "workspace-health", "owner-alerts"].includes(
      base,
    ) ||
    ((base === "inventory" || base === "customers") && parts[2] === "history")
  )
    return businessGet(u, path, q);
  if (["repairs", "shifts", "approvals"].includes(base))
    return operationsGet(u, path, q);
  if (path === "/me") return u.actor;
  if (path === "/business") return requireRecord(u, "config", "business");
  if (path === "/branches") {
    const rows = await u.list("branches");
    return rows.filter(
      (b) =>
        b.isActive && (u.actor.isOwner || u.actor.branchIds.includes(b.id)),
    );
  }
  if (path === "/workspace/bootstrap") {
    const [business, branches, billing, states, license] = await Promise.all([
      getRoute(u, "/business", {}),
      getRoute(u, "/branches", {}),
      getRoute(u, "/billing-context", {}),
      getRoute(u, "/gst-states", {}),
      import("./licensing.js").then((m) =>
        m.getLicense({ ...u.actor, shopId: u.shopId }, false),
      ),
    ]);
    return { business, branches, billing, states, license };
  }
  if (path === "/catalog/lookups") {
    const [categories, brands, taxes] = await Promise.all([
      u.list("categories"),
      u.list("brands"),
      u.list("taxRates"),
    ]);
    return { categories, brands, taxes };
  }
  if (path === "/settings") {
    u.allow("settings.manage");
    return requireRecord(u, "config", "settings");
  }
  if (path === "/billing-context") {
    const s = await requireRecord(u, "config", "settings");
    return {
      stateCode: s.stateCode,
      gstRegistered: s.gstRegistered,
      compositionDealer: s.compositionDealer,
    };
  }
  if (path === "/gst-states") return STATES;
  if (path === "/permissions") {
    u.allow("users.manage");
    return PERMISSIONS;
  }
  if (path === "/sync/status") {
    u.allow("settings.manage");
    const value = (await u.get("publicStatus/sync", false)) ?? {};
    const shop = await u.tx.get(u.ref("config/business").parent.parent!);
    const currentRevision = Number(shop.get("revision") ?? 0);
    const workbook = await u.get("integrations/sheets", false);
    return {
      ...value,
      ...(workbook?.spreadsheetId && /^[\w-]{20,100}$/.test(workbook.spreadsheetId) ? {workbookUrl:`https://docs.google.com/spreadsheets/d/${workbook.spreadsheetId}/edit`,workbookOwnerEmail:workbook.linkedOwnerEmail,workbookName:workbook.workbookName} : {}),
      backup:
        value.backup === "not_configured" && process.env.INVORA_BACKUP_BUCKET
          ? "scheduled"
          : value.backup,
      backupSchedule: "Daily at 9 PM · Asia/Kolkata",
      backupBehind: Number(value.lastBackupRevision ?? -1) < currentRevision,
      currentRevision,
      sheets:
        value.sheets === "synced" &&
        (Number(value.lastMirroredRevision ?? 0) < currentRevision ||
          value.mirrorSchemaVersion !== MIRROR_SCHEMA_VERSION)
          ? "pending"
          : value.sheets,
    };
  }
  if (["categories", "brands", "tax-rates"].includes(base))
    return u.list(base === "tax-rates" ? "taxRates" : base);
  if (path === "/accessory-billing-defaults") {
    const products = await u.list("products");
    return (await u.list("categories")).map((c) => ({
      category: c.name,
      hsn: products.find((p) => p.category === c.name)?.hsn ?? "",
      taxRateId: products.find((p) => p.category === c.name)?.taxRateId ?? "",
      requiresImei: c.requiresImei,
    }));
  }
  if (base === "quotations") {
    u.allow("sales.view");
    if (recordId) {
      const row = await requireRecord(u, "quotations", recordId);
      u.branch(row.branchId);
      return stockVisibility(u, row);
    }
    return page(
      branchRows(u, await u.list("quotations"), q)
        .sort((a, b) => b.createdAtUtc.localeCompare(a.createdAtUtc))
        .map((r) => stockVisibility(u, r)),
      q,
    );
  }
  if (base === "customers" || base === "suppliers") {
    u.allow(base === "customers" ? "customers.view" : "suppliers.view");
    const type = base === "customers" ? "Customer" : "Supplier";
    if (!recordId)
      return page(filtered(await u.list("parties", "type", type), q), q);
    const p = await requireRecord(u, "parties", recordId);
    check(p.type === type, "Party type does not match.", 404);
    if (parts[2] === "open-dues") {
      check(type === "Customer", "Choose a customer.");
      u.allow("customers.credit.view");
      const branch = u.branch(q.branchId);
      const entries = await u.list("ledger", "partyId", recordId);
      return {items: openOrigins(entries.filter(e => e.branchId === branch)).map(e => ({
        id: e.id, sourceId: e.sourceId ?? null, businessDate: e.businessDate,
        label: e.sourceReference || e.note || e.kind, note: e.note ?? "",
        originalAmount: e.sourceOriginalAmount ?? e.debit, remaining: decimal(e.remaining),
      }))};
    }
    if (parts[2] === "ledger") {
      u.allow("customers.credit.view");
      return page(
        ledgerTimeline(
          branchRows(u, await u.list("ledger", "partyId", recordId), {
            branchId: q.branchId,
          }),
          q,
        ),
        q,
      );
    }
    if (parts[2] === "followups") {
      u.allow("customers.credit.view");
      return page(
        branchRows(u, await u.list("followups", "customerId", recordId), q),
        q,
      );
    }
    const canCredit =
      u.actor.isOwner || u.actor.permissions?.includes("customers.credit.view");
    const allAccounts = await u.list("accounts", "partyId", recordId);
    const rows = canCredit ? branchRows(u, allAccounts, q) : [];
    return {
      party: {...p,hasLedgerHistory:allAccounts.length>0},
      ...(canCredit
        ? {
            balance: decimal(
              rows.reduce((a, r) => a + money(r.netBalance, true), 0),
            ),
          }
        : {}),
      notes: canCredit
        ? branchRows(
            u,
            await u.list("followups", "customerId", recordId),
            q,
          ).map((n) => ({ ...n, text: n.note }))
        : [],
    };
  }
  if (base === "lenden") {
    if (recordId === "entries" && parts[2] && parts[3] === "corrections")
      return getDueCorrection(u, parts[2]);

    u.allow("customers.credit.view");
    if (parts[1] === "accounts" && recordId && parts[3] === "reminder") {
      const p = await requireRecord(u, "parties", parts[2]);
      check(
        p.safetyStatus === "Clear" || !p.safetyStatus,
        "Reminders and calls are disabled for this internally flagged customer.",
        403,
      );
      const rows = (await accounts(u, { ...q, filter: "owed" })).filter(
          (a) => a.id === p.id,
        ),
        shop = await requireRecord(u, "config", "business");
      check(rows.length > 0, "No amount is currently due from this customer.");
      const remaining = decimal(rows.reduce((sum, row) => sum + money(row.lenaHai), 0));
      const datedAmounts = new Map<string, number>();
      for (const row of rows) {
        for (const origin of row.origins ?? []) {
          if (!/^\d{4}-\d{2}-\d{2}$/.test(origin.businessDate ?? "")) continue;
          datedAmounts.set(origin.businessDate,
            (datedAmounts.get(origin.businessDate) ?? 0) + money(origin.remaining));
        }
      }
      const dueDates = [...datedAmounts].sort(([a], [b]) => a.localeCompare(b))
        .map(([date, amount]) => `${date.split("-").reverse().join("/")} से — ₹${decimal(amount)} बाकी`);
      const dateDetails = dueDates.length ? `\n\nबकाया विवरण:\n${dueDates.join("\n")}` : "";
      return {
        phone: p.phone,
        message: `नमस्ते ${p.name} जी,\n\n${shop.tradeName} पर आपका कुल ₹${remaining} भुगतान बाकी है।${dateDetails}\n\nकृपया जल्द भुगतान करें ताकि दुकान के रिकॉर्ड में डिफॉल्टर की स्थिति से बचा जा सके। यदि आपको और समय चाहिए, तो कृपया हमसे संपर्क करके बात करें।\n\nधन्यवाद,\n${shop.tradeName}`,
      };
    }
    const rows = await accounts(u, q);
    // Compute totals before slicing so the amount always covers the full filter.
    const summary = {
      accounts: rows.length,
      lenaHai: decimal(rows.reduce((a, r) => a + money(r.lenaHai), 0)),
      denaHai: decimal(rows.reduce((a, r) => a + money(r.denaHai), 0)),
    };
    if (parts[1] === "summary") return summary;
    return { ...page(rows, q), summary };
  }
  if (path === "/dashboard/actions") {
    u.allow("reports.view");
    const canCredit =
        u.actor.isOwner ||
        u.actor.permissions?.includes("customers.credit.view"),
      canStock =
        u.actor.isOwner || u.actor.permissions?.includes("inventory.view");
    const canRepair = u.actor.isOwner || u.actor.permissions?.includes("repairs.view");
    const [rows, stock, jobs] = await Promise.all([
      canCredit ? accounts(u, { branchId: q.branchId }) : [],
      canStock
        ? readStock(u, { branchId: q.branchId, availableOnly: true })
        : null,
      canRepair ? u.list("repairJobs") : [],
    ]);
    const stocks = stock?.rows ?? [];
    const actions: Row[] = [];
    for (const r of rows
      .filter(
        (r) =>
          (!r.safetyStatus || r.safetyStatus === "Clear") &&
          money(r.lenaHai) > 0 &&
          r.nextDueOrPromise &&
          r.nextDueOrPromise < today(),
      )
      .slice(0, 5))
      actions.push({
        kind: "collection",
        title: r.name,
        subtitle: `Promise / due ${r.nextDueOrPromise}`,
        customerId: r.id,
        amount: r.lenaHai,
      });
    for (const r of stocks
      .filter(
        (r) =>
          r.kind === "quantity" &&
          r.quantity <=
            Number(stock?.productById.get(r.productVariantId)?.reorderLevel ?? 3),
      )
      .slice(0, 5))
      actions.push({
        kind: "stock",
        title: r.description,
        subtitle: `${r.quantity} left · review reorder`,
        productVariantId: r.productVariantId,
      });
    const cutoff = new Date(Date.parse(u.clock) - 60 * 86400000).toISOString();
    for (const r of stocks
      .filter((r) => r.kind === "unit" && r.receivedAtUtc < cutoff)
      .slice(0, 4))
      actions.push({
        kind: "stock",
        title: r.name,
        subtitle: "In stock for over 60 days",
        productVariantId: r.productVariantId,
      });
    if (canRepair)
      for (const j of branchRows(u, jobs, {
        branchId: q.branchId,
      })
        .filter((j) => j.status === "Ready")
        .slice(0, 4))
        actions.push({
          kind: "repair",
          title: j.number,
          subtitle: `${j.model} · ready for delivery`,
          jobId: j.id,
        });
    return { actions };
  }
  if (base === "products") {
    u.allow("inventory.view");
    return recordId
      ? requireRecord(u, "products", recordId)
      : page(
          filtered(
            (await u.list("products")).filter((p) => !p.repairServiceJobId),
            q,
          ),
          q,
        );
  }
  if (base === "inventory") {
    u.allow("inventory.view");
    if (parts[1] === "groups") {
      const { rows: stocks, productById } = await readStock(u, q);
      const groups = new Map<string, Row>();
      for (const r of stocks) {
        const p = productById.get(r.productVariantId);
        if (!p) continue;
        const group = groups.get(p.id) ?? {
          ...p,
          kind: "group",
          totalQuantity: 0,
          availableQuantity: 0,
          soldQuantity: 0,
        };
        group.totalQuantity += r.quantity;
        group.availableQuantity += r.status === "InStock" ? r.quantity : 0;
        group.soldQuantity += r.status === "Sold" ? r.quantity : 0;
        groups.set(p.id, group);
      }
      return page(
        [...groups.values()].map((r) => stockVisibility(u, r)),
        q,
      );
    }
    if (parts[1] === "stock") {
      const { rows } = await readStock(u, q);
      return page(rows, q);
    }
    if (parts[1] === "scan") {
      const code = String(q.code ?? q.value ?? q.query ?? "").trim(),
        tail = code.startsWith("INVORA:") ? code.split(":").at(-1)! : code;
      check(
        code.length <= 250 && /^[a-zA-Z0-9][a-zA-Z0-9_./ -]{0,149}$/.test(tail),
        "Enter a valid IMEI, serial, barcode or shop label.",
      );
      if (code.startsWith("INVORA:"))
        check(
          code.split(":").length === 3 && code.split(":")[1] === u.shopId,
          "This label belongs to another shop.",
          404,
        );
      const identity = await u.get(
        `identities/${hash(tail.toUpperCase())}`,
        false,
      );
      check(
        !tail.includes("/") || identity,
        "Enter a valid IMEI, serial, barcode or shop label.",
      );
      const unit = identity?.unitId
        ? await u.get(`units/${identity.unitId}`)
        : tail.includes("/") ? null : await u.get(`units/${tail}`, false);
      if (unit) {
        u.branch(unit.branchId);
        const product = await requireRecord(u, "products", unit.productVariantId);
        const safeUnit = stockVisibility(u, catalogStock(unit, product));
        return {
          kind: "unit",
          id: unit.id,
          stockUnitId: unit.id,
          productVariantId: unit.productVariantId,
          description: safeUnit.description,
          unit: safeUnit,
          product: stockVisibility(u, product),
        };
      }
      const p =
        (await u.get(`products/${tail}`, false)) ??
        (await u.list("products")).find(
          (p) => p.barcode === code || p.sku === code,
        );
      check(p, "No shop item matches this QR, IMEI or serial.", 404);
      return {
        kind: "product",
        id: p.id,
        productVariantId: p.id,
        description: p.name,
        product: stockVisibility(u, p),
      };
    }
    if (parts[1] === "balances") {
      const products = await u.list("products");
      const rows = branchRows(u, await u.list("balances"), q)
        .map((r) => ({
          ...r,
          category:
            products.find((p) => p.id === r.productVariantId)?.category ??
            r.category,
          brand:
            products.find((p) => p.id === r.productVariantId)?.brand ?? r.brand,
          status: r.quantity > 0 ? "InStock" : "OutOfStock",
        }))
        .filter(
          (r) =>
            (!q.status || q.status === r.status) &&
            (!q.category || q.category === r.category) &&
            (!q.brand || q.brand === r.brand),
        );
      return page(
        filtered(
          rows.map((r) => stockVisibility(u, r)),
          q,
        ),
        q,
      );
    }
    if (parts[2] === "details") {
      const unit = await requireRecord(u, "units", recordId);
      u.branch(unit.branchId);
      return {
        unit: stockVisibility(
          u,
          catalogStock(
            unit,
            await requireRecord(u, "products", unit.productVariantId),
          ),
        ),
        current: stockVisibility(
          u,
          catalogStock(
            unit,
            await requireRecord(u, "products", unit.productVariantId),
          ),
        ),
        model: await requireRecord(u, "products", unit.productVariantId),
        revision: unit.revision,
        canEdit:
          unit.status === "InStock" &&
          (u.actor.isOwner || u.actor.permissions.includes("inventory.adjust")),
        history: (await u.list("corrections", "unitId", unit.id)).map((r) =>
          stockVisibility(u, r),
        ),
      };
    }
    const models = await u.list("products");
    let rows = branchRows(
      u,
      (await u.list("units")).map((r) =>
        catalogStock(
          r,
          models.find((p) => p.id === r.productVariantId),
        ),
      ),
      q,
    );
    rows = rows.filter(
      (r) =>
        (!q.productVariantId || r.productVariantId === q.productVariantId) &&
        (!q.status || r.status === q.status) &&
        (!q.brand || r.brand === q.brand) &&
        (!q.category || r.category === q.category),
    );
    if (
      !u.actor.isOwner &&
      !u.actor.permissions?.includes("inventory.cost.view")
    )
      rows = rows.map(({ cost, purchaseValue, ...r }) => r);
    return page(filtered(rows, q), q);
  }
  const collections: Row = {
    sales: "sales",
    purchases: "purchases",
    payments: "payments",
    expenses: "expenses",
    "stock-transfers": "transfers",
    "used-devices": "units",
    users: "members",
    "audit-logs": "audit",
  };
  if (collections[base]) {
    const permission: Row = {
      sales: "sales.view",
      purchases: "purchases.view",
      payments: "payments.view",
      expenses: "expenses.manage",
      "stock-transfers": "transfers.manage",
      "used-devices": "used-devices.manage",
      users: "users.manage",
      "audit-logs": "audit.view",
    };
    u.allow(permission[base]);
    if (recordId && recordId !== "page") {
      const row = await requireRecord(u, collections[base], recordId);
      if (row.branchId) u.branch(row.branchId);
      if (parts[2] === "draft") {
        check(row.status === "Draft", "Only drafts can be recovered.");
        return row.request;
      }
      if (base === "sales" && row.status === "Completed") {
        const entries = branchRows(
          u,
          await u.list("ledger", "partyId", row.partyId),
          { branchId: row.branchId },
        );
        row.outstanding = decimal(
          openOrigins(entries)
            .filter((e) => e.sourceId === row.id)
            .reduce((n, e) => n + e.remaining, 0),
        );
      }
      if (base === "sales")
        row.invoiceNotes = (
          await u.list("followups", "customerId", row.partyId)
        ).filter((n) => n.invoiceId === row.id && !n.initialInvoiceNote);
      return base === "sales" ? saleDto(u, row) : row;
    }
    let rows = branchRows(u, await u.list(collections[base]), q);
    if (base === "sales") {
      const catalog = await u.list("products");
      rows = rows.filter(
        (r) =>
          (!q.actorId || r.actorId === q.actorId) &&
          (!q.productVariantId ||
            r.items?.some(
              (l: Row) => l.productVariantId === q.productVariantId,
            )) &&
          (!q.brand ||
            r.items?.some(
              (l: Row) =>
                (l.brand ??
                  catalog.find((p) => p.id === l.productVariantId)?.brand) ===
                q.brand,
            )) &&
          (!q.category ||
            r.items?.some(
              (l: Row) =>
                (l.category ??
                  catalog.find((p) => p.id === l.productVariantId)
                    ?.category) === q.category,
            )),
      );
    }
    if (base === 'payments') {
      const parties = new Map((await u.list('parties')).map(p=>[p.id,p.type]));
      rows=rows.map(p=>({...p,partyType:parties.get(p.partyId)??p.partyType}));
    }
    if (base === "payments" && q.method)
      rows = rows.filter((p) => p.method === Number(q.method));
    if (base === "used-devices")
      rows = rows.filter((r) => r.condition === "Used");
    const provider = q.financeProvider ?? q.finance;
    if (provider) rows = rows.filter((r) => r.finance?.provider === provider);
    if (base === "sales") {
      const entries = branchRows(u, await u.list("ledger"), {}),
        origins = openOrigins(entries);
      rows = rows.map((row) => ({
        ...row,
        outstanding:
          row.status === "Completed"
            ? decimal(
                origins
                  .filter((e) => e.sourceId === row.id)
                  .reduce((n, e) => n + e.remaining, 0),
              )
            : row.outstanding,
      }));
    }
    if (base === "sales") rows = rows.map((r) => saleDto(u, r));
    rows.sort((a, b) =>
      String(b.businessDate ?? b.createdAtUtc ?? "").localeCompare(
        String(a.businessDate ?? a.createdAtUtc ?? ""),
      ),
    );
    return base === "stock-transfers" ? rows : page(rows, q);
  }
  if (base === "dashboard" || base === "reports") return reports(u, path, q);
  throw new Problem(404, "This Invora feature route is unavailable.");
}

export async function postRoute(
  u: UnitOfWork,
  path: string,
  b: Row,
  method = "POST",
): Promise<any> {
  const parts = path.split("/").filter(Boolean),
    base = parts[0],
    recordId = parts[1];
  if (["daily-closing", "finance"].includes(base))
    return businessPost(u, path, b);
  if (["repairs", "shifts", "approvals"].includes(base))
    return operationsPost(u, path, b);
  if (base === "settings" || base === "business") {
    u.allow("settings.manage");
    const old = await requireRecord(
      u,
      "config",
      base === "business" ? "business" : "settings",
    );
    if (base === "settings") {
      check(
        STATES.some((s) => s.code === b.stateCode),
        "Choose the shop state.",
      );
      if (b.gstRegistered)
        check(
          /^\d{2}[A-Z0-9]{13}$/.test(b.gstin ?? "") &&
            b.gstin.startsWith(b.stateCode),
          "GSTIN must match the shop state.",
        );
    }
    const allowed =
      base === "business"
        ? ["tradeName", "timeZone", "financialYearStartMonth"]
        : [
            "legalName",
            "address",
            "phone",
            "email",
            "stateCode",
            "gstRegistered",
            "compositionDealer",
            "gstin",
            "pan",
            "bankName",
            "accountHolder",
            "accountNumber",
            "ifsc",
            "bankBranch",
            "upiId",
            "jurisdiction",
            "returnPolicy",
            "declaration",
          ];
    const value = { ...old };
    for (const k of allowed) if (k in b) value[k] = b[k];
    u.put(`config/${base === "business" ? "business" : "settings"}`, value);
    return value;
  }
  if (base === "customers" && recordId === "import") {
    check(
      parts.length === 2 || parts[2] === "quote",
      "Unknown contact import action.",
    );
    return contactImport(u, b, parts[2] === "quote");
  }
  if (base === "customers" && parts[2] === "billing-profiles") {
    u.allow("customers.manage");
    const party = await requireRecord(u, "parties", recordId);
    check(party.type === "Customer", "Choose a customer account.");
    const profile = billingIdentity(b.billingDetails),
      profileId = hash(profile),
      profiles = party.billingProfiles ?? [];
    check(
      profiles.length < 10 || profiles.some((r: Row) => r.id === profileId),
      "This customer already has 10 billing recipients.",
    );
    const updated = [
      ...profiles.filter((r: Row) => r.id !== profileId),
      { ...profile, id: profileId },
    ];
    u.put(`parties/${party.id}`, { ...party, billingProfiles: updated });
    return { profiles: updated };
  }
  if (base === "customers" || base === "suppliers") {
    u.allow(base === "customers" ? "customers.manage" : "suppliers.manage");
    const type = base === "customers" ? "Customer" : "Supplier";
    if (parts[2] === "safety") {
      requireLenDenOwner(u.actor,'change customer contact status');
      u.allow("customers.manage");
      const old = await requireRecord(u, "parties", recordId);
      check(base === 'customers' && old.type === 'Customer', 'Choose a customer account.');
      const row = customerStatusChange(old,b,u.actor.id,now());
      u.put(`parties/${recordId}`, row);
      return row;
    }
    const p = cleanParty(b),
      phoneId = hash([type, p.phone]);
    const match = await u.get(`phones/${phoneId}`, false);
    check(
      !match?.partyId ||
        match.partyId === recordId ||
        match.partyIds?.includes(recordId),
      "This phone already belongs to an existing customer. Search and select that customer.",
      409,
    );
    const old = recordId ? await requireRecord(u, "parties", recordId) : null;
    check(!old || old.type === type, "Wrong party type.");
    if(old && type==='Customer' && !u.actor.isOwner)
      check(!(await u.list('accounts','partyId',old.id)).length,'Only the owner may update a customer with LenDen history.',403);
    if (old && old.phone !== p.phone && old.phone) {
      const oldIndex = await u.get(`phones/${hash([type, old.phone])}`, false);
      const retained = (oldIndex?.partyIds ?? [oldIndex?.partyId]).filter(
        (id: string) => id && id !== old.id,
      );
      u.put(`phones/${hash([type, old.phone])}`, {
        partyId: retained[0] ?? null,
        ...(retained.length > 1
          ? { partyIds: retained, needsReview: true }
          : {}),
        retiredFrom: old.id,
      });
    }
    const row = {
      ...(old ?? {}),
      ...p,
      type,
      safetyStatus: old?.safetyStatus ?? "Clear",
      id: recordId ?? id(),
    };
    u.put(`parties/${row.id}`, row);
    u.put(
      `phones/${phoneId}`,
      match?.partyIds?.includes(row.id) ? match : { partyId: row.id },
    );
    return row.id;
  }
  if (["categories", "brands", "tax-rates"].includes(base)) {
    u.allow("inventory.create");
    const c = base === "tax-rates" ? "taxRates" : base,
      name = text(b.name),
      row: Row = { ...b, name, id: recordId ?? id() };
    check(
      !(await u.list(c)).some(
        (r) =>
          r.id !== row.id &&
          String(r.name).toLowerCase() === name.toLowerCase(),
      ),
      "This name already exists. Select the existing entry.",
      409,
    );
    if (base === "categories") {
      check(
        ["Mobile", "Electronics", "Accessories"].includes(b.group),
        "Choose Mobile, Electronics or Accessories.",
      );
      row.requiresImei = b.group === "Mobile" || b.requiresImei === true;
    }
    if (base === "tax-rates") {
      check(
        money(b.cessRate) === 0,
        "Cess is not supported by this billing version. Use a supported tax category.",
      );
      const rate = money(b.rate);
      check(rate <= 10000, "Tax rate is outside the supported range.");
      row.rate = decimal(rate);
    }
    u.put(`${c}/${row.id}`, row);
    return row;
  }
  if (base === "products") {
    u.allow("inventory.create");
    if (recordId === "for-purchase" || recordId === "with-stock") {
      const p = b.existingProductVariantId
        ? await requireRecord(u, "products", b.existingProductVariantId)
        : await product(u, b.product);
      const qty = quantity(b.quantity);
      let result: Row[] = [];
      if (p.serialized) {
        check(
          b.deviceStock?.length === qty,
          "Enter an identity for each phone.",
        );
        if (recordId === "for-purchase")
          return [
            {
              product: p,
              quantity: qty,
              unitCost: b.unitCost,
              devices: b.deviceStock,
            },
          ];
        for (const d of b.deviceStock) {
          const variant = {
            ...p,
            ...{
              ram: d.ram ?? "",
              storage: d.storage ?? "",
              color: d.color ?? "",
            },
            id: id(),
            sellingPrice: d.sellingPrice ?? p.sellingPrice,
          };
          u.put(`products/${variant.id}`, variant);
          result.push({
            product: variant,
            quantity: 1,
            unitCost: b.unitCost,
            devices: [d.device ?? d],
          });
        }
      } else
        result = [
          { product: p, quantity: qty, unitCost: b.unitCost, devices: [] },
        ];
      if (recordId === "with-stock") {
        u.allow("inventory.adjust");
        const branch = u.branch(b.branchId);
        for (const r of result)
          await receiveStock(
            u,
            r.product,
            branch,
            r.quantity,
            money(r.unitCost),
            r.devices,
            "opening",
          );
        return { id: p.id };
      }
      return result;
    }
    return product(u, b, recordId);
  }
  if (base === "inventory") {
    u.allow("inventory.adjust");
    if (recordId === "receive") {
      const branch = u.branch(b.branchId);
      if (!b.existingProductVariantId) u.allow("inventory.create");
      let p = b.existingProductVariantId
        ? await requireRecord(u, "products", text(b.existingProductVariantId))
        : await product(u, b.product);
      const category = (await u.list("categories")).find(
        (c) => c.name === p.category,
      );
      const imeiRequired =
        p.requiresImei ||
        category?.requiresImei ||
        category?.group === "Mobile" ||
        p.category === "Mobile";
      if (imeiRequired && (!p.serialized || !p.requiresImei)) {
        const previous = await u.get(`balances/${hash([p.id, branch])}`, false);
        check(
          !previous?.quantity,
          "This model has counted phone stock. Correct its identities before changing tracking.",
          409,
        );
        p = { ...p, serialized: true, requiresImei: true };
        u.put(`products/${p.id}`, p);
      }
      const count = quantity(b.quantity),
        devices = b.deviceStock ?? [];
      check(
        !p.serialized || count <= 40,
        "Receive at most 40 identified devices per batch; repeat for larger deliveries.",
      );
      const units = await receiveStock(
        u,
        p,
        branch,
        count,
        money(b.unitCost),
        devices,
        "opening",
      );
      const balance = p.serialized
        ? null
        : await u.get(`balances/${hash([p.id, branch])}`);
      return {
        product: p,
        units: units.map((r) => stockVisibility(u, r)),
        onHand: balance?.quantity ?? units.length,
      };
    }
    if (recordId === "quick-accessories") {
      const branch = u.branch(b.branchId),
        p = b.productVariantId
          ? await requireRecord(u, "products", b.productVariantId)
          : await product(u, { ...b.product, serialized: false });
      check(
        !p.serialized,
        "Use Receive stock to enter an identity for each phone.",
      );
      const qty = quantity(b.quantity);
      await receiveStock(u, p, branch, qty, money(b.unitCost), [], "opening");
      const balance = await requireRecord(u, "balances", hash([p.id, branch]));
      return { product: p, onHand: balance.quantity };
    }
    if (recordId === "devices" || recordId === "adjustments") {
      const branch = u.branch(b.branchId),
        p = await requireRecord(u, "products", text(b.productVariantId));
      text(b.reason, 1000);
      const devices = b.devices ?? [],
        qty =
          recordId === "devices"
            ? quantity(devices.length)
            : quantity(b.quantity);
      await receiveStock(
        u,
        p,
        branch,
        qty,
        money(b.unitCost ?? devices[0]?.unitCost),
        devices,
        "opening",
      );
      return { id: p.id };
    }
    if (parts[2] === "corrections") {
      const unit = await requireRecord(u, "units", recordId);
      u.branch(unit.branchId);
      check(
        unit.status === "InStock",
        "Only unsold available stock can be corrected.",
      );
      check(
        Number(b.expectedRevision ?? b.revision) === unit.revision,
        "This item changed on another device. Refresh and retry.",
        409,
      );
      const requested = b.details ?? b;
      const priceChange =
        "sellingPrice" in requested &&
        money(requested.sellingPrice) !== money(unit.sellingPrice);
      if (
        !u.actor.isOwner &&
        (u.actor.requiresInventoryApproval || priceChange)
      ) {
        const approval = u.create("approvals", {
          kind: "StockCorrection",
          branchId: unit.branchId,
          route: path,
          request: b,
          requesterId: u.actor.id,
          requesterName: u.actor.displayName,
          status: "Pending",
          reason: text(b.reason, 1000),
          expiresAtUtc: new Date(Date.parse(u.clock) + 86400000).toISOString(),
        });
        return { id: approval.id, pendingApproval: true };
      }
      const current = b.details ?? b;
      const updated = { ...unit };
      for (const key of [
        "ram",
        "storage",
        "color",
        "batteryHealth",
        "notes",
        "condition",
        "sellingPrice",
      ])
        if (key in current) updated[key] = current[key];
      if ("sellingPrice" in current)
        updated.sellingPrice = decimal(money(current.sellingPrice));
      updated.description = [
        updated.brand,
        updated.name,
        updated.ram,
        updated.storage,
        updated.color,
      ]
        .filter(Boolean)
        .join(" ");
      u.put(`units/${recordId}`, updated);
      u.create("corrections", {
        unitId: recordId,
        branchId: unit.branchId,
        reason: text(b.reason, 1000),
        before: unit,
        after: updated,
      });
      return updated;
    }
  }
  if (base === "quotations") {
    u.allow("sales.create");
    if (recordId && parts[2] === "accept") {
      const original = await requireRecord(u, "quotations", recordId);
      u.branch(original.branchId);
      check(
        original.status === "Open",
        "Only an open quotation may be accepted.",
      );
      check(
        !original.validUntil || original.validUntil >= today(),
        "This quotation has expired.",
      );
      check(
        ["In person", "Phone", "WhatsApp"].includes(b.channel),
        "Choose the acceptance channel.",
      );
      u.put(`quotations/${original.id}`, {
        ...original,
        status: "Accepted",
        acceptance: {
          name: text(b.customerName, 120),
          channel: b.channel,
          note: String(b.note ?? "").slice(0, 500),
          recordedBy: u.actor.id,
          atUtc: u.clock,
        },
      });
      return { id: original.id };
    }
    check(
      !recordId,
      "Create a new quotation revision instead of overwriting one.",
    );
    check(
      !(b.payments ?? []).some((p: Row) => money(p.amount) > 0),
      "A quotation cannot receive payment. Set received amounts to zero; record payment when issuing the invoice.",
    );
    const q = await saleQuote(u, b),
      party = await requireRecord(u, "parties", text(b.customerId));
    check(party.type === "Customer", "Choose a customer.");
    check(
      !q.requiresApproval,
      "Owner discount approval is required before sharing this quotation.",
      403,
    );
    check(
      q.quoteToken === b.quoteToken,
      "Review current totals before saving the quotation.",
      409,
    );
    const validUntil = b.validUntil ? date(b.validUntil) : null;
    check(
      !validUntil || validUntil >= b.businessDate,
      "Quotation expiry cannot be before its date.",
    );
    const previous = b.revisionOf
      ? await requireRecord(u, "quotations", text(b.revisionOf))
      : null;
    if (previous) {
      u.branch(previous.branchId);
      check(
        ["Open", "Accepted"].includes(previous.status) &&
          previous.partyId === party.id &&
          previous.branchId === b.branchId,
        "This quotation cannot be revised for a different customer or after conversion.",
      );
    }
    const row = u.create("quotations", {
      ...q,
      branchId: u.branch(b.branchId),
      businessDate: b.businessDate,
      partyId: party.id,
      customerName: party.name,
      phone: party.phone,
      customerSnapshot: party,
      billToSnapshot: q.billToSnapshot,
      sellerSnapshot: {
        ...(await u.get("config/settings")),
        ...(await u.get("config/business")),
      },
      note: String(b.note ?? "").slice(0, 1000),
      finance: b.finance ?? null,
      validUntil,
      status: "Open",
      number: await nextNumber(u, "Q", b.branchId, b.businessDate),
      request: b,
      revisionNumber: Number(previous?.revisionNumber ?? 0) + 1,
      revisionOf: previous?.id ?? null,
      rootQuotationId: previous?.rootQuotationId ?? previous?.id ?? null,
    });
    if (previous)
      u.put(`quotations/${previous.id}`, {
        ...previous,
        status: "Superseded",
        supersededBy: row.id,
      });
    return { id: row.id, number: row.number };
  }
  if ((base === "sales" || base === "purchases") && recordId === "quote") {
    u.allow(base === "sales" ? "sales.create" : "purchase.create");
    return saleQuote(u, b, base === "purchases");
  }
  if (base === "sales" || base === "purchases") {
    const purchase = base === "purchases";
    if (!purchase && parts[2] === "notes") {
      requireLenDenOwner(u.actor,'add notes after an invoice is posted');
      u.allow("sales.view");
      u.allow("customers.manage");
      const sale = await requireRecord(u, "sales", recordId);
      u.branch(sale.branchId);
      check(
        sale.status === "Completed",
        "Post the invoice before adding a later note.",
      );
      return u.create("followups", {
        customerId: sale.partyId,
        branchId: sale.branchId,
        invoiceId: sale.id,
        kind: "Note",
        note: text(b.note, 1000),
      });
    }
    u.allow(purchase ? "purchase.create" : "sales.create");
    if (!recordId) {
      const branch = u.branch(b.branchId),
        q = await saleQuote(u, b, purchase),
        party = await requireRecord(
          u,
          "parties",
          text(purchase ? b.supplierId : b.customerId),
        );
      check(
        party.type === (purchase ? "Supplier" : "Customer"),
        "Choose the correct customer or supplier.",
      );
      check(
        !q.requiresApproval,
        "Owner discount approval is required before posting this sale.",
        403,
      );
      check(
        b.quoteToken === q.quoteToken,
        "Review the current totals before saving this bill.",
        409,
      );
      const row = u.create(base, {
        ...q,
        branchId: branch,
        businessDate: b.businessDate,
        partyId: party.id,
        customerId: purchase ? null : party.id,
        customerName: party.name,
        phone: party.phone,
        finance: b.finance ?? null,
        status: "Draft",
        request: b,
      });
      if (!purchase && !u.actor.isOwner && b.approvalId) {
        const a = await requireRecord(u, "approvals", b.approvalId);
        check(!a.boundSaleId, "This approval already belongs to a sale.", 409);
        u.put(`approvals/${a.id}`, { ...a, boundSaleId: row.id });
      }
      return { id: row.id };
    }
    if (parts[2] === "returns") return returnSale(u, recordId, b);
    check(
      parts[2] === "complete",
      "Only draft completion or a return is allowed.",
    );
    const draft = await requireRecord(u, base, recordId);
    u.branch(draft.branchId);
    check(draft.status === "Draft", "This document was already posted.", 409);
    const body = draft.request,
      q = await saleQuote(u, body, purchase, recordId);
    const quotation =
      !purchase && body.quotationId
        ? await requireRecord(u, "quotations", text(body.quotationId))
        : null;
    if (quotation) {
      u.branch(quotation.branchId);
      check(
        ["Open", "Accepted"].includes(quotation.status) &&
          quotation.branchId === draft.branchId &&
          quotation.partyId === draft.partyId,
        "This quotation was already converted or belongs to another customer/branch.",
        409,
      );
      check(
        !quotation.validUntil || quotation.validUntil >= body.businessDate,
        "This quotation has expired. Review and create a new quotation.",
        409,
      );
    }
    check(
      (b.quoteToken ?? draft.quoteToken) === q.quoteToken,
      "Prices, tax or stock details changed. Review the bill again before posting.",
      409,
    );
    check(
      !q.requiresApproval,
      "Owner discount approval is required before posting this sale.",
      403,
    );
    const party = await requireRecord(u, "parties", draft.partyId),
      settings = await requireRecord(u, "config", "settings"),
      business = await requireRecord(u, "config", "business");
    for (const line of q.items) {
      const p = await requireRecord(u, "products", line.productVariantId);
      if (purchase) {
        await receiveStock(
          u,
          p,
          draft.branchId,
          line.quantity,
          Math.round(money(line.taxable) / line.quantity),
          line.devices ?? [],
          recordId,
          Math.round(money(line.total) / line.quantity),
          { cost: money(line.taxable), purchase: money(line.total) },
        );
      } else if (p.repairServiceJobId) {
        const job = await requireRecord(u, "repairJobs", p.repairServiceJobId);
        line.cost = job.partsCost;
        line.purchaseValue = "0.00";
        line.repairServiceJobId = job.id;
        u.put(`repairJobs/${job.id}`, {
          ...job,
          billedSaleId: recordId,
          billedAtUtc: u.clock,
        });
      } else if (p.serialized) {
        const unit = await requireRecord(u, "units", text(line.stockUnitId));
        check(
          unit.productVariantId === p.id &&
            unit.branchId === draft.branchId &&
            unit.status === "InStock",
          "This phone is no longer available in the selected branch.",
          409,
        );
        line.identifiers = unit.identifiers;
        line.cost = unit.cost;
        line.purchaseValue = unit.purchaseValue;
        u.put(`units/${unit.id}`, {
          ...unit,
          status: "Sold",
          soldAtUtc: u.clock,
          saleId: recordId,
        });
      } else {
        const balanceId = hash([p.id, draft.branchId]),
          balance = await requireRecord(u, "balances", balanceId);
        check(
          balance.quantity >= line.quantity,
          "Not enough quantity remains for this item.",
          409,
        );
        const cost = ratioCost(balance, line.quantity);
        line.cost = decimal(cost);
        line.purchaseValue = decimal(
          Math.round(
            (money(balance.purchaseValue) * line.quantity) / balance.quantity,
          ),
        );
        u.put(`balances/${balanceId}`, {
          ...balance,
          quantity: balance.quantity - line.quantity,
          purchaseValue: decimal(
            money(balance.purchaseValue) -
              Math.round(
                (money(balance.purchaseValue) * line.quantity) /
                  balance.quantity,
              ),
          ),
          costValue: decimal(money(balance.costValue) - cost),
        });
      }
    }
    if (purchase) {
      const reference = hash([
        party.id,
        financialYear(body.businessDate),
        text(body.supplierInvoice).toUpperCase(),
      ]);
      const prior = await u.get(`purchaseReferences/${reference}`, false);
      check(
        !prior,
        "This supplier invoice is already received for this financial year.",
        409,
      );
      u.put(`purchaseReferences/${reference}`, {
        purchaseId: recordId,
        supplierId: party.id,
        supplierInvoice: body.supplierInvoice,
      });
    }
    const number = await nextNumber(
      u,
      purchase ? "P" : "I",
      draft.branchId,
      body.businessDate,
    );
    const row = {
      ...draft,
      ...q,
      number,
      status: "Completed",
      sellerSnapshot: { ...settings, ...business },
      customerSnapshot: party,
      billToSnapshot: q.billToSnapshot,
      note: String(body.note ?? "")
        .trim()
        .slice(0, 1000),
      finance: body.finance
        ? { ...body.finance, expectedAmount: q.financeAssigned }
        : null,
      completedAtUtc: u.clock,
    };
    u.put(`${base}/${recordId}`, row);
    if (quotation)
      u.put(`quotations/${quotation.id}`, {
        ...quotation,
        status: "Converted",
        saleId: recordId,
        convertedAtUtc: u.clock,
      });
    if (purchase) {
      await ledger(
        u,
        party.id,
        draft.branchId,
        money(q.total),
        0,
        body.businessDate,
        "Purchase",
        number,
        recordId,
      );
    } else {
      const customerShare =
        money(q.total) -
        money(q.financeAssigned) -
        money(body.exchange?.amount);
      if (customerShare)
        await ledger(
          u,
          party.id,
          draft.branchId,
          customerShare,
          0,
          body.businessDate,
          "Invoice",
          [number, body.note].filter(Boolean).join(" · "),
          recordId,
        );
      if (body.dueDate && money(q.outstanding) > 0)
        u.create("followups", {
          customerId: party.id,
          branchId: draft.branchId,
          invoiceId: recordId,
          kind: "Promise",
          promiseDate: body.dueDate,
          note: `Invoice due ${number}`,
          amount: q.outstanding,
        });
      if (String(body.note ?? "").trim())
        u.create("followups", {
          customerId: party.id,
          branchId: draft.branchId,
          invoiceId: recordId,
          kind: "Note",
          note: text(body.note, 1000),
          initialInvoiceNote: true,
        });
      for (const payment of body.payments ?? [])
        await receipt(
          u,
          {
            ...payment,
            partyId: party.id,
            branchId: draft.branchId,
            businessDate: body.businessDate,
            note: `Received with ${number}`,
          },
          recordId,
          { targetSourceId: recordId },
          "Checkout",
        );
      if (body.exchange)
        await acquire(
          u,
          {
            ...body.exchange,
            branchId: draft.branchId,
            customerId: party.id,
            businessDate: body.businessDate,
          },
          true,
        );
    }
    return { id: recordId, number };
  }
  if (base === "payments") {
    if (parts[2] === "reverse") {
      u.allow("payments.reverse");
      const p = await requireRecord(u, "payments", recordId);
      u.branch(p.branchId);
      const party = await requireRecord(u, "parties", p.partyId);
      if (party.type === 'Customer' && p.direction !== 'Out') requireLenDenOwner(u.actor,'reverse customer payments');
      if (party.type === "Customer" && p.direction === "Out")
        requireCollectionAccess(u, party, {branchId: p.branchId, amount: p.amount, businessDate: today(), operation: 'PayoutReversal'});
      check(!p.isReversed, "This receipt is already reversed.", 409);
      check(
        p.canReverse !== false,
        "This payout belongs to a posted return or acquisition. Correct the complete linked operation with support rather than reversing one side.",
      );
      const entries = await u.list("ledger", "sourceId", p.id);
      for (const e of entries)
        await ledger(
          u,
          e.partyId,
          e.branchId,
          money(e.credit),
          money(e.debit),
          today(),
          "PaymentReversal",
          text(b.reason, 1000),
          p.id,
        );
      u.put(`payments/${recordId}`, {
        ...p,
        isReversed: true,
        reverseReason: b.reason,
      });
      return { id: recordId };
    }
    return receipt(u, b);
  }
  if (base === "lenden") {
    if(recordId==='entries' && parts[2] && parts[3]==='note') return updateLenDenNote(u,'ledger',parts[2],b);
    if(recordId==='followups' && parts[2]) return updateLenDenNote(u,'followups',parts[2],b);

    if (recordId === "entries" && parts[2] && parts[3] === "corrections")
      return correctDue(u, parts[2], b);

    if (recordId === 'collection-requests')
      return createCollectionReview(u, b, 'Staff request');
    if (recordId === "entries" || recordId === "existing-dues") {
      u.allow("payments.create");
      const branch = u.branch(b.branchId),
        p = await requireRecord(u, "parties", text(b.customerId));
      check(p.type === "Customer", "Choose a customer.");
      const amount = money(b.amount);
      check(amount > 0, "Enter an amount greater than zero.");
      const original = date(b.businessDate ?? b.originalDate);
      const given = recordId === "existing-dues" || b.direction === "Out",
        source = id();
      if (given) {
        if(recordId==='existing-dues') {requireLenDenOwner(u.actor,'import or enter old register dues');u.allow('ledger.adjust');}
        else check(canCreateLenDen(u.actor),'Your role cannot create new LenDen entries.',403);
      }
      else requireCollectionAccess(u, p, {branchId: branch, amount: decimal(amount), businessDate: original, operation: 'Receipt'});
      if (given && recordId === "entries")
        check(
          customerDealingsAllowed(p),
          "Giving new money is blocked for this internally flagged customer.",
          403,
        );
      if (b.companionName || b.companionPhone) {
        requireLenDenOwner(u.actor,'change an existing customer reference');
        const phone = String(b.companionPhone ?? "").replace(/\D/g, "");
        check(
          !phone || /^\d{10,15}$/.test(phone),
          "Enter a valid reference phone.",
        );
        u.put(`parties/${p.id}`, {
          ...p,
          companionName: String(b.companionName ?? ""),
          companionPhone: phone,
        });
      }
      if (b.dueDate) requireLenDenOwner(u.actor,'change an existing payment promise');
      if (b.dueDate)
        u.create("followups", {
          customerId: p.id,
          branchId: branch,
          kind: "Promise",
          promiseDate: date(b.dueDate),
          amount: decimal(amount),
          note: String(
            b.description ?? b.note ?? "Agreed date for this old due",
          ),
        });
      if (!given) {
        const payment = await receipt(u, {...b, partyId: p.id, businessDate: original,
          method: b.method ?? 1, note: [b.reference, b.note ?? b.description].filter(Boolean).join(" · ")},
          undefined, {}, "Ledger", "LenDenReceived");
        return {id: payment.id};
      }
      check(!b.allocations?.length, "Select dues only when receiving money.");
      if (recordId === "entries") {
        check(
          [1, 2, 3, 4, 5, 6].includes(b.method ?? 1),
          "Choose a payment method.",
        );
        u.create(
          "payments",
          {
            partyId: p.id,
            partyName: p.name,
            branchId: branch,
            amount: decimal(amount),
            method: b.method ?? 1,
            businessDate: original,
            note: b.note ?? "",
            direction: given ? "Out" : "In",
            refund: given,
            isReversed: false,
            sourceKind: "LenDen",
          },
          source,
        );
      }
      return ledger(
        u,
        p.id,
        branch,
        given ? amount : 0,
        given ? 0 : amount,
        original,
        recordId === "existing-dues"
          ? "OpeningDue"
          : given
            ? "LenDenGiven"
            : "LenDenReceived",
        [b.reference, b.note ?? b.description].filter(Boolean).join(" · "),
        source,
      );
    }
    if (recordId === "followups") {
      check(canFollowUpLenDen(u.actor),'Your role cannot add notes or promises.',403);
      u.allow("customers.manage");
      u.allow("customers.credit.view");
      const p = await requireRecord(u, "parties", text(b.customerId)),
        branch = u.branch(b.branchId);
      check(p.type === "Customer", "Choose a customer.");
      check(
        [
          "ClearContact",
          "Note",
          "Promise",
          "Call",
          "ClearPromise",
          "Contacted",
          "Unreachable",
          "Disputed",
        ].includes(b.kind),
        "Choose a follow-up kind.",
      );
      if (b.kind === "Promise") {
        check(typeof b.promiseDate === 'string' && b.promiseDate.trim(), 'Choose a promised payment date.');
        date(b.promiseDate);
      }
      const followupNote = b.kind === 'Promise' && (b.note == null || (typeof b.note === 'string' && !b.note.trim())) ? '' : text(b.note,2000);
      return u.create("followups", {
        customerId: p.id,
        branchId: branch,
        kind: b.kind,
        note: followupNote,
        promiseDate: b.kind === "Promise" ? b.promiseDate : null,
        nextContactDate:
          b.kind === "ClearContact"
            ? null
            : b.nextContactDate
              ? date(b.nextContactDate)
              : null,
        amount: b.amount ? decimal(money(b.amount)) : null,
      });
    }
    if (recordId === "imports") return importRegister(u, parts, b);
  }
  if (base === "expenses") {
    u.allow("expenses.create");
    const branch = u.branch(b.branchId);
    return u.create("expenses", {
      ...b,
      branchId: branch,
      description: text(b.description ?? b.note, 200),
      amount: decimal(money(b.amount)),
      businessDate: date(b.businessDate),
    });
  }
  if (base === "device-acquisitions") return acquire(u, b, false);
  if (base === "stock-transfers") return transfer(u, parts, b);
  if (base === "branches") {
    u.allow("settings.manage");
    const row = {
      id: id(),
      name: text(b.name, 120),
      code: text(b.code, 4).toUpperCase(),
      isActive: true,
    };
    check(
      /^[A-Z0-9]{1,4}$/.test(row.code),
      "Use 1–4 letters or digits for the branch code.",
    );
    check(
      !(await u.list("branches")).some((b) => b.code === row.code),
      "This branch code is already in use.",
    );
    u.put(`branches/${row.id}`, row);
    return row;
  }
  throw new Problem(
    404,
    "This operation is not supported. No financial record was changed.",
  );
}
function financialYear(day: string): number {
  const [y, m] = day.split("-").map(Number);
  return m < 4 ? y - 1 : y;
}
export async function nextNumber(
  u: UnitOfWork,
  kind: string,
  branchId: string,
  date: string,
): Promise<string> {
  const branch = await requireRecord(u, "branches", branchId);
  check(branch.isActive, "This branch is inactive.");
  const path = `sequences/${kind}-${branchId}-${financialYear(date)}`,
    old = await u.get(path, false),
    sequence = Number(old?.value ?? 0) + 1;
  check(
    sequence <= 99999,
    "Invoice series limit reached. Contact support to open a new controlled series.",
  );
  u.put(path, { value: sequence });
  const number = `${kind}${branch.code}${date.slice(2).replaceAll("-", "")}${String(sequence).padStart(5, "0")}`;
  check(
    number.length <= 16,
    "Invoice number exceeds the supported GST serial length.",
  );
  return number;
}
function ratioCost(balance: Row, qty: number): number {
  return Math.min(
    money(balance.costValue ?? balance.purchaseValue),
    ratio(
      money(balance.costValue ?? balance.purchaseValue),
      qty,
      balance.quantity,
    ),
  );
}
async function returnSale(u: UnitOfWork, saleId: string, b: Row): Promise<Row> {
  requireLenDenOwner(u.actor,'return a posted customer invoice');
  u.allow("sales.return");
  const sale = await requireRecord(u, "sales", saleId);
  u.branch(sale.branchId);
  check(sale.status === "Completed", "Only posted sales can be returned.");
  text(b.reason, 1000);
  date(b.businessDate);
  check(
    Array.isArray(b.items) && b.items.length > 0,
    "Select items to return.",
  );
  let credit = 0;
  const selected = new Set<string>(),
    items: Row[] = [];
  for (const requested of b.items) {
    check(!selected.has(requested.saleItemId), "A return line was repeated.");
    selected.add(requested.saleItemId);
    const line = sale.items.find((l: Row) => l.id === requested.saleItemId);
    check(line, "Return item is not on this invoice.");
    const qty = quantity(requested.quantity),
      returned = Number(line.returnedQuantity ?? 0);
    check(
      returned + qty <= line.quantity,
      "Return exceeds the unreturned quantity.",
      409,
    );
    const value =
      Math.round((money(line.total) * (returned + qty)) / line.quantity) -
      Math.round((money(line.total) * returned) / line.quantity);
    credit += value;
    line.returnedQuantity = returned + qty;
    const returnedItem: Row = { ...line, quantity: qty, total: decimal(value) };
    for (const field of [
      "taxable",
      "cgst",
      "sgst",
      "igst",
      "tax",
      "cost",
      "purchaseValue",
    ])
      returnedItem[field] = decimal(
        Math.round((money(line[field]) * (returned + qty)) / line.quantity) -
          Math.round((money(line[field]) * returned) / line.quantity),
      );
    if (line.repairServiceJobId) {
      returnedItem.cost = "0.00";
      returnedItem.purchaseValue = "0.00";
    }
    items.push(returnedItem);
    if (line.stockUnitId) {
      const unit = await requireRecord(u, "units", line.stockUnitId);
      check(
        unit.saleId === saleId && unit.status === "Sold",
        "This device cannot be returned again.",
      );
      u.put(`units/${unit.id}`, {
        ...unit,
        status: requested.disposition === "Restock" ? "InStock" : "Quarantine",
        saleId: null,
      });
    } else if (!line.repairServiceJobId) {
      const bid = hash([line.productVariantId, sale.branchId]),
        old = await requireRecord(u, "balances", bid);
      const cost = money(returnedItem.cost),
        gross = money(returnedItem.purchaseValue);
      u.put(`balances/${bid}`, {
        ...old,
        quantity: old.quantity + qty,
        purchaseValue: decimal(money(old.purchaseValue) + gross),
        costValue: decimal(money(old.costValue) + cost),
      });
    }
  }
  const refund = money(b.refund?.amount),
    finance = money(sale.financeAssigned),
    previousCredit = money(sale.returnedTotal);
  const financeCredit =
      Math.round((finance * (previousCredit + credit)) / money(sale.total)) -
      Math.round((finance * previousCredit) / money(sale.total)),
    customerCredit = credit - financeCredit;
  check(
    refund <= customerCredit,
    "Refund cannot exceed the original discounted return value.",
  );
  const sourceLedger = (await u.list("ledger", "partyId", sale.partyId)).filter(
    (e) => e.branchId === sale.branchId,
  );
  const invoiceDue = openOrigins(sourceLedger)
    .filter((e) => e.sourceId === saleId)
    .reduce((n, e) => n + e.remaining, 0);
  check(
    refund <=
      Math.max(0, customerCredit - Math.min(customerCredit, invoiceDue)),
    "Refund exceeds the settled customer share of this return. Reduce the refund amount.",
  );
  const note = u.create("creditNotes", {
    saleId,
    number: await nextNumber(u, "C", sale.branchId, b.businessDate),
    relatedInvoiceNumber: sale.number,
    branchId: sale.branchId,
    businessDate: b.businessDate,
    customerSnapshot: sale.customerSnapshot,
    billToSnapshot: sale.billToSnapshot ?? sale.customerSnapshot,
    sellerSnapshot: sale.sellerSnapshot,
    items,
    total: decimal(credit),
    taxable: decimal(
      items.reduce((n: number, l: Row) => n + money(l.taxable), 0),
    ),
    cgst: decimal(items.reduce((n: number, l: Row) => n + money(l.cgst), 0)),
    sgst: decimal(items.reduce((n: number, l: Row) => n + money(l.sgst), 0)),
    igst: decimal(items.reduce((n: number, l: Row) => n + money(l.igst), 0)),
    customerCredit: decimal(customerCredit),
    financeCredit: decimal(financeCredit),
    financeProvider: sale.finance?.provider ?? null,
    reason: b.reason,
    refund: decimal(refund),
  });
  sale.returnedTotal = decimal(previousCredit + credit);
  sale.returnedFinance = decimal(money(sale.returnedFinance) + financeCredit);
  const creditEntry = await ledger(
    u,
    sale.partyId,
    sale.branchId,
    0,
    customerCredit,
    b.businessDate,
    "Return",
    b.reason,
    note.id,
  );
  u.put(`ledger/${creditEntry.id}`, {
    ...creditEntry,
    targetSourceId: saleId,
    originCredit: decimal(customerCredit - refund),
  });
  if (refund)
    await receipt(
      u,
      {
        ...b.refund,
        partyId: sale.partyId,
        branchId: sale.branchId,
        businessDate: b.businessDate,
        refund: true,
      },
      note.id,
      { ignoreForOrigins: true },
    );
  u.put(`sales/${saleId}`, sale);
  return { id: note.id };
}
async function acquire(u: UnitOfWork, b: Row, exchange: boolean): Promise<Row> {
  u.allow("used-devices.manage");
  const branch = u.branch(b.branchId),
    amount = money(b.amount);
  check(amount > 0, "Enter the exchange or acquisition value.");
  const person = await requireRecord(u, "parties", text(b.customerId));
  check(
    customerDealingsAllowed(person),
    "New acquisitions are blocked for this internally flagged customer.",
    403,
  );
  const serial = String(b.device?.serial ?? ""),
    imei = String(b.device?.imei1 ?? "");
  check(!imei || /^\d{15}$/.test(imei), "IMEI must contain 15 digits.");
  const p = b.productVariantId
    ? await requireRecord(u, "products", b.productVariantId)
    : {
        ...b.oldDevice,
        id: id(),
        name: text(b.oldDevice?.name, 150),
        brand: String(b.oldDevice?.brand ?? "").trim() || "Generic",
        category: "Mobile",
        serialized: true,
        rate: "0.00",
        hsn: "85171300",
        sku: `USED-${id().slice(0, 8)}`,
        sellingPrice: decimal(amount),
      };
  const used = {
    ...p,
    requiresImei: false,
    condition: "Used",
    notes: String(b.notes ?? ""),
    batteryHealth: b.batteryHealth ?? null,
  };
  u.put(`products/${p.id}`, used);
  const device = {
    ...b.device,
    serial: serial || (!imei ? `USED-${id()}` : ""),
  };
  await receiveStock(
    u,
    used,
    branch,
    1,
    amount,
    [device],
    exchange ? "exchange" : "acquisition",
  );
  // Acquisition rows carry optional seller identity without storing a full Aadhaar.
  check(
    !b.aadhaarLastFour || /^\d{4}$/.test(b.aadhaarLastFour),
    "Store only the last four Aadhaar digits.",
  );
  const acquisition = u.create("acquisitions", {
    customerId: person.id,
    branchId: branch,
    productVariantId: p.id,
    amount: decimal(amount),
    businessDate: date(b.businessDate ?? today()),
    sellerName: String(b.sellerName ?? person.name),
    aadhaarLastFour: b.aadhaarLastFour ?? "",
    exchange,
  });
  if (!exchange) {
    const acquisitionCredit = await ledger(
      u,
      person.id,
      branch,
      0,
      amount,
      acquisition.businessDate,
      "OldPhoneAcquisition",
      "Old phone purchase",
      acquisition.id,
    );
    u.put(`ledger/${acquisitionCredit.id}`, {
      ...acquisitionCredit,
      originCredit: "0.00",
    });
    await receipt(
      u,
      {
        partyId: person.id,
        branchId: branch,
        amount: decimal(amount),
        method: b.method,
        businessDate: acquisition.businessDate,
        refund: true,
        note: "Paid for old phone",
      },
      acquisition.id,
      { ignoreForOrigins: true },
    );
  }
  return acquisition;
}
async function transfer(u: UnitOfWork, parts: string[], b: Row): Promise<Row> {
  u.allow("transfers.manage");
  let transfer: Row;
  if (parts[1]) {
    transfer = await requireRecord(u, "transfers", parts[1]);
    check(
      transfer.status === "InTransit",
      "Transfer is no longer in transit.",
      409,
    );
    u.branch(
      parts[2] === "receive" ? transfer.toBranchId : transfer.fromBranchId,
    );
  } else {
    u.branch(b.fromBranchId);
    await requireRecord(u, "branches", text(b.toBranchId));
    check(
      b.fromBranchId !== b.toBranchId,
      "Choose a different destination branch.",
    );
    check(
      Array.isArray(b.items) && b.items.length > 0,
      "Select transfer items.",
    );
    transfer = { ...b, id: id(), status: "InTransit" };
  }
  for (const item of transfer.items) {
    check(
      item.stockUnitId,
      "Quantity transfers need a quantity-aware receiving workflow. Use identified items for this transfer.",
    );
    const unit = await requireRecord(u, "units", item.stockUnitId);
    if (!parts[1])
      check(
        unit.status === "InStock" && unit.branchId === transfer.fromBranchId,
        "An item is no longer available.",
        409,
      );
    else check(unit.status === "InTransit", "An item is not in transit.", 409);
    u.put(`units/${unit.id}`, {
      ...unit,
      status: parts[1] ? "InStock" : "InTransit",
      branchId:
        parts[2] === "receive" ? transfer.toBranchId : transfer.fromBranchId,
    });
  }
  if (parts[1])
    transfer.status = parts[2] === "receive" ? "Received" : "Cancelled";
  u.put(`transfers/${transfer.id}`, transfer);
  return transfer;
}
async function importRegister(
  u: UnitOfWork,
  parts: string[],
  b: Row,
): Promise<any> {
  requireLenDenOwner(u.actor,'import old register dues');
  u.allow("ledger.adjust");
  if (parts[2] === "validate") {
    const branch = u.branch(b.branchId),
      validated = validateImport(b.csv);
    return u.create("imports", {
      ...validated,
      branchId: branch,
      status: "Reviewed",
      ownerId: u.actor.id,
    });
  }
  check(parts[3] === "commit", "Invalid import action.");
  const imported = await requireRecord(u, "imports", parts[2]);
  u.branch(imported.branchId);
  check(
    imported.ownerId === u.actor.id,
    "Only the reviewer may commit this import.",
    403,
  );
  check(imported.errors.length === 0, "Fix the CSV validation errors first.");
  check(imported.status === "Reviewed", "This import was already posted.", 409);
  const existing = await u.list("parties", "type", "Customer");
  const seen = new Map(existing.map((p) => [p.phone, p]));
  for (const r of imported.rows) {
    let p = seen.get(r.phone);
    if (p) {
      check(
        p.name.toLowerCase().trim() === r.name.toLowerCase().trim(),
        `Phone ending ${r.phone.slice(-4)} belongs to a different name. Reconcile before importing.`,
        409,
      );
    } else {
      p = u.create("parties", {
        name: r.name,
        phone: r.phone,
        alternatePhone: r.alternatePhone ?? "",
        address: r.address ?? "",
        stateCode: r.stateCode || "23",
        companionName: r.companionName ?? "",
        companionPhone: r.companionPhone ?? "",
        type: "Customer",
        safetyStatus: "Clear",
      });
      u.put(`phones/${hash(["Customer", r.phone])}`, { partyId: p.id });
      seen.set(r.phone, p);
    }
    await ledger(
      u,
      p.id,
      imported.branchId,
      money(r.amount),
      0,
      r.businessDate,
      "OpeningDue",
      [r.reference, r.description ?? r.note].filter(Boolean).join(" · "),
      imported.id,
    );
  }
  u.put(`imports/${imported.id}`, {
    ...imported,
    status: "Completed",
    completedAtUtc: u.clock,
  });
  return {
    id: imported.id,
    rowCount: imported.rows.length,
    totalAmount: imported.totalAmount,
  };
}
export async function reports(
  u: UnitOfWork,
  path: string,
  q: Row,
): Promise<Row> {
  u.allow("reports.view");
  if (q.from) date(q.from);
  if (q.to) date(q.to);
  check(
    !q.from || !q.to || q.from <= q.to,
    "Report start date must not follow its end date.",
  );
  const [catalog, saleRows, creditRows, paymentRows, expenseRows, unitRows, balanceRows, accountRows, parties] = await Promise.all([
    u.list("products"),
    u.list("sales"),
    u.list("creditNotes"),
    u.list("payments"),
    u.list("expenses"),
    u.list("units"),
    u.list("balances"),
    u.list("accounts"),
    u.list("parties"),
  ]);
  const productById = new Map(catalog.map((p) => [p.id, p]));
  const customerIds = new Set(parties.filter((p) => p.type === "Customer").map((p) => p.id));
  const allSalesForFilter = branchRows(u, saleRows, {
      branchId: q.branchId,
    }),
    matchIds = new Set(
      allSalesForFilter
        .filter((s) => matchesInvoice(s, q, catalog))
        .map((s) => s.id),
    ),
    narrowed = invoiceFiltered(q),
    sales = filtered(allSalesForFilter, q).filter(
      (s) => s.status === "Completed" && matchIds.has(s.id),
    ),
    returns = branchRows(u, creditRows, q).filter(
      (r) => !narrowed || matchIds.has(r.saleId),
    ),
    payments = branchRows(u, paymentRows, q).filter(
      (p) => !p.isReversed && (!narrowed || matchIds.has(p.sourceId)),
    ),
    expenses = branchRows(u, expenseRows, q),
    stockMatches = (s: Row) => {
      const p = productById.get(s.productVariantId);
      return (
        (!q.category || (p?.category ?? s.category) === q.category) &&
        (!q.brand || (p?.brand ?? s.brand) === q.brand)
      );
    },
    units = branchRows(u, unitRows, {
      branchId: q.branchId,
    }).filter(stockMatches),
    bulk = branchRows(u, balanceRows, {
      branchId: q.branchId,
    }).filter(stockMatches),
    allAccounts = branchRows(u, accountRows, {
      branchId: q.branchId,
    });
  const filterOptions = {
    staff: [
      ...new Map(
        allSalesForFilter
          .filter((s) => s.actorId)
          .map((s) => [
            s.actorId,
            { id: s.actorId, name: s.actorName ?? "Staff" },
          ]),
      ).values(),
    ],
    categories: [
      ...new Set(catalog.map((p) => p.category).filter(Boolean)),
    ].sort(),
    brands: [...new Set(catalog.map((p) => p.brand).filter(Boolean))].sort(),
  };
  const sum = (rows: Row[], key: string) =>
      rows.reduce((a, r) => a + money(r[key], true), 0),
    customer = (p: Row) =>
      customerIds.has(p.partyId);
  if (path === "/dashboard/summary" || path === "/reports/business") {
    const customers = allAccounts.filter(customer),
      suppliers = allAccounts.filter((a) => !customer(a));
    const result: Row = {
      filterOptions,
      netSales: decimal(sum(sales, "total") - sum(returns, "total")),
      paymentsReceived: decimal(
        sum(
          payments.filter((p) => customer(p) && p.direction === "In"),
          "amount",
        ) -
          sum(
            payments.filter((p) => customer(p) && p.direction === "Out"),
            "amount",
          ),
      ),
      customerOutstanding: decimal(
        customers.reduce(
          (a, r) => a + Math.max(0, money(r.netBalance, true)),
          0,
        ),
      ),
      customerCredit: decimal(
        customers.reduce(
          (a, r) => a + Math.max(0, -money(r.netBalance, true)),
          0,
        ),
      ),
      financeAssigned: decimal(
        sum(sales, "financeAssigned") - sum(returns, "financeCredit"),
      ),
      supplierPayable: decimal(
        suppliers.reduce(
          (a, r) => a + Math.max(0, money(r.netBalance, true)),
          0,
        ),
      ),
      supplierReceivable: decimal(
        suppliers.reduce(
          (a, r) => a + Math.max(0, -money(r.netBalance, true)),
          0,
        ),
      ),
      stockPurchaseValue: decimal(
        sum(
          units.filter((u) => u.status === "InStock"),
          "purchaseValue",
        ) + sum(bulk, "purchaseValue"),
      ),
      expenses: decimal(sum(expenses, "amount")),
      methods: [1, 2, 3, 4, 5, 6].map((method) => ({
        method,
        received: decimal(
          sum(
            payments.filter((p) => p.method === method && p.direction === "In"),
            "amount",
          ),
        ),
        paid: decimal(
          sum(
            payments.filter(
              (p) => p.method === method && p.direction === "Out",
            ),
            "amount",
          ) +
            sum(
              expenses.filter((e) => e.method === method),
              "amount",
            ),
        ),
      })),
    };
    if (
      path === "/dashboard/summary" &&
      (u.actor.isOwner || u.actor.permissions?.includes("purchase.view"))
    ) {
      const purchases = branchRows(u, await u.list("purchases"), q).filter(
        (p) => p.status === "Completed",
      );
      result.purchaseValue = decimal(sum(purchases, "total"));
      result.purchaseInvoices = purchases.length;
    }
    const categories = await u.list("categories");
    const group = (pid: string) => {
      const p = productById.get(pid);
      return (
        categories.find((c) => c.name === p?.category)?.group ??
        p?.category ??
        "Other"
      );
    };
    const count = (rows: Row[], predicate: (line: Row) => boolean) =>
      rows.reduce(
        (n, s) =>
          n +
          s.items
            .filter(predicate)
            .reduce((v: number, l: Row) => v + Number(l.quantity), 0),
        0,
      );
    result.invoices = sales.length;
    result.unitsSold =
      count(
        sales,
        (l) =>
          !productById.get(l.productVariantId)
            ?.repairServiceJobId,
      ) -
      count(
        returns,
        (l) =>
          !productById.get(l.productVariantId)
            ?.repairServiceJobId,
      );
    result.phonesSold =
      count(sales, (l) => group(l.productVariantId) === "Mobile") -
      count(returns, (l) => group(l.productVariantId) === "Mobile");
    result.availableDevices = units.filter(
      (r) => r.status === "InStock",
    ).length;
    result.quantityStock = bulk.reduce((n, r) => n + Number(r.quantity), 0);
    const financedIds = new Set(sales.filter((s) => s.finance).map((s) => s.id));
    result.downPaymentReceived = decimal(
      sum(
        payments.filter(
          (p) =>
            p.direction === "In" &&
            financedIds.has(p.sourceId),
        ),
        "amount",
      ),
    );
    result.financeProviders = [
      ...new Set(
        [
          ...sales.map((s) => s.finance?.provider),
          ...returns.map((r) => r.financeProvider),
        ].filter(Boolean),
      ),
    ].map((provider) => {
      const rows = sales.filter((s) => s.finance?.provider === provider),
        ids = new Set(rows.map((s) => s.id));
      return {
        provider,
        invoices: rows.length,
        invoiceValue: decimal(sum(rows, "total")),
        assigned: decimal(
          sum(rows, "financeAssigned") -
            sum(
              returns.filter((r) => r.financeProvider === provider),
              "financeCredit",
            ),
        ),
        receivedAtCheckout: decimal(
          sum(
            payments.filter((p) => p.direction === "In" && ids.has(p.sourceId)),
            "amount",
          ),
        ),
      };
    });
    const saleById = new Map(allSalesForFilter.map((sale) => [sale.id, sale]));
    const canCost =
      u.actor.isOwner || u.actor.permissions?.includes("inventory.cost.view");
    result.breakdowns = {};
    for (const dimension of ["model", "category", "brand", "staff"]) {
      const values = new Map<string, Row>();
      for (const [docs, sign] of [
        [sales, 1],
        [returns, -1],
      ] as [Row[], number][]) {
        for (const doc of docs)
          for (const l of doc.items) {
            const p = productById.get(l.productVariantId),
              original =
                sign === -1 ? saleById.get(doc.saleId) : doc;
            const key =
              dimension === "staff"
                ? (original?.actorId ?? "Unassigned")
                : dimension === "model"
                  ? l.productVariantId
                  : (l[dimension] ?? p?.[dimension] ?? "Other");
            const label =
              dimension === "staff"
                ? (original?.actorName ?? "Unassigned")
                : dimension === "model"
                  ? (p?.name ?? l.description)
                  : key;
            const r = values.get(key) ?? {
              id: key,
              label,
              quantity: 0,
              net: 0,
              profit: 0,
            };
            r.quantity += sign * l.quantity;
            r.net += sign * money(l.total);
            r.profit += sign * (money(l.taxable) - money(l.cost));
            values.set(key, r);
          }
      }
      result.breakdowns[dimension] = [...values.values()]
        .sort((a, b) => b.net - a.net)
        .map(({ net, profit, ...r }) => ({
          ...r,
          netSales: decimal(net),
          ...(canCost ? { grossProfit: decimal(profit) } : {}),
        }));
    }
    const repairJobs = branchRows(u, await u.list("repairJobs"), {
      branchId: q.branchId,
    });
    if (canCost)
      result.workInProgressCost = decimal(
        repairJobs
          .filter(
            (j) =>
              !j.billedSaleId && !["Cancelled", "Delivered"].includes(j.status),
          )
          .reduce((n, j) => n + money(j.partsCost), 0),
      );
    const ledgerEntries = branchRows(u, await u.list("ledger"), q);
    result.collectionsReceived = decimal(
      ledgerEntries
        .filter(
          (e) =>
            ["PaymentReceived", "LenDenReceived"].includes(e.kind) &&
            customer(e),
        )
        .reduce((n, e) => n + money(e.credit), 0),
    );
    if (canCost)
      result.inventoryLossCost = decimal(
        branchRows(u, await u.list("inventoryLosses"), q).reduce(
          (n, r) => n + money(r.cost),
          0,
        ),
      );
    result.scope = {
      from: q.from ?? null,
      to: q.to ?? null,
      transactions: narrowed
        ? "Whole matching invoices and their linked returns/receipts; mixed baskets counted once"
        : "All branch transactions in this period",
      filters: {
        category: q.category ?? "",
        brand: q.brand ?? "",
        finance: q.finance ?? "",
        actorId: q.actorId ?? "",
      },
      balances: "Current outstanding; not limited to the sales period",
      finance: "Assigned to providers; not confirmation of settlement",
      downPayment:
        "Actual receipts at checkout on financed invoices in this period",
    };
    if (u.actor.isOwner || u.actor.permissions?.includes("inventory.cost.view"))
      result.grossProfit = decimal(
        sales.reduce(
          (a, s) =>
            a +
            s.items.reduce(
              (n: number, l: Row) => n + money(l.taxable) - money(l.cost),
              0,
            ),
          0,
        ) -
          returns.reduce(
            (a, s) =>
              a +
              s.items.reduce(
                (n: number, l: Row) => n + money(l.taxable) - money(l.cost),
                0,
              ),
            0,
          ),
      );
    if (canCost && !narrowed)
      result.operatingProfit = decimal(
        money(result.grossProfit, true) -
          money(result.expenses) -
          money(result.inventoryLossCost),
      );
    result.profitBasis =
      "Net taxable sales less returned taxable sales, sold-item cost, recorded expenses and stock losses; excludes unrecorded overheads and income tax.";
    if (
      !u.actor.isOwner &&
      !u.actor.permissions?.includes("inventory.cost.view")
    )
      delete result.stockPurchaseValue;
    return result;
  }
  if (path === "/reports/gst")
    return {
      filterOptions,
      sales: sales
        .flatMap((s) => s.items)
        .map((l) => ({
          hsn: l.hsn,
          rate: l.rate,
          taxable: l.taxable,
          cgst: l.cgst,
          sgst: l.sgst,
          igst: l.igst,
          cess: "0.00",
        })),
      creditNotes: returns.flatMap((n) => n.items),
      notice:
        "Internal GST summary. Review with your accountant before filing.",
    };
  const dates = [
    ...new Set([
      ...sales.map((s) => s.businessDate),
      ...returns.map((s) => s.businessDate),
    ]),
  ].sort();
  const daily = dates.map((date) => ({
    date,
    invoices: sales.filter((s) => s.businessDate === date).length,
    sales: decimal(
      sum(
        sales.filter((s) => s.businessDate === date),
        "total",
      ),
    ),
    returns: decimal(
      sum(
        returns.filter((s) => s.businessDate === date),
        "total",
      ),
    ),
    netSales: decimal(
      sum(
        sales.filter((s) => s.businessDate === date),
        "total",
      ) -
        sum(
          returns.filter((s) => s.businessDate === date),
          "total",
        ),
    ),
  }));
  const top = new Map<string, Row>();
  for (const [rows, sign] of [
    [sales, 1],
    [returns, -1],
  ] as [Row[], number][]) {
    for (const sale of rows)
      for (const l of sale.items) {
        const row = top.get(l.productVariantId) ?? {
          description: l.description,
          quantity: 0,
          net: 0,
        };
        row.quantity += sign * l.quantity;
        row.net += sign * money(l.total);
        top.set(l.productVariantId, row);
      }
  }
  const stock = units.filter((u) => u.status === "InStock"),
    age = (u: Row) =>
      (Date.now() - new Date(u.receivedAtUtc).getTime()) / 86400000;
  return {
    filterOptions,
    availableDevices: stock.length,
    quantityStock: bulk.reduce((a, b) => a + b.quantity, 0),
    inTransit: units.filter((u) => u.status === "InTransit").length,
    aging: [
      { label: "0–30 days", devices: stock.filter((u) => age(u) <= 30).length },
      {
        label: "31–60 days",
        devices: stock.filter((u) => age(u) > 30 && age(u) <= 60).length,
      },
      {
        label: "Over 60 days",
        devices: stock.filter((u) => age(u) > 60).length,
      },
    ],
    topProducts: [...top.values()]
      .sort((a, b) => b.net - a.net)
      .slice(0, 10)
      .map(({ net, ...r }) => ({ ...r, netSales: decimal(net) })),
    daily,
  };
}
async function readStock(u: UnitOfWork, q: Row) {
  u.allow("inventory.view");
  const [unitRows, balanceRows, products] = await Promise.all([
    u.list("units"),
    u.list("balances"),
    u.list("products"),
  ]);
  const filters = { ...q, search: undefined };
  const units = branchRows(u, unitRows, filters);
  const bulk = branchRows(u, balanceRows, filters);
  const productById = new Map(products.map((p) => [p.id, p]));
  let rows: Row[] = [
    ...units.map((r): Row => {
      const product = productById.get(r.productVariantId);
      const unit = catalogStock(r, product);
      return {
        ...unit,
        kind: "unit",
        barcode: product?.barcode ?? "",
        originalDate: r.receivedAtUtc?.slice(0, 10),
        quantity: 1,
        description: [unit.description, ...(r.identifiers ?? [])].join("\n"),
      };
    }),
    ...bulk.map((r): Row => {
      const product = productById.get(r.productVariantId);
      return {
        ...r,
        kind: "quantity",
        sku: product?.sku ?? "",
        barcode: product?.barcode ?? "",
        category: product?.category ?? r.category,
        brand: product?.brand ?? r.brand,
        sellingPrice: product?.sellingPrice ?? r.sellingPrice,
        name: product?.name ?? r.name,
        description: product?.name ?? r.name,
        status: r.quantity > 0 ? "InStock" : "OutOfStock",
      };
    }),
  ].filter(
    (r) =>
      (!q.productVariantId || r.productVariantId === q.productVariantId) &&
      (!q.status || r.status === q.status) &&
      (!q.brand || r.brand === q.brand) &&
      (!q.category || r.category === q.category),
  );
  if (q.availableOnly === true || q.availableOnly === "true")
    rows = rows.filter((r) => r.status === "InStock");
  if (q.stockKind) rows = rows.filter((r) => r.kind === q.stockKind);
  if (
    !u.actor.isOwner &&
    !u.actor.permissions?.includes("inventory.cost.view")
  )
    rows = rows.map((r) => stockVisibility(u, r));
  return { rows: filtered(rows, q), productById };
}

export async function exportRows(
  u: UnitOfWork,
  path: string,
  q: Row,
): Promise<Row[]> {
  u.allow("reports.export");
  if (path.startsWith("/lenden/")) {
    u.allow("customers.credit.view");
    const rows = await accounts(u, { ...q, filter: q.filter ?? "owed" });
    return path.includes("call-sheet")
      ? rows.filter(
          (r) =>
            money(r.lenaHai) > 0 &&
            (!r.safetyStatus || r.safetyStatus === "Clear"),
        )
      : rows;
  }
  if (path.startsWith("/inventory/")) return (await readStock(u, q)).rows;
  if (path.includes("/statement/")) {
    u.allow("customers.credit.view");
    const party = path.split("/")[2];
    return branchRows(u, await u.list("ledger", "partyId", party), q).map(
      (r) => ({
        ...r,
        description: [
          r.note || r.kind,
          r.sourceReference
            ? `Source ${r.sourceReference} · original INR ${r.sourceOriginalAmount}; opening remaining INR ${r.debit}`
            : "",
        ]
          .filter(Boolean)
          .join("\n"),
      }),
    );
  }
  const kind = path.split("/")[2],
    collection =
      kind === "inventory"
        ? "units"
        : kind === "customers"
          ? "parties"
          : kind === "payments"
            ? "payments"
            : kind === "purchases"
              ? "purchases"
              : "sales";
  if (kind === "inventory") return exportRows(u, "/inventory/export", q);
  const permissions: Row = {
    units: "inventory.view",
    parties: "customers.view",
    payments: "payments.view",
    purchases: "purchase.view",
    sales: "sales.view",
  };
  u.allow(permissions[collection]);
  let rows = filtered(branchRows(u, await u.list(collection), q), q);
  if (collection === "sales") {
    const provider = q.financeProvider ?? q.finance;
    if (provider) rows = rows.filter((r) => r.finance?.provider === provider);
    const [catalog, ledger] = await Promise.all([
      u.list("products"),
      u.list("ledger"),
    ]);
    rows = rows.filter((r) => matchesInvoice(r, q, catalog));
    // Replay the whole account once, including older invoices and later payments
    // outside the export period. Only display the requested invoices.
    const account = (r: Row) => JSON.stringify([r.branchId, r.partyId]);
    const byAccount = new Map<string, Row[]>();
    for (const sale of rows) byAccount.set(account(sale), []);
    for (const entry of branchRows(u, ledger, { branchId: q.branchId })) {
      byAccount.get(account(entry))?.push(entry);
    }
    const outstanding = new Map<string, number>();
    const invoice = (key: string, id: string) => JSON.stringify([key, id]);
    for (const [key, entries] of byAccount) {
      for (const source of openOrigins(entries)) {
        const id = invoice(key, source.sourceId);
        outstanding.set(id, (outstanding.get(id) ?? 0) + source.remaining);
      }
    }
    rows = rows.map((r) =>
      saleDto(u, {
        ...r,
        outstanding: decimal(outstanding.get(invoice(account(r), r.id)) ?? 0),
      }),
    );
  }
  if (collection === "payments") {
    const parties = await u.list("parties");
    const byId = new Map(parties.map((party) => [party.id, party]));
    rows = rows.map((r) => ({
      ...r,
      partyName: byId.get(r.partyId)?.name ?? "",
      phone: byId.get(r.partyId)?.phone ?? "",
    }));
    if (invoiceFiltered(q)) {
      const catalog = await u.list("products"),
        ids = new Set(
          branchRows(u, await u.list("sales"), { branchId: q.branchId })
            .filter((s) => matchesInvoice(s, q, catalog))
            .map((s) => s.id),
        );
      rows = rows.filter((r) => ids.has(r.sourceId));
    }
  }
  return rows;
}

function stockVisibility(u: UnitOfWork, row: Row): Row {
  if (u.actor.isOwner || u.actor.permissions?.includes("inventory.cost.view"))
    return row;
  const { cost, costValue, purchaseValue, unitCost, ...safe } = row;
  return Object.fromEntries(
    Object.entries(safe).map(([key, value]) => [
      key,
      Array.isArray(value)
        ? value.map((v) =>
            v && typeof v === "object" ? stockVisibility(u, v) : v,
          )
        : value && typeof value === "object"
          ? stockVisibility(u, value)
          : value,
    ]),
  );
}

function saleDto(u: UnitOfWork, row: Row): Row {
  return stockVisibility(u, {
    ...row,
    financeProvider: row.finance?.provider ?? "",
    financeReference: row.finance?.reference ?? "",
  });
}
