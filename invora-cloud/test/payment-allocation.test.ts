import {test} from 'node:test';
import assert from 'node:assert/strict';
import {openOrigins, type Row} from '../src/core.js';
import {paymentAllocations} from '../src/payment-allocation.js';
const loan = (id:string, amount='1000', date='2024-01-01', extra:Row={}) => ({id, partyId:'c', branchId:'main', sourceId:'shared-import', businessDate:date, createdAtUtc:date, kind:'OpeningDue', note:id, debit:amount, credit:'0', ...extra});
const paid = (id:string, target:string, amount='500', date='2026-12-08') => loan(id,'0',date,{sourceId:'receipt',credit:amount,allocationMode:'Selected',targetEntryId:target});
const rows = [loan('old'),loan('new','1000','2025-06-06')];
const body = (allocations:Row[], amount='1000') => ({amount,allocations,autoAllocate:false});
test('one receipt targets separate entries even from the same import batch',()=>{
 const plan = paymentAllocations(rows,body([{entryId:'old',amount:'500',expectedRemaining:'1000'},{entryId:'new',amount:'500',expectedRemaining:'1000'}]),'c','main');
 assert.deepEqual(plan.map(a=>[a.entryId,a.remainingAfter]),[['old','500.00'],['new','500.00']]);
 assert.deepEqual(openOrigins([...rows,paid('p1','old'),paid('p2','new')]).map(e=>[e.id,e.remaining]),[['old',50000],['new',50000]]);
});
test('backdated selected receipts retain exact allocation and ordinary receipts stay oldest first',()=>{
 assert.deepEqual(openOrigins([...rows,paid('p','new','500','2023-01-01')]).map(e=>e.remaining),[100000,50000]);
 assert.deepEqual(openOrigins([...rows,loan('auto','0','2026-12-08',{credit:'100',sourceId:'auto'}) ,paid('p','new')]).map(e=>e.remaining),[90000,50000]);
});
test('reversing split receipt restores both source balances',()=>{
 const reversal=loan('rev','1000','2026-12-09',{kind:'PaymentReversal',sourceId:'receipt'});
 assert.deepEqual(openOrigins([...rows,paid('p1','old'),paid('p2','new'),reversal]).map(e=>e.remaining),[100000,100000]);
});
test('voiding selected original releases paid amount as credit without losing money',()=>{
 const voided=loan('rev','0','2026-12-09',{kind:'PaymentReversal',sourceId:'shared-import',credit:'2000'});
 assert.equal(openOrigins([...rows,paid('p','new'),voided]).length,0);
 const isolated=[loan('old','1000','2024-01-01',{sourceId:'one'}),loan('new','1000','2025-01-01',{sourceId:'two'}),paid('p','new'),loan('rev','0','2026-12-09',{kind:'PaymentReversal',sourceId:'two',credit:'1000'})];
 assert.deepEqual(openOrigins(isolated).map(e=>[e.id,e.remaining]),[['old',50000]]);
});
test('selected receipt never settles another customer or branch',()=>{
 assert.deepEqual(openOrigins([...rows,paid('foreign','new','500','2026-12-08'),loan('other','1000','2024-01-01',{partyId:'other'})]).map(e=>[e.id,e.remaining]),[['old',100000],['new',50000],['other',100000]]);
 for(const e of [{...rows[0],partyId:'other'},{...rows[0],branchId:'elsewhere'}]) assert.throws(()=>paymentAllocations([e],body([{entryId:'old',amount:'1000'}]),'c','main'),/no longer available/);
});
test('rejects duplicate, missing, negative, overpaid, malformed, stale and mismatched allocations',()=>{
 for(const allocations of [
   [{entryId:'old',amount:'500'},{entryId:'old',amount:'500'}],
   [{entryId:'missing',amount:'1000'}], [{entryId:'old',amount:'-1'}],
   [{entryId:'old',amount:'1001'}], [{entryId:'old',amount:'500.001'}],
   [{entryId:'old',amount:'1000',expectedRemaining:'1001'}], [{entryId:'old',amount:'999.99'}],
   [{entryId:'old',amount:'0'}], [null],
 ]) assert.throws(()=>paymentAllocations(rows,body(allocations as Row[]),'c','main'));
 assert.throws(()=>paymentAllocations(rows,{amount:'1',allocations:{}},'c','main'));
 assert.throws(()=>paymentAllocations(rows,body([]),'c','main'),/Choose entries/);
 assert.deepEqual(paymentAllocations(rows,{amount:'500'},'c','main'),[]);
});

test('receipt rows distinguish the total from allocation lines and retain original dates',async()=>{
 const {paymentReceiptRows}=await import('../src/payment-allocation.js');
 const rows=paymentReceiptRows({partyName:'Customer',businessDate:'2026-12-08',amount:'1000.00',method:2,reference:'UPI-123',note:'Collection',allocations:[{entryId:'old',originalDate:'2024-01-01',label:'Old account',amount:'500.00',remainingAfter:'500.00'}]});
 assert.equal(rows[0].amount,'1000.00');assert(rows[0].detail.includes('RECEIPT TOTAL'));assert(rows[0].detail.includes('UPI'));
 assert.equal(rows[1].businessDate,'2024-01-01');assert.equal(rows[1].after,'500.00');
});
