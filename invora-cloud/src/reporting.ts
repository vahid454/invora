import { decimal, money, type Row } from "./core.js";

/** Match whole invoices: mixed baskets are counted once, never partially prorated. */
export function matchesInvoice(row: Row, q: Row, catalog: Row[] = []): boolean {
  const provider = q.financeProvider || q.finance;
  return (
    (!provider || row.finance?.provider === provider) &&
    (!q.actorId || row.actorId === q.actorId) &&
    (!q.productVariantId ||
      row.items?.some((l: Row) => l.productVariantId === q.productVariantId)) &&
    (!q.brand ||
      row.items?.some(
        (l: Row) =>
          (l.brand ??
            catalog.find((p) => p.id === l.productVariantId)?.brand) ===
          q.brand,
      )) &&
    (!q.category ||
      row.items?.some(
        (l: Row) =>
          (l.category ??
            catalog.find((p) => p.id === l.productVariantId)?.category) ===
          q.category,
      ))
  );
}
export function invoiceFiltered(q: Row): boolean {
  return !!(
    q.financeProvider ||
    q.finance ||
    q.actorId ||
    q.productVariantId ||
    q.brand ||
    q.category
  );
}

/** Explicit human-readable schemas; no nested JSON cells or internal auth/audit fields. */
export function exportRecordRows(path: string, rows: Row[]): Row[] {
  if (path.includes("/statement/"))
    return rows.map((r) => ({
      "Original date": r.businessDate,
      "Source / reference": r.sourceReference ?? r.sourceId,
      "Entry type": r.kind,
      "Given / opening due INR": r.debit,
      "Received / credited INR": r.credit,
      "Original source amount INR": r.sourceOriginalAmount,
      "Historical source receipts INR": r.sourceReceivedAmount,
      "Source status": r.sourceStatus,
      Note: r.note,
    }));
  if (path.startsWith("/lenden/"))
    return rows.flatMap((r) => {
      const origins = r.origins?.length ? r.origins : [{}];
      return origins.map((o: Row) => ({
        "Original date": o.businessDate ?? r.originalDate ?? "",
        Customer: r.name,
        Phone: r.phone,
        "Alternate phone": r.alternatePhone,
        "Supporting contact": [r.companionName, r.companionPhone]
          .filter(Boolean)
          .join(" · "),
        Address: r.address,
        "Source / reference": o.sourceReference ?? o.sourceId ?? o.kind ?? "",
        "Original amount INR":
          o.originalAmount ?? o.sourceOriginalAmount ?? o.debit ?? "",
        "Remaining for this entry INR": o.remaining ?? r.lenaHai,
        "Customer total due INR": decimal(
          Math.max(0, money(r.accountNetBalance ?? r.lenaHai ?? "0", true)),
        ),
        "Shop owes INR": r.denaHai,
        Note: [o.note, r.latestNote].filter(Boolean).join(" · "),
        "Promise date": r.promiseDate,
        "Next contact date": r.nextContactDate,
        "Last outcome": r.lastOutcome,
        "Internal contact status": r.safetyStatus,
      }));
    });
  if (path.includes("inventory"))
    return rows.map((r) => ({
      "Received date": r.originalDate,
      Item: r.name,
      Brand: r.brand,
      Category: r.category,
      Type: r.itemType,
      Status: r.status,
      Quantity: r.quantity,
      "IMEI 1": r.imei1,
      "IMEI 2": r.imei2,
      Serial: r.serial,
      RAM: r.ram,
      "ROM / storage": r.storage,
      Colour: r.color,
      HSN: r.hsn,
      "GST rate %": r.rate,
      ...("purchaseValue" in r
        ? { "Purchase value INR": r.purchaseValue }
        : {}),
      "Selling price INR": r.sellingPrice,
      Barcode: r.barcode,
      Notes: r.notes,
    }));
  if (path.includes("sales") || path.includes("purchases"))
    return rows.map((r) => ({
      Date: r.businessDate,
      Number: r.number,
      Status: r.status,
      "Customer / supplier":
        r.billToSnapshot?.businessName ||
        r.billToSnapshot?.name ||
        r.customerSnapshot?.name ||
        r.supplierSnapshot?.name ||
        r.partySnapshot?.name ||
        r.customerName ||
        r.supplierName,
      Phone:
        r.billToSnapshot?.phone ??
        r.customerSnapshot?.phone ??
        r.supplierSnapshot?.phone ??
        r.partySnapshot?.phone,
      Address:
        r.billToSnapshot?.address ??
        r.customerSnapshot?.address ??
        r.supplierSnapshot?.address ??
        r.partySnapshot?.address,
      "Account customer": r.customerSnapshot?.name ?? r.customerName,
      "Bill to GSTIN": r.billToSnapshot?.gstin ?? r.customerSnapshot?.gstin,
      Items: (r.items ?? [])
        .map(
          (l: Row) =>
            `${l.description} × ${l.quantity}${l.identifiers?.length ? " · " + l.identifiers.join(" / ") : l.imei1 ? " · IMEI " + l.imei1 : ""}${l.serial ? " · SN " + l.serial : ""}`,
        )
        .join(" | "),
      "Taxable INR": r.taxable,
      "CGST INR": r.cgst,
      "SGST INR": r.sgst,
      "IGST INR": r.igst,
      "Discount INR": r.checkoutDiscount,
      "Total INR": r.total,
      "Received at checkout INR": r.paid ?? r.received,
      "Exchange INR": r.exchange,
      "Finance provider": r.finance?.provider,
      "Finance reference": r.finance?.reference,
      "Assigned to finance INR": r.financeAssigned,
      "Current customer due INR": r.outstanding,
      Staff: r.actorName,
      Note: r.note,
    }));
  if (path.includes("payments"))
    return rows.map((r) => ({
      Date: r.businessDate,
      "Customer / supplier": r.partyName ?? r.name,
      Phone: r.phone,
      Direction: r.direction,
      "Amount INR": r.amount,
      Method:
        (
          {
            1: "Cash",
            2: "UPI",
            3: "Card",
            4: "Bank transfer",
            5: "Cheque",
            6: "Other",
          } as Row
        )[r.method] ?? r.method,
      Reference: r.reference,
      Source: r.sourceId,
      Reversed: !!r.isReversed,
      Note: r.note,
      Staff: r.actorName,
    }));
  return rows;
}
