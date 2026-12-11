import {presentationDate} from './date-presentation.js';
import { followupState } from "./ledger-query.js";
import {
  check,
  date,
  decimal,
  hash,
  money,
  page,
  text,
  today,
  MIRROR_SCHEMA_VERSION,
  type Row,
} from "./core.js";
import type { UnitOfWork } from "./store.js";
const can = (u: UnitOfWork, p: string) =>
  u.actor.isOwner || u.actor.permissions?.includes(p);
const scope = (u: UnitOfWork, rows: Row[], q: Row = {}) =>
  rows.filter(
    (r) =>
      (!r.branchId ||
        u.actor.isOwner ||
        u.actor.branchIds?.includes(r.branchId)) &&
      (!q.branchId || r.branchId === q.branchId),
  );
const signed = (rows: Row[]) =>
  rows.reduce(
    (n, r) => n + (r.direction === "Out" ? -1 : 1) * money(r.amount),
    0,
  );
const sum = (rows: Row[], key: string) =>
  rows.reduce((n, r) => n + money(r[key]), 0);
export function financePosition(sale: Row, settlements: Row[]) {
  const assigned = money(sale.financeAssigned) - money(sale.returnedFinance),
    received = signed(
      settlements.filter((s) => s.saleId === sale.id && !s.isReversed),
    );
  return {
    assigned: decimal(assigned),
    received: decimal(received),
    remaining: decimal(assigned - received),
  };
}
export function closingFigures(
  payments: Row[],
  expenses: Row[],
  finance: Row[],
  opening: unknown,
) {
  const valid = payments.filter((p) => !p.isReversed),
    methods = [1, 2, 3, 4, 5, 6].map((method) => {
      const ins = [...valid, ...finance.filter((f) => !f.isReversed)].filter(
          (p) => p.method === method && p.direction === "In",
        ),
        outs = [...valid, ...finance.filter((f) => !f.isReversed)].filter(
          (p) => p.method === method && p.direction === "Out",
        );
      return {
        method,
        received: decimal(sum(ins, "amount")),
        paid: decimal(sum(outs, "amount")),
        expenses: decimal(
          sum(
            expenses.filter((e) => e.method === method),
            "amount",
          ),
        ),
        net: decimal(
          sum(ins, "amount") -
            sum(outs, "amount") -
            sum(
              expenses.filter((e) => e.method === method),
              "amount",
            ),
        ),
      };
    });
  return {
    methods,
    openingCash: decimal(money(opening)),
    expectedCash: decimal(money(opening) + money(methods[0].net, true)),
    receipts: valid.length,
    financeReceipts: finance.length,
  };
}
async function closingPreview(u: UnitOfWork, q: Row) {
  u.allow("reports.view");
  u.allow("shifts.use");
  const branchId = u.branch(q.branchId),
    businessDate = date(q.businessDate ?? today());
  const onDay = (r: Row) => r.businessDate === businessDate;
  const payments = (await u.list("payments", "branchId", branchId)).filter(
      onDay,
    ),
    expenses = (await u.list("expenses", "branchId", branchId)).filter(onDay),
    finance = (await u.list("financeSettlements", "branchId", branchId)).filter(
      onDay,
    );
  const sales = (await u.list("sales", "branchId", branchId)).filter(
      (r) => onDay(r) && r.status === "Completed",
    ),
    returns = (await u.list("creditNotes", "branchId", branchId)).filter(onDay);
  const figures = closingFigures(
    payments,
    expenses,
    finance,
    q.openingCash ?? "0",
  );
  return {
    branchId,
    businessDate,
    ...figures,
    sales: decimal(sum(sales, "total") - sum(returns, "total")),
    previewToken: hash({
      businessDate,
      branchId,
      figures,
      payments,
      expenses,
      finance,
      sales,
      returns,
    }),
  };
}
async function histories(u: UnitOfWork, path: string, q: Row) {
  const [base, id] = path.split("/").filter(Boolean),
    device = base === "inventory";
  u.allow(device ? "inventory.view" : "customers.view");
  const subject = (await u.get(`${device ? "units" : "parties"}/${text(id)}`))!;
  if (device) u.branch(subject.branchId);
  else check(subject.type === "Customer", "Choose a customer.");
  const events: Row[] = [];
  const add = (
    r: Row,
    kind: string,
    title: string,
    detail: string,
    sourceId?: string,
  ) =>
    events.push({
      id: `${kind}-${r.id}`,
      kind,
      title,
      detail,
      businessDate:
        r.businessDate ??
        r.receivedAtUtc?.slice(0, 10) ??
        r.createdAtUtc?.slice(0, 10),
      recordedAt: r.createdAtUtc ?? r.receivedAtUtc,
      sourceId: sourceId ?? r.id,
    });
  if (device) {
    add(
      subject,
      "Stock",
      "Device received",
      [
        subject.imei1,
        subject.serial,
        subject.ram,
        subject.storage,
        subject.color,
      ]
        .filter(Boolean)
        .join(" · "),
    );
    if (
      can(u, "purchase.view") &&
      subject.sourceId &&
      subject.sourceId !== "opening"
    ) {
      const purchase = await u.get(`purchases/${subject.sourceId}`, false);
      if (purchase)
        add(
          purchase,
          "Purchase",
          purchase.number ?? "Purchase",
          purchase.customerSnapshot?.name ?? "Supplier purchase",
        );
    }
  }
  if (can(u, "sales.view")) {
    const sales = scope(u, await u.list("sales"), q).filter(
      (s) =>
        s.status === "Completed" &&
        (device
          ? s.items?.some((i: Row) => i.stockUnitId === id)
          : s.partyId === id),
    );
    for (const s of sales)
      add(
        s,
        "Invoice",
        s.number,
        `${s.customerSnapshot?.name ?? "Customer"} · INR ${s.total}`,
        s.id,
      );
    const ids = new Set(sales.map((s) => s.id));
    for (const r of scope(u, await u.list("creditNotes"), q).filter(
      (r) =>
        ids.has(r.saleId) &&
        (!device || r.items?.some((i: Row) => i.stockUnitId === id)),
    ))
      add(
        r,
        "Return",
        r.number,
        `${r.reason ?? "Return"} · INR ${r.total}`,
        r.saleId,
      );
  }
  if (device) {
    for (const r of scope(u, await u.list("transfers"), {}).filter((t) =>
      t.items?.some((i: Row) => i.stockUnitId === id),
    ))
      add(
        r,
        "Transfer",
        "Stock transfer",
        `${r.fromBranchId} → ${r.toBranchId}`,
      );
    for (const r of await u.list("corrections", "unitId", id))
      add(
        r,
        "Correction",
        "Device correction",
        r.reason ?? "Details corrected",
      );
  } else {
    if (can(u, "payments.view"))
      for (const r of scope(u, await u.list("payments", "partyId", id), q))
        add(
          r,
          "Payment",
          r.isReversed
            ? "Reversed payment"
            : r.direction === "Out"
              ? "Money given"
              : "Money received",
          `INR ${r.amount} · ${r.note ?? r.reference ?? ""}`,
        );
    if (can(u, "customers.credit.view"))
      for (const r of scope(u, await u.list("ledger", "partyId", id), q))
        add(
          r,
          "Ledger",
          r.kind ?? "LenDen",
          `${r.description ?? r.note ?? ""} · Given INR ${r.debit ?? "0"} / received INR ${r.credit ?? "0"}`,
        );
    if (can(u, "customers.credit.view"))
      for (const r of scope(u, await u.list("followups", "customerId", id), q))
        add(
          r,
          "Note",
          r.promiseDate ? `Promise ${r.promiseDate}` : "Customer note",
          r.text ?? r.note ?? "",
        );
  }
  if (can(u, "repairs.view"))
    for (const r of scope(u, await u.list("repairJobs"), q).filter((r) =>
      device
        ? (!!subject.imei1 && r.imei === subject.imei1) ||
          (!!subject.serial && r.serial === subject.serial)
        : r.customerId === id,
    ))
      add(r, "Repair", r.number, `${r.status} · ${r.reportedIssue}`);
  events.sort(
    (a, b) =>
      String(b.businessDate).localeCompare(String(a.businessDate)) ||
      String(b.recordedAt).localeCompare(String(a.recordedAt)),
  );
  return page(
    events.filter(
      (r) =>
        (!q.search ||
          JSON.stringify(r)
            .toLowerCase()
            .includes(String(q.search).toLowerCase())) &&
        (!q.from || r.businessDate >= date(q.from)) &&
        (!q.to || r.businessDate <= date(q.to)),
    ),
    q,
  );
}
export async function businessGet(
  u: UnitOfWork,
  path: string,
  q: Row,
): Promise<any> {
  if (path.endsWith("/history")) return histories(u, path, q);
  const [base, id] = path.split("/").filter(Boolean);
  if (base === "daily-closing") {
    if (id === "preview") return closingPreview(u, q);
    u.allow("reports.view");
    u.allow("shifts.use");
    if (id) {
      const row = (await u.get(`dailyClosings/${text(id)}`))!;
      u.branch(row.branchId);
      const current = await closingPreview(u, row);
      return {
        ...row,
        lateChanges: current.previewToken !== row.previewToken,
        versions: await u.list("closingVersions", "closingId", id),
      };
    }
    return page(
      scope(u, await u.list("dailyClosings"), q).sort((a, b) =>
        b.businessDate.localeCompare(a.businessDate),
      ),
      q,
    );
  }
  if (base === "finance") {
    u.allow("sales.view");
    u.allow("reports.view");
    const settlements = scope(u, await u.list("financeSettlements"), q),
      all = scope(u, await u.list("sales"), q).filter(
        (s) => s.status === "Completed" && s.finance?.provider,
      );
    let invoices = all.map((s) => ({
      id: s.id,
      branchId: s.branchId,
      number: s.number,
      businessDate: s.businessDate,
      provider: s.finance.provider,
      customer: s.customerSnapshot?.name ?? "",
      reference: s.finance.reference ?? "",
      ...financePosition(s, settlements),
    }));
    if (q.provider)
      invoices = invoices.filter((s) => s.provider === q.provider);
    if (q.from)
      invoices = invoices.filter((s) => s.businessDate >= date(q.from));
    if (q.to) invoices = invoices.filter((s) => s.businessDate <= date(q.to));
    if (q.search)
      invoices = invoices.filter((s) =>
        JSON.stringify(s)
          .toLowerCase()
          .includes(String(q.search).toLowerCase()),
      );
    if (q.status === "pending")
      invoices = invoices.filter((s) => money(s.remaining, true) > 0);
    if (q.status === "settled")
      invoices = invoices.filter((s) => money(s.remaining, true) === 0);
    if (q.status === "credit")
      invoices = invoices.filter((s) => money(s.remaining, true) < 0);
    if (id === "export" || id === "pdf") {
      u.allow("reports.export");
      return invoices;
    }
    if (id) {
      const invoice = invoices.find((s) => s.id === id);
      check(invoice, "Finance invoice not found in this shop or branch.", 404);
      return {
        invoice,
        settlements: settlements.filter((s) => s.saleId === id),
      };
    }
    return {
      ...page(invoices, q),
      totals: {
        assigned: decimal(sum(invoices, "assigned")),
        received: decimal(
          invoices.reduce((n, r) => n + money(r.received, true), 0),
        ),
        remaining: decimal(
          invoices.reduce((n, r) => n + money(r.remaining, true), 0),
        ),
      },
      providers: [...new Set(all.map((s) => s.finance.provider))],
    };
  }
  if (base === "workspace-health") {
    check(
      u.actor.isOwner,
      "Only the owner may view setup and recovery health.",
      403,
    );
    const business = (await u.get("config/business"))!,
      settings = (await u.get("config/settings"))!,
      status = (await u.get("publicStatus/sync", false)) ?? {};
    const root = await u.tx.get(u.ref("config/business").parent.parent!);
    if (
      status.sheets === "synced" &&
      (Number(status.lastMirroredRevision ?? -1) !==
        Number(root.get("revision") ?? 0) ||
        status.mirrorSchemaVersion !== MIRROR_SCHEMA_VERSION)
    )
      status.sheets = "pending";
    const checks = [
      {
        id: "shop",
        title: "Shop details",
        done: !!settings.address && !!settings.phone,
      },
      {
        id: "tax",
        title: "GST configuration",
        done: !settings.gstRegistered || !!settings.gstin,
      },
      {
        id: "staff",
        title: "Staff access",
        done: (await u.list("members")).some((m) => !m.isOwner && m.isActive),
      },
      {
        id: "stock",
        title: "Opening stock",
        done:
          (await u.list("units")).length > 0 ||
          (await u.list("balances")).some((b) => b.quantity > 0),
      },
      {
        id: "dues",
        title: "Opening customer dues",
        done: (await u.list("accounts")).length > 0,
      },
      { id: "sheet", title: "Shop workbook", done: status.sheets === "synced" },
      { id: "backup", title: "Recovery backup", done: !!status.lastBackupUtc },
    ];
    return {
      shopName: business.tradeName,
      checks,
      status,
      currentRevision: root.get("revision") ?? 0,
      backupSchedule: "Daily 9 PM · Asia/Kolkata",
      supportEmail: "vahidmansuri702@gmail.com",
    };
  }
  if (base === "owner-alerts") {
    check(u.actor.isOwner, "Only the owner may view exceptions.", 403);
    const alerts: Row[] = [];
    const add = (
      id: string,
      title: string,
      detail: string,
      target: string,
      sourceId = "",
    ) => alerts.push({ id, title, detail, target, sourceId });
    for (const r of scope(u, await u.list("approvals"), q).filter(
      (r) => r.status === "Pending",
    ))
      add(
        r.id,
        r.kind === 'CollectionAttempt' ? 'Staff collection attempt' : "Owner approval needed",
        r.kind === 'CollectionAttempt' ? `${r.requesterName} tried to ${r.operation === 'Payout reversal' ? 'reverse a payout of' : 'receive'} INR ${r.amount} ${r.operation === 'Payout reversal' ? 'for' : 'from'} ${r.customerName}` : `${r.kind} · ${r.requesterName}`,
        "approvals",
        r.id,
      );
    for (const r of scope(u, await u.list("sales"), q).filter(
      (s) => s.status === "Completed",
    ))
      if (r.items?.some((i: Row) => money(i.taxable) < money(i.cost)))
        add(r.id, "Sale below recorded cost", `${r.number} · ${r.customerSnapshot?.name??"Customer"} · total INR ${r.total}`, "invoice", r.id);
    for (const r of scope(u, await u.list("balances"), q).filter(
      (b) => b.quantity < 0,
    ))
      add(
        r.id,
        "Negative stock",
        `${r.description ?? r.productVariantId} · ${r.quantity}`,
        "stock",
      );
    const people = new Map((await u.list('parties')).map(p=>[p.id,p]));
    const products = new Map((await u.list('products')).map(p=>[p.id,p]));
    for (const r of scope(u, await u.list('corrections'), q)
      .sort((a,b)=>String(b.createdAtUtc).localeCompare(String(a.createdAtUtc))).slice(0,20)) {
      const financial=['LenDenEntry','LenDenNote'].includes(r.kind);
      const party=people.get(r.partyId), product=products.get(r.productVariantId??r.before?.productVariantId??r.after?.productVariantId);
      const subject=financial?(party?.name??'Customer'):(product?.name??r.after?.name??r.before?.name??r.before?.imei1??'Stock item');
      alerts.push({id:r.id,title:r.kind==='LenDenNote'?'LenDen note corrected':r.kind==='LenDenEntry'?'LenDen entry corrected':r.kind==='ProductMetadata'?'Product details corrected':'Device details corrected',
        detail:[subject,r.actorName?`By ${r.actorName}`:'',r.reason].filter(Boolean).join(' · '),
        target:financial?'customer':r.unitId?'device':'stock',sourceId:financial?r.partyId:r.unitId??'',
        recordedAtUtc:r.createdAtUtc,reason:r.reason??'',subject,
        before:r.before?{businessDate:r.before.businessDate??'',amount:r.before.debit??'',note:r.before.note??'',name:r.before.name??'',brand:r.before.brand??'',model:r.before.model??'',hsn:r.before.hsn??'',sellingPrice:r.before.sellingPrice??'',imei:r.before.imei1??'',color:r.before.color??'',ram:r.before.ram??'',storage:r.before.storage??''}:null,
        after:r.after?{businessDate:r.after.businessDate??'',amount:r.after.debit??'',note:r.after.note??'',name:r.after.name??'',brand:r.after.brand??'',model:r.after.model??'',hsn:r.after.hsn??'',sellingPrice:r.after.sellingPrice??'',imei:r.after.imei1??'',color:r.after.color??'',ram:r.after.ram??'',storage:r.after.storage??''}:null});
    }
    const accounts = scope(u, await u.list("accounts"), q),
      parties = await u.list("parties");
    const notes = scope(u, await u.list("followups"), q);
    for (const account of accounts) {
      const party = parties.find((p) => p.id === account.partyId),
        state = followupState(
          notes.filter(
            (n) =>
              n.customerId === account.partyId &&
              n.branchId === account.branchId,
          ),
        );
      if (
        money(account.netBalance, true) > 0 &&
        state.promiseDate &&
        state.promiseDate < today() &&
        (!party?.safetyStatus || party.safetyStatus === "Clear")
      )
        add(
          `promise-${account.id}`,
          "Overdue promise",
          `${party?.name ?? "Customer"} · promised ${presentationDate(state.promiseDate)} · pending INR ${account.netBalance}${state.latestNote ? ` · ${state.latestNote}` : ""}`,
          "customer",
          account.partyId,
        );
    }
    const status = (await u.get("publicStatus/sync", false)) ?? {};
    if (
      status.backup === "failed" ||
      !status.lastBackupUtc ||
      Date.now() - Date.parse(status.lastBackupUtc) > 36 * 3600000
    )
      add(
        "backup",
        "Backup needs attention",
        status.lastBackupError ?? "No recent successful backup confirmed.",
        "recovery",
      );
    if (status.sheets === "failed")
      add(
        "sheets",
        "Workbook sync failed",
        status.lastSheetsError ?? "Open Data & recovery.",
        "recovery",
      );
    return page(alerts, q);
  }
  check(false, "Unknown workspace route.", 404);
}
export async function businessPost(
  u: UnitOfWork,
  path: string,
  b: Row,
): Promise<any> {
  const [base, id, action] = path.split("/").filter(Boolean);
  if (base === "daily-closing") {
    const preview = await closingPreview(u, b);
    check(preview.businessDate <= today(), "Cannot close a future day.");
    const key = hash([preview.branchId, preview.businessDate]),
      old = await u.get(`dailyClosings/${key}`, false);
    if (action === "review") {
      check(u.actor.isOwner, "Only the owner may review a closing.", 403);
      check(old && id === old.id, "Closing not found.", 404);
      check(
        old.revision === b.expectedRevision,
        "Closing changed. Refresh.",
        409,
      );
      check(
        old.previewToken === preview.previewToken,
        "Transactions changed after closing. Recount and submit a revision.",
        409,
      );
      check(
        old.status === "Submitted",
        "This closing was already reviewed.",
        409,
      );
      u.put(`dailyClosings/${key}`, {
        ...old,
        status: "Reviewed",
        reviewedAtUtc: u.clock,
        reviewedBy: u.actor.id,
        reviewNote: text(b.note, 1000),
      });
      return { id: key };
    }
    check(!id, "Unknown closing action.");
    check(
      b.previewToken === preview.previewToken,
      "Day totals changed. Refresh and review again.",
      409,
    );
    if (old) {
      check(
        old.revision === b.expectedRevision,
        "Closing already exists or changed. Open it before revising.",
        409,
      );
      u.create("closingVersions", {
        ...old,
        id: undefined,
        closingId: key,
        previousRevision: old.revision,
        reason: text(b.reason, 500),
      });
    }
    check(
      b.actualCash != null && String(b.actualCash).trim().length > 0,
      "Enter the cash physically counted.",
    );
    const actual = money(b.actualCash),
      difference = actual - money(preview.expectedCash, true),
      note = String(b.note ?? "").trim();
    check(!difference || note.length > 0, "Explain the cash difference.");
    u.put(`dailyClosings/${key}`, {
      ...preview,
      id: key,
      status: "Submitted",
      actualCash: decimal(actual),
      difference: decimal(difference),
      note,
      submittedAtUtc: u.clock,
      submittedBy: u.actor.id,
      submittedByName: u.actor.displayName,
    });
    return { id: key };
  }
  if (base === "finance" && action === "settlements") {
    u.allow("finance.settle");
    u.allow("sales.view");
    u.allow("reports.view");
    const sale = (await u.get(`sales/${text(id)}`))!;
    u.branch(sale.branchId);
    check(
      sale.status === "Completed" && sale.finance?.provider,
      "Choose a completed finance invoice.",
    );
    const entryId = path.split("/").filter(Boolean)[3],
      reverse = path.split("/").filter(Boolean)[4];
    if (entryId) {
      check(reverse === "reverse", "Unknown settlement correction.");
      check(u.actor.isOwner, "Only the owner may correct a settlement.", 403);
      const entry = (await u.get(`financeSettlements/${text(entryId)}`))!;
      check(entry.saleId === id, "Settlement not found.", 404);
      check(!entry.isReversed, "This entry was already corrected.", 409);
      u.put(`financeSettlements/${entry.id}`, {
        ...entry,
        isReversed: true,
        reverseReason: text(b.reason, 500),
        reversedAtUtc: u.clock,
        reversedBy: u.actor.id,
      });
      return { id: entry.id };
    }
    const entries = await u.list("financeSettlements", "saleId", id),
      position = financePosition(sale, entries),
      remaining = money(position.remaining, true),
      amount = money(b.amount);
    check(amount > 0, "Enter a positive settlement amount.");
    check(
      b.direction === "In" || b.direction === "Out",
      "Choose receipt or provider refund.",
    );
    check(
      b.direction === "In" ? amount <= remaining : amount <= -remaining,
      "Amount exceeds the remaining provider balance.",
      409,
    );
    check(
      [1, 2, 3, 4].includes(Number(b.method)),
      "Choose Cash, UPI, Card or Bank.",
    );
    check(
      date(b.businessDate ?? today()) <= today(),
      "Record actual receipts on today or an earlier business date.",
    );
    const r = u.create("financeSettlements", {
      saleId: id,
      branchId: sale.branchId,
      provider: sale.finance.provider,
      invoiceNumber: sale.number,
      businessDate: date(b.businessDate ?? today()),
      amount: decimal(amount),
      direction: b.direction,
      method: Number(b.method),
      reference: text(b.reference, 150),
      note: String(b.note ?? "").slice(0, 1000),
    });
    return { id: r.id };
  }
  check(false, "Unknown workspace action.", 404);
}
