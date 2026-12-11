import {
  check,
  date,
  decimal,
  hash,
  id,
  money,
  now,
  page,
  quantity,
  ratio,
  text,
  today,
  type Row,
} from "./core.js";
import { UnitOfWork } from "./store.js";
import { saleQuote, nextNumber, postRoute } from "./retail.js";
import {customerDealingsAllowed} from './customer-status.js';
const scoped = (u: UnitOfWork, rows: Row[], q: Row = {}) =>
  rows.filter(
    (r) =>
      (!r.branchId ||
        u.actor.isOwner ||
        u.actor.branchIds?.includes(r.branchId)) &&
      (!q.branchId || r.branchId === q.branchId) &&
      (!q.status || r.status === q.status) &&
      (!q.search ||
        JSON.stringify(r)
          .toLowerCase()
          .includes(String(q.search).toLowerCase())),
  );
const get = async (u: UnitOfWork, c: string, r: string) =>
  (await u.get(`${c}/${text(r)}`))!;
const event = (u: UnitOfWork, job: Row, kind: string, note: string) =>
  u.create("repairEvents", {
    jobId: job.id,
    branchId: job.branchId,
    kind,
    note,
  });
const visible = (u: UnitOfWork, r: Row) => {
  if (u.actor.isOwner || u.actor.permissions?.includes("inventory.cost.view"))
    return r;
  const { cost, purchaseValue, partsCost, partsPurchaseValue, ...safe } = r;
  return safe;
};
const version = (row: Row, b: Row) =>
  check(
    Number(b.expectedRevision) === row.revision,
    "This record changed. Refresh before saving.",
    409,
  );
const owner = (u: UnitOfWork) =>
  check(u.actor.isOwner, "Only the owner may review this request.", 403);
export async function operationsGet(
  u: UnitOfWork,
  path: string,
  q: Row,
): Promise<any> {
  const [base, recordId, action, photoId] = path.split("/").filter(Boolean);
  if (base === "repairs") {
    u.allow("repairs.view");
    if (recordId === "technicians") {
      u.allow("repairs.manage");
      return scoped(u, await u.list("members"), {})
        .filter(
          (m) => m.isActive && (m.isOwner || m.branchIds?.includes(q.branchId)),
        )
        .map((m) => ({ id: m.id, name: m.displayName }));
    }
    if (!recordId)
      return page(
        scoped(u, await u.list("repairJobs"), q)
          .sort((a, b) => b.createdAtUtc.localeCompare(a.createdAtUtc))
          .map((r) => visible(u, r)),
        q,
      );
    const job = await get(u, "repairJobs", recordId);
    u.branch(job.branchId);
    if (action === "photos") {
      if (photoId) {
        const photo = await get(u, "repairPhotos", photoId);
        check(photo.jobId === job.id, "Photo not found.", 404);
        return photo;
      }
      return (await u.list("repairPhotos", "jobId", job.id)).map(
        ({ base64, ...r }) => r,
      );
    }
    return {
      ...visible(u, job),
      events: (await u.list("repairEvents", "jobId", job.id)).sort((a, b) =>
        a.createdAtUtc.localeCompare(b.createdAtUtc),
      ),
      parts: (await u.list("repairParts", "jobId", job.id)).map((r) =>
        visible(u, r),
      ),
      photos: (await u.list("repairPhotos", "jobId", job.id)).map(
        ({ base64, ...r }) => r,
      ),
    };
  }
  if (base === "shifts") {
    u.allow("shifts.use");
    let rows = scoped(u, await u.list("shifts"), q).filter(
      (r) => u.actor.isOwner || r.staffId === u.actor.id,
    );
    if (recordId) {
      const r = await get(u, "shifts", recordId);
      u.branch(r.branchId);
      check(
        u.actor.isOwner || r.staffId === u.actor.id,
        "This is another staff member’s shift.",
        403,
      );
      return r;
    }
    return page(
      rows.sort((a, b) => b.openedAtUtc.localeCompare(a.openedAtUtc)),
      q,
    );
  }
  if (base === "approvals") {
    if (recordId === 'status') {
      owner(u);
      const rows = scoped(u, await u.list('approvals'), q).filter(r => r.status === 'Pending');
      return {pending: rows.length, collectionAttempts: rows.filter(r => r.kind === 'CollectionAttempt').length, latestAtUtc: rows.map(r => r.createdAtUtc).sort().at(-1) ?? ''};
    }
    if (u.actor.isOwner) u.allow("users.manage");
    else
      check(
        u.actor.permissions?.includes("sales.create") ||
          u.actor.permissions?.includes("inventory.adjust") ||
          u.actor.permissions?.includes("inventory.create"),
        "Review access is unavailable.",
        403,
      );
    let rows = scoped(u, await u.list("approvals"), q).filter(
      (r) => u.actor.isOwner || r.requesterId === u.actor.id,
    );
    if (recordId) {
      const r = rows.find((r) => r.id === recordId);
      check(r, "Review request not found.", 404);
      return r;
    }
    return page(
      rows.sort((a, b) => b.createdAtUtc.localeCompare(a.createdAtUtc)),
      q,
    );
  }
  throw new Error("Unknown operations route");
}
export async function operationsPost(
  u: UnitOfWork,
  path: string,
  b: Row,
): Promise<any> {
  const [base, recordId, action] = path.split("/").filter(Boolean);
  if (base === "repairs") {
    u.allow(recordId ? "repairs.manage" : "repairs.create");
    if (!recordId) {
      const customer = await get(u, "parties", b.customerId),
        branchId = u.branch(b.branchId);
      check(customer.type === "Customer", "Choose a customer.");
      check(
        customerDealingsAllowed(customer),
        "New dealings are blocked for this flagged customer.",
        403,
      );
      const imei = String(b.imei ?? "").trim();
      check(!imei || /^\d{15}$/.test(imei), "IMEI must contain 15 digits.");
      const job = u.create("repairJobs", {
        branchId,
        customerId: customer.id,
        customerName: customer.name,
        phone: customer.phone,
        model: text(b.model, 150),
        imei,
        serial: String(b.serial ?? "").slice(0, 80),
        reportedIssue: text(b.reportedIssue, 1500),
        conditionNote: String(b.conditionNote ?? "").slice(0, 1500),
        accessories: String(b.accessories ?? "").slice(0, 500),
        estimate: decimal(money(b.estimate)),
        approvedEstimate: null,
        status: "Received",
        businessDate: date(b.businessDate ?? today()),
        dueDate: b.dueDate ? date(b.dueDate) : null,
        number: await nextNumber(u, "R", branchId, b.businessDate ?? today()),
        technicianId: null,
        billedSaleId: null,
        partsCost: "0.00",
        partsPurchaseValue: "0.00",
      });
      event(u, job, "Received", job.reportedIssue);
      return { id: job.id };
    }
    const job = await get(u, "repairJobs", recordId);
    u.branch(job.branchId);
    if (action === "photos") {
      const photos = await u.list("repairPhotos", "jobId", job.id);
      check(b.contentType === "image/jpeg", "Use a JPEG condition photo.");
      check(
        typeof b.base64 === "string" && /^[A-Za-z0-9+/]*={0,2}$/.test(b.base64),
        "Invalid photo.",
      );
      const bytes = Buffer.from(b.base64, "base64");
      check(
        bytes.length > 100 &&
          bytes.length <= 100000 &&
          bytes[0] === 255 &&
          bytes[1] === 216 &&
          bytes[2] === 255,
        "Photo must be a JPEG below 100 KB.",
      );
      const digest = hash(bytes.toString("base64")),
        existing = photos.find((p) => p.sha256 === digest);
      if (existing) return { id: existing.id };
      check(
        photos.length < 3,
        "Keep up to three clear condition photos per job.",
      );
      const usage = (await u.get("config/repairPhotoUsage", false)) ?? {
        bytes: 0,
        count: 0,
      };
      check(
        usage.bytes + bytes.length <= 32 * 1024 * 1024,
        "The pilot repair-photo allowance is full. Existing photos are preserved; contact support to expand storage.",
      );
      u.put("config/repairPhotoUsage", {
        bytes: usage.bytes + bytes.length,
        count: usage.count + 1,
      });
      const photo = u.create("repairPhotos", {
        jobId: job.id,
        branchId: job.branchId,
        caption: text(b.caption, 200),
        contentType: "image/jpeg",
        base64: bytes.toString("base64"),
        sha256: digest,
      });
      return { id: photo.id };
    }
    version(job, b);
    check(
      !["Delivered", "Cancelled"].includes(job.status),
      "This job is closed. Create a follow-up rather than rewriting it.",
    );
    if (action === "update") {
      const estimate = decimal(money(b.estimate ?? job.estimate));
      const changed = estimate !== job.estimate;
      if (b.technicianId) {
        const staff = await get(u, "members", b.technicianId);
        check(
          staff.isActive &&
            (staff.isOwner || staff.branchIds?.includes(job.branchId)),
          "Choose an active technician in this branch.",
        );
        job.technicianId = staff.id;
        job.technicianName = staff.displayName;
      }
      check(
        !changed || !job.billedSaleId,
        "An invoiced estimate cannot be rewritten.",
      );
      job.estimate = estimate;
      if ("dueDate" in b) job.dueDate = b.dueDate ? date(b.dueDate) : null;
      if (changed) {
        job.approvedEstimate = null;
        job.customerApproval = null;
        job.status = "AwaitingApproval";
      }
      if (b.note) event(u, job, "Note", text(b.note, 1500));
    } else if (action === "approve-estimate") {
      check(!job.billedSaleId, "An invoiced estimate cannot be rewritten.");
      check(
        ["In person", "Phone", "WhatsApp"].includes(b.channel),
        "Choose how the customer agreed.",
      );
      job.approvedEstimate = job.estimate;
      job.customerApproval = {
        name: text(b.customerName, 120),
        channel: b.channel,
        note: String(b.note ?? "").slice(0, 500),
        recordedBy: u.actor.id,
        atUtc: u.clock,
      };
      job.status = "Approved";
      event(
        u,
        job,
        "Estimate approved",
        `Customer approval recorded by ${u.actor.displayName}: ${b.channel}`,
      );
    } else if (action === "parts") {
      check(
        ["Approved", "Repairing"].includes(job.status) &&
          job.approvedEstimate !== null,
        "Record customer approval before using parts.",
      );
      check(!job.billedSaleId, "Parts on an invoiced job cannot be changed.");
      const product = await get(u, "products", b.productVariantId),
        qty = quantity(b.quantity);
      check(
        !product.serialized && !product.repairServiceJobId,
        "Choose a counted spare part; identified devices cannot be consumed as parts.",
      );
      const balance = await get(
        u,
        "balances",
        hash([product.id, job.branchId]),
      );
      check(balance.quantity >= qty, "Not enough parts in stock.", 409);
      const cost = ratio(money(balance.costValue), qty, balance.quantity),
        purchase = ratio(money(balance.purchaseValue), qty, balance.quantity);
      u.put(`balances/${balance.id}`, {
        ...balance,
        quantity: balance.quantity - qty,
        costValue: decimal(money(balance.costValue) - cost),
        purchaseValue: decimal(money(balance.purchaseValue) - purchase),
      });
      const part = u.create("repairParts", {
        jobId: job.id,
        branchId: job.branchId,
        productVariantId: product.id,
        name: product.name,
        quantity: qty,
        cost: decimal(cost),
        purchaseValue: decimal(purchase),
        returned: false,
      });
      job.partsCost = decimal(money(job.partsCost) + cost);
      job.partsPurchaseValue = decimal(
        money(job.partsPurchaseValue) + purchase,
      );
      event(u, job, "Part used", `${part.name} × ${qty}`);
    } else if (action === "write-off-part") {
      owner(u);
      check(!job.billedSaleId, "Handle a billed job through its invoice.");
      const part = await get(u, "repairParts", b.partId);
      check(
        part.jobId === job.id && !part.returned && !part.writtenOff,
        "This part is already settled or belongs to another job.",
      );
      const reason = text(b.reason, 1000);
      u.create("inventoryLosses", {
        branchId: job.branchId,
        jobId: job.id,
        partId: part.id,
        productVariantId: part.productVariantId,
        quantity: part.quantity,
        cost: part.cost,
        purchaseValue: part.purchaseValue,
        reason,
        businessDate: today(),
        noncash: true,
      });
      u.put(`repairParts/${part.id}`, {
        ...part,
        writtenOff: true,
        writeOffReason: reason,
      });
      job.partsCost = decimal(money(job.partsCost) - money(part.cost));
      job.partsPurchaseValue = decimal(
        money(job.partsPurchaseValue) - money(part.purchaseValue),
      );
      event(u, job, "Owner part write-off", reason);
    } else if (action === "return-part") {
      check(
        b.confirmUnused === true && !job.billedSaleId,
        "Only confirmed unused, uninvoiced parts can be returned.",
      );
      const part = await get(u, "repairParts", b.partId);
      check(
        part.jobId === job.id && !part.returned && !part.writtenOff,
        "This part is already returned or belongs to another job.",
      );
      text(b.reason, 500);
      const balance = await get(
        u,
        "balances",
        hash([part.productVariantId, job.branchId]),
      );
      u.put(`balances/${balance.id}`, {
        ...balance,
        quantity: balance.quantity + part.quantity,
        costValue: decimal(money(balance.costValue) + money(part.cost)),
        purchaseValue: decimal(
          money(balance.purchaseValue) + money(part.purchaseValue),
        ),
      });
      u.put(`repairParts/${part.id}`, {
        ...part,
        returned: true,
        returnReason: b.reason,
      });
      job.partsCost = decimal(money(job.partsCost) - money(part.cost));
      job.partsPurchaseValue = decimal(
        money(job.partsPurchaseValue) - money(part.purchaseValue),
      );
      event(u, job, "Unused part returned", text(b.reason, 500));
    } else if (action === "prepare-invoice") {
      u.allow("sales.create");
      check(
        job.status === "Ready" &&
          !job.billedSaleId &&
          job.approvedEstimate === job.estimate,
        "A ready job with current customer approval is required.",
      );
      const serviceId = job.serviceProductId ?? id(),
        tax = await get(u, "taxRates", b.taxRateId ?? "tax18"),
        settings = await get(u, "config", "settings");
      const sac = String(settings.repairSac ?? "9987");
      check(/^\d{4,8}$/.test(sac), "Configure the repair-service SAC.");
      const product = {
        id: serviceId,
        name: `Repair ${job.number} · ${job.model}`,
        category: "Repair service",
        brand: "Service",
        sku: `SERVICE-${job.number}`,
        hsn: sac,
        taxRateId: tax.id,
        rate: tax.rate,
        sellingPrice: job.estimate,
        serialized: false,
        requiresImei: false,
        isActive: true,
        repairServiceJobId: job.id,
      };
      u.put(`products/${serviceId}`, product);
      job.serviceProductId = serviceId;
      u.put(`repairJobs/${job.id}`, job);
      return { job, product };
    } else if (action === "status") {
      const allowed: Row = {
        Received: ["Diagnosing", "AwaitingApproval", "Cancelled"],
        Diagnosing: ["AwaitingApproval", "Cancelled"],
        AwaitingApproval: ["Cancelled"],
        Approved: ["Repairing", "Cancelled"],
        Repairing: ["Ready", "AwaitingApproval", "Cancelled"],
        Ready: ["Delivered", "Repairing", "Cancelled"],
      };
      check(
        allowed[job.status]?.includes(b.status),
        "This repair status transition is not allowed.",
      );
      if (b.status === "Ready")
        check(
          job.approvedEstimate === job.estimate,
          "Customer approval is needed for the final estimate.",
        );
      if (b.status === "Delivered") {
        check(
          job.billedSaleId || money(job.estimate) === 0,
          "Issue the repair invoice before delivery.",
        );
        job.deliveryAcknowledgement = {
          name: text(b.customerName, 120),
          note: String(b.note ?? "").slice(0, 500),
          atUtc: u.clock,
          recordedBy: u.actor.id,
        };
      }
      if (b.status === "Cancelled") {
        check(
          !job.billedSaleId,
          "Handle a billed repair through its invoice return/correction process.",
        );
        check(
          (await u.list("repairParts", "jobId", job.id)).every(
            (p) => p.returned || p.writtenOff,
          ),
          "Return confirmed unused parts before cancelling; used/damaged parts require owner reconciliation.",
        );
      }
      if (b.status === "AwaitingApproval") job.approvedEstimate = null;
      job.status = b.status;
      event(u, job, b.status, String(b.note ?? b.status));
    } else {
      check(false, "Unknown repair action.");
    }
    u.put(`repairJobs/${job.id}`, job);
    return { id: job.id };
  }
  if (base === "shifts") {
    u.allow("shifts.use");
    if (!recordId) {
      check(
        !(await u.list("shifts", "staffId", u.actor.id)).some(
          (s) => s.status === "Open",
        ),
        "Close your current shift first.",
      );
      const row = u.create("shifts", {
        branchId: u.branch(b.branchId),
        staffId: u.actor.id,
        staffName: u.actor.displayName,
        openingCash: decimal(money(b.openingCash)),
        openedAtUtc: u.clock,
        status: "Open",
      });
      return { id: row.id };
    }
    const shift = await get(u, "shifts", recordId);
    u.branch(shift.branchId);
    check(
      u.actor.isOwner || shift.staffId === u.actor.id,
      "This is another staff member’s shift.",
      403,
    );
    version(shift, b);
    check(shift.status === "Open", "This shift is already closed.");
    const payments = [
        ...(await u.list("payments", "branchId", shift.branchId)),
        ...(await u.list("financeSettlements", "branchId", shift.branchId)),
      ].filter(
        (p) =>
          p.actorId === shift.staffId &&
          p.createdAtUtc >= shift.openedAtUtc &&
          !p.isReversed &&
          p.method === 1,
      ),
      expenses = (await u.list("expenses", "branchId", shift.branchId)).filter(
        (p) =>
          p.actorId === shift.staffId &&
          p.createdAtUtc >= shift.openedAtUtc &&
          p.method === 1,
      );
    const actual = money(b.actualCash),
      movement =
        payments.reduce(
          (n, p) => n + (p.direction === "In" ? 1 : -1) * money(p.amount),
          0,
        ) - expenses.reduce((n, p) => n + money(p.amount), 0),
      expected = money(shift.openingCash) + movement;
    u.put(`shifts/${shift.id}`, {
      ...shift,
      closedAtUtc: u.clock,
      status: "Closed",
      actualCash: decimal(actual),
      expectedCash: decimal(expected),
      difference: decimal(actual - expected),
      note: String(b.note ?? "").slice(0, 1000),
    });
    return { id: shift.id };
  }
  if (base === "approvals") {
    if (!recordId) {
      u.allow("sales.create");
      const q = await saleQuote(u, b.request);
      check(
        q.requiresApproval,
        "This sale does not need an owner discount approval.",
      );
      const row = u.create("approvals", {
        kind: "SaleDiscount",
        branchId: u.branch(b.request.branchId),
        request: b.request,
        quoteToken: q.quoteToken,
        requesterId: u.actor.id,
        requesterName: u.actor.displayName,
        status: "Pending",
        reason: text(b.reason, 500),
        amount: q.discountValue,
        expiresAtUtc: new Date(
          Date.parse(u.clock) + 24 * 3600000,
        ).toISOString(),
      });
      return { id: row.id };
    }
    owner(u);
    const row = await get(u, "approvals", recordId);
    u.branch(row.branchId);
    version(row, b);
    check(
      row.status === "Pending",
      "This request has already been reviewed.",
      409,
    );
    if (row.kind === 'CollectionAttempt') {
      check(action === 'acknowledge', 'Collection attempts can only be acknowledged; collect personally from LenDen.');
      u.put(`approvals/${row.id}`, {...row, status: 'Reviewed', reviewerId: u.actor.id, reviewedAtUtc: u.clock, reviewNote: text(b.note, 500)});
      return {id: row.id, moneyPosted: false};
    }
    check(["approve", "reject"].includes(action), "Choose approve or reject.");
    if (action === "approve") {
      check(row.expiresAtUtc >= u.clock, "This request has expired.");
      if (row.kind === "SaleDiscount") {
        const current = await saleQuote(u, row.request);
        check(
          current.quoteToken === row.quoteToken,
          "Prices, stock or GST changed. Ask staff to review again.",
          409,
        );
      } else if (["StockCorrection", "ProductCorrection"].includes(row.kind)) {
        await postRoute(u, row.route, row.request);
      }
    }
    u.put(`approvals/${row.id}`, {
      ...row,
      status: action === "approve" ? "Approved" : "Rejected",
      reviewerId: u.actor.id,
      reviewedAtUtc: u.clock,
      reviewNote: text(b.note, 500),
    });
    return { id: row.id };
  }
  check(false, "Unsupported operational action.");
}
