import {check, date, decimal, hash, money, openOrigins, text, type Row} from './core.js';
import type {UnitOfWork} from './store.js';

export function isCorrectableDue(entry: Row): boolean {
  return ['OpeningDue','LenDenGiven'].includes(entry.kind) && money(entry.debit) > 0 && money(entry.credit) === 0 && !entry.reversed;
}
async function correctionContext(u: UnitOfWork, entryId: string) {
  check(u.actor.isOwner, 'Only the owner can correct a LenDen entry.', 403);
  const entry = (await u.get(`ledger/${text(entryId)}`))!;
  const branch = u.branch(entry.branchId);
  check(isCorrectableDue(entry), 'Correct manual dues or money given here. Posted invoices and receipts require their return/reversal workflow.');
  const party = (await u.get(`parties/${entry.partyId}`))!;
  check(party.type === 'Customer', 'Choose a customer LenDen entry.');
  const entries = (await u.list('ledger','partyId',party.id)).filter(e => e.branchId === branch);
  check(!entries.some(e => e.kind === 'PaymentReversal' && e.sourceId === entry.sourceId), 'This entry was reversed and cannot be corrected.',409);
  const account = (await u.get(`accounts/${hash([party.id, branch])}`))!;
  const remaining = openOrigins(entries).find(e => e.id === entry.id)?.remaining ?? 0;
  return {entry, party, account, remaining, applied: money(entry.debit) - remaining};
}
export async function getDueCorrection(u: UnitOfWork, entryId: string): Promise<Row> {
  const {entry,party,account,remaining,applied}=await correctionContext(u,entryId);
  return {entry, customerName:party.name, accountBalance:account.netBalance,
    accountRevision:account.revision??0,remaining:decimal(remaining),applied:decimal(applied),
    history:(await u.list('corrections','entryId',entryId)).sort((a,b)=>String(b.createdAtUtc).localeCompare(String(a.createdAtUtc)))};
}
export async function correctDue(u: UnitOfWork, entryId: string, b: Row): Promise<Row> {
  const {entry,party,account,applied}=await correctionContext(u,entryId);
  check(b.expectedRevision === Number(entry.revision??0) && b.expectedAccountRevision === Number(account.revision??0),
    'This entry or customer balance changed. Reload and review the correction.',409);
  const reason=text(b.reason,1000), day=date(b.businessDate), amount=money(b.amount), note=String(b.note ?? '');
  check(amount>0,'Corrected amount must be greater than zero.');
  check(amount>=applied,'The corrected amount cannot be lower than payments already applied. Review or reverse the relevant receipt first.',409);
  check(note.length<=2000,'Keep the register note within 2000 characters.');
  const before={businessDate:entry.businessDate,amount:entry.debit,note:entry.note??''};
  const after={businessDate:day,amount:decimal(amount),note};
  check(before.businessDate!==after.businessDate || before.amount!==after.amount || before.note!==after.note,'Change the date, amount or note before saving.');
  const updated:Row={...entry,businessDate:day,debit:decimal(amount),note};
  // Historical imported receipts stay accounted for exactly once. The source
  // archive and before snapshot remain unchanged; adjust the displayed original.
  if(entry.sourceOriginalAmount != null) {
    const historical = money(entry.sourceOriginalAmount)-money(entry.debit);
    check(historical>=0,'Imported original amount needs reconciliation before correction.');
    updated.sourceOriginalAmount=decimal(amount+historical);
    money(updated.sourceOriginalAmount);
  }
  let payment:Row|null=null;
  if(entry.kind==='LenDenGiven') {
    payment=(await u.get(`payments/${entry.sourceId}`))!;
    check(!payment.isReversed && payment.partyId===party.id && payment.branchId===entry.branchId && payment.direction==='Out' && !payment.sourceId,
      'This payment cannot be corrected here. Review its reversal history.',409);
  }
  const balance = money(account.netBalance,true)+amount-money(entry.debit);
  money(decimal(balance),true);
  const correction=u.create('corrections',{
    kind:'LenDenEntry',entryId,partyId:party.id,branchId:entry.branchId,reason,
    before:entry,after:updated,paymentBefore:payment,paymentAfter:payment?{...payment,amount:decimal(amount),businessDate:day,note}:null,
  });
  u.put(`ledger/${entryId}`,{...updated,lastCorrectionId:correction.id,lastCorrectionReason:reason,lastCorrectedAtUtc:u.clock,correctionCount:Number(entry.correctionCount??0)+1});
  u.put(`accounts/${account.id}`,{...account,netBalance:decimal(balance)});
  if(payment) u.put(`payments/${payment.id}`,{...payment,amount:decimal(amount),businessDate:day,note,lastCorrectionId:correction.id});
  return {id:entryId,correctionId:correction.id,balance:decimal(balance)};
}
