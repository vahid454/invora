import {check, decimal, money, openOrigins, text, type Row} from './core.js';

/** Validate against authoritative outstanding entries inside the posting transaction. */
export function paymentAllocations(entries: Row[], body: Row, partyId: string, branchId: string): Row[] {
  check(body.allocations == null || Array.isArray(body.allocations), 'Choose valid payment allocations.');
  const selected: Row[] = body.allocations ?? [];
  if (!selected.length) {
    check(body.autoAllocate !== false, 'Choose entries for this payment.');
    return [];
  }
  check(selected.length <= 100, 'Split a payment across at most 100 entries.');
  const origins = new Map(openOrigins(entries.filter(e => e.partyId === partyId && e.branchId === branchId)).map(e => [e.id, e]));
  const seen = new Set<string>();
  const plan = selected.map(a => {
    const entryId = text(a?.entryId), amount = money(a.amount);
    check(!seen.has(entryId), 'An entry can only be selected once.');
    seen.add(entryId);
    const origin = origins.get(entryId);
    check(origin, 'A selected due is no longer available. Reload entries and review the payment.', 409);
    check(amount > 0, 'Each selected amount must be greater than zero.');
    if (a.expectedRemaining != null)
      check(money(a.expectedRemaining) === origin.remaining, 'A selected balance changed. Reload entries and review the payment.', 409);
    check(amount <= origin.remaining, 'A selected amount exceeds the remaining due. Reload entries and review the payment.', 409);
    return {
      entryId, amount: decimal(amount), sourceId: origin.sourceId ?? null,
      originalDate: origin.businessDate,
      label: origin.sourceReference || origin.note || origin.kind,
      remainingBefore: decimal(origin.remaining), remainingAfter: decimal(origin.remaining - amount),
    };
  });
  const total = money(body.amount);
  let applied = 0;
  for (const a of plan) {
    applied += money(a.amount);
    check(applied <= total, 'Selected amounts must equal the total payment exactly.');
  }
  check(applied === total, 'Selected amounts must equal the total payment exactly.');
  return plan;
}

/** Historical receipt balances, never presented as today's live balances. */
export function paymentReceiptRows(payment: Row): Row[] {
  const methods = ['', 'Cash', 'UPI', 'Card', 'Bank', 'Cheque', 'Other'];
  return [{
    businessDate: payment.businessDate,
    detail: [payment.partyName, 'RECEIPT TOTAL', methods[payment.method] || 'Other', payment.reference, payment.note].filter(Boolean).join('\n'),
    amount: payment.amount, after: '',
  }, ...(payment.allocations ?? []).map((a: Row) => ({
    businessDate: a.originalDate,
    detail: `Applied to: ${a.label}\nEntry: ${a.entryId}`,
    amount: a.amount, after: a.remainingAfter,
  }))];
}
export const paymentReceiptColumns = [
  {key:'businessDate',label:'Receipt / original date',width:80},
  {key:'detail',label:'Customer / allocation details',width:240},
  {key:'amount',label:'Receipt / applied INR',width:100,align:'right' as const},
  {key:'after',label:'Due after receipt INR',width:107,align:'right' as const},
];
