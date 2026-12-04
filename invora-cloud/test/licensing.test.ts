import {test} from 'node:test';import assert from 'node:assert/strict';import {createHmac} from 'node:crypto';
import {ANNUAL_PLAN,addLicenseYear,licenseFromPayments,licenseStatus,assertLicensed} from '../src/licensing-policy.js';
import {verifySignature,checkedPayment} from '../src/licensing.js';
test('annual plan is fixed at 499 INR and calendar-year renewals clamp leap days',()=>{
 assert.equal(ANNUAL_PLAN.amount,49900);assert.equal(ANNUAL_PLAN.currency,'INR');
 assert.equal(addLicenseYear('2024-02-29T12:20:30Z'),'2025-02-28T12:20:30.000Z');
 assert.equal(addLicenseYear('2026-12-03T12:20:30Z'),'2027-12-03T12:20:30.000Z');
});
test('early renewals stack, late renewals start fresh, test and refunded payments never grant access',()=>{
 const paid=(id:string,paidAtUtc:string,extra={})=>({id,paidAtUtc,status:'Captured',mode:'live',...extra});
 const a=paid('a','2026-12-03T00:00:00.000Z'),b=paid('b','2027-01-03T00:00:00.000Z');
 assert.equal(licenseFromPayments([b,a]).expiresAtUtc,'2028-12-03T00:00:00.000Z');
 assert.equal(licenseFromPayments([a,paid('c','2028-01-03T00:00:00.000Z')]).expiresAtUtc,'2029-01-03T00:00:00.000Z');
 assert.equal(licenseFromPayments([{...a,status:'Refunded'},b]).expiresAtUtc,'2028-01-03T00:00:00.000Z');
 assert.equal(licenseFromPayments([paid('t','2026-12-03T00:00:00Z',{mode:'test'})]).expiresAtUtc,null);
});
test('unconfigured platform preserves access; enforced new/expired shops are read-only; legacy grace is bounded',()=>{
 const clock=Date.parse('2026-12-03T12:00:00Z');
 assert.equal(licenseStatus({}, {},{},clock).writeAllowed,true);
 const config={enabled:true,enforceFromUtc:'2026-12-03T00:00:00Z',existingGraceUntilUtc:'2026-12-17T00:00:00Z'};
 assert.equal(licenseStatus(config,{}, {createdAtUtc:'2026-12-02'},clock).status,'Grace');
 assert.equal(licenseStatus(config,{}, {createdAtUtc:'2026-12-04'},clock).writeAllowed,false);
 assert.equal(licenseStatus(config,{}, {createdAtUtc:'2026-12-02'},Date.parse('2026-12-18')).writeAllowed,false);
 const expired=licenseStatus({enabled:true},{expiresAtUtc:'2026-12-03T12:00:00Z'},{},clock);assert.equal(expired.status,'Expired');assert.throws(()=>assertLicensed(expired));
 assert.equal(licenseStatus({enabled:true},{expiresAtUtc:'2027-01-01'},{},clock).status,'Active');
});
test('HMAC uses exact raw bytes and rejects changed bodies, malformed and incorrect signatures',()=>{
 const body=Buffer.from('{"amount":49900}'),secret='not-a-real-key',signature=createHmac('sha256',secret).update(body).digest('hex');
 verifySignature(body,signature,secret);
 for(const bad of ['',signature.slice(1),'0'.repeat(64)])assert.throws(()=>verifySignature(body,bad,secret));
 assert.throws(()=>verifySignature(Buffer.from('{ "amount":49900}'),signature,secret));
});
test('only captured fixed-price matching-order payments or full refunds can alter licensing',()=>{
 const intent={id:'i',shopId:'s',orderId:'order_123'},order={id:'order_123',receipt:'i',notes:{invoraIntent:'i',invoraShop:'s'},amount:49900,currency:'INR',status:'paid'},p={order_id:'order_123',amount:49900,currency:'INR',status:'captured',captured:true};
 assert.equal(checkedPayment(p,order,intent),'Captured');
 for(const patch of [{amount:499},{currency:'USD'},{status:'authorized'},{captured:false},{order_id:'order_other'}])assert.throws(()=>checkedPayment({...p,...patch},order,intent));
 assert.throws(()=>checkedPayment(p,{...order,notes:{...order.notes,invoraShop:'other'}},intent));
 assert.equal(checkedPayment({...p,status:'refunded',amount_refunded:49900},order,intent),'Refunded');
 assert.throws(()=>checkedPayment({...p,status:'refunded',amount_refunded:100},order,intent));
});

test('UPI QR fixes payee, amount and currency and normalizes bank references',async()=>{
 const {manualUpiDetails,upiReference}=await import('../src/licensing-manual.js');
 const details=manualUpiDetails({manualPaymentsEnabled:true,manualUpiId:'8109300454@ybl',manualPayeeName:'Vahid Kha Mansuri'}),uri=new URL(details.upiUri);
 assert.equal(uri.protocol,'upi:');assert.equal(uri.hostname,'pay');assert.equal(uri.searchParams.get('pa'),'8109300454@ybl');assert.equal(uri.searchParams.get('pn'),'Vahid Kha Mansuri');assert.equal(uri.searchParams.get('am'),'499.00');assert.equal(uri.searchParams.get('cu'),'INR');
 assert.equal(upiReference('1234 5678 9012'),'123456789012');for(const bad of ['paid','123','1234567890123','ABCDEFGHIJKL'])assert.throws(()=>upiReference(bad));assert.throws(()=>manualUpiDetails({manualPaymentsEnabled:false}));
});

test('complimentary access uses exact normalized verified owner email; it never modifies paid expiry',()=>{
 const config={enabled:true,freeOwnerEmails:['  OWNER@Example.test  ',null,42]},paid={expiresAtUtc:'2020-01-01'};
 assert.equal(licenseStatus(config,paid,{},Date.now(),'owner@example.test').status,'Complimentary');assert.equal(licenseStatus(config,paid,{},Date.now(),'owner@example.test').writeAllowed,true);
 assert.equal(licenseStatus(config,paid,{},Date.now(),'notowner@example.test').writeAllowed,false);
 assert.equal(licenseStatus(config,paid,{}).complimentary,false);
 assert.equal(licenseStatus({...config,freeOwnerEmails:'owner@example.test'},paid,{},Date.now(),'owner@example.test').complimentary,false);
 assert.equal(paid.expiresAtUtc,'2020-01-01');
});
test('extra trials preserve remaining time, work after expiry, accept Firestore timestamp values and can be disabled',async()=>{
 const {extendTrialUntil}=await import('../src/licensing-policy.js');const clock=Date.parse('2026-12-20T00:00:00Z'),config={enabled:true,enforceFromUtc:'2026-12-04T00:00:00Z',existingGraceUntilUtc:'2026-12-18T00:00:00Z'},shop={createdAtUtc:'2026-11-01'};
 assert.equal(extendTrialUntil(config,{},shop,{},14,clock),'2027-01-03T00:00:00.000Z');
 const trial={trialUntilUtc:'2027-01-03T00:00:00Z'};assert.equal(extendTrialUntil(config,{},shop,trial,14,clock),'2027-01-17T00:00:00.000Z');
 assert.equal(licenseStatus(config,{},shop,clock,undefined,trial).status,'Trial');assert.equal(licenseStatus(config,{},shop,clock,undefined,{...trial,enabled:false}).writeAllowed,false);
 assert.equal(licenseStatus(config,{},shop,clock,undefined,{trialUntilUtc:{toDate:()=>new Date('2027-01-03')}}).status,'Trial');
 assert.equal(extendTrialUntil(config,{expiresAtUtc:'2027-06-01'},shop,trial,14,clock),'2027-06-15T00:00:00.000Z');
 for(const days of [0,-14,1.5,366])assert.throws(()=>extendTrialUntil(config,{},shop,{},days,clock));
});
