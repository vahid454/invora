import {test,after} from 'node:test';import assert from 'node:assert/strict';import {initializeApp,deleteApp} from 'firebase-admin/app';import {randomUUID} from 'node:crypto';
import {db,provision,context,command,read} from '../../src/store.js';import {getRoute,postRoute} from '../../src/retail.js';import {createLicenseOrder,settleLicensePayment,getLicense,type LicenseGateway} from '../../src/licensing.js';import {snapshot} from '../../src/sync.js';import {restoreToEmulator} from '../../src/recovery.js';
assert(process.env.FIRESTORE_EMULATOR_HOST&&process.env.FIREBASE_AUTH_EMULATOR_HOST,'Use isolated emulators.');
// Separate project keeps global platform configuration out of other test-file fixtures.
const app=initializeApp({projectId:'demo-invora-licensing'});after(()=>deleteApp(app));
const config={paymentsReady:true,enabled:true,mode:'live',keyId:'rzp_live_FAKE_TEST_ONLY'};
class FakeGateway implements LicenseGateway {
 orders=new Map<string,any>();payments=new Map<string,any>();creates=0;
 async createOrder(body:any){this.creates++;const r={...body,id:`order_${this.creates}`,status:'created'};this.orders.set(r.id,r);return r;}
 async order(id:string){return this.orders.get(id);}
 async payment(id:string){return this.payments.get(id);}
 async orderPayments(id:string){return [...this.payments.values()].filter(p=>p.order_id===id);}
 capture(orderId:string,paymentId='pay_TEST'){const o=this.orders.get(orderId);o.status='paid';const p={id:paymentId,order_id:orderId,amount:49900,currency:'INR',status:'captured',captured:true,created_at:Math.floor(Date.now()/1000),method:'upi'};this.payments.set(p.id,p);return p;}
}
async function fixture(){const uid=randomUUID();await provision(uid,`${uid}@example.test`,{name:'Owner',shopName:'Test license shop'});return context(uid);}
test('payment confirmation is idempotent under concurrent callbacks and never writes to customer money',async()=>{
 const actor=await fixture(),gateway=new FakeGateway(),key=randomUUID();
 const a=await createLicenseOrder(actor,key,gateway,config),b=await createLicenseOrder(actor,key,gateway,config);assert.equal(a.orderId,b.orderId);assert.equal(gateway.creates,1);
 const payment=gateway.capture(a.orderId);await Promise.all([settleLicensePayment(gateway,payment.id,a.orderId,config),settleLicensePayment(gateway,payment.id,a.orderId,config)]);
 let license=(await db().doc(`shops/${actor.shopId}/subscriptions/current`).get()).data()!;assert.equal(license.paidYears,1);
 assert.equal((await db().collection(`shops/${actor.shopId}/licensePayments`).get()).size,1);assert.equal((await db().collection(`shops/${actor.shopId}/payments`).get()).size,0);
 const expires=license.expiresAtUtc;await settleLicensePayment(gateway,payment.id,a.orderId,config);assert.equal((await db().doc(`shops/${actor.shopId}/subscriptions/current`).get()).get('expiresAtUtc'),expires);
 const second=await createLicenseOrder(actor,randomUUID(),gateway,config);const p2=gateway.capture(second.orderId,'pay_SECOND');await settleLicensePayment(gateway,p2.id,second.orderId,config);
 license=(await db().doc(`shops/${actor.shopId}/subscriptions/current`).get()).data()!;assert.equal(license.paidYears,2);assert(license.expiresAtUtc>expires);
 p2.status='refunded';(p2 as any).amount_refunded=49900;await settleLicensePayment(gateway,p2.id,second.orderId,config);assert.equal((await db().doc(`shops/${actor.shopId}/subscriptions/current`).get()).get('paidYears'),1);
 const snap=await snapshot(actor.shopId);assert.equal(snap.collections.licensePayments.length,2);const target=`drill-${randomUUID()}`;await restoreToEmulator(snap,target);assert.equal((await db().doc(`shops/${target}/subscriptions/current`).get()).get('paidYears'),1);
});
test('test-mode payments never activate production license and staff cannot buy or forge entitlements',async()=>{
 const actor=await fixture(),gateway=new FakeGateway(),c={...config,enabled:false,mode:'test',keyId:'rzp_test_FAKE_TEST_ONLY'};
 const a=await createLicenseOrder(actor,randomUUID(),gateway,c),p=gateway.capture(a.orderId);await settleLicensePayment(gateway,p.id,a.orderId,c);assert.equal((await db().doc(`shops/${actor.shopId}/subscriptions/current`).get()).exists,false);
 await assert.rejects(()=>createLicenseOrder({...actor,isOwner:false},randomUUID(),gateway,c),/owner/);
 await assert.rejects(()=>command(actor,randomUUID(),'/subscriptions/current',{expiresAtUtc:'2099-01-01'},u=>postRoute(u,'/subscriptions/current',{expiresAtUtc:'2099-01-01'})),/not found|Unsupported|supported/i);
 const other=await fixture();const foreign=await getLicense(other);assert.equal(foreign.history.length,0);
});
test('expired license blocks financial and stock writes but retains reads, exports and idempotent receipt replay',async()=>{
 const actor=await fixture(),key=randomUUID(),body={name:'Preserved Customer',phone:'9876543210',stateCode:'23'};
 const id=await command(actor,key,'/customers',body,u=>postRoute(u,'/customers',body));
 await db().doc('platformBilling/config').set({...config});await db().doc(`shops/${actor.shopId}/subscriptions/current`).set({expiresAtUtc:'2020-01-01'});
 await assert.rejects(()=>command(actor,randomUUID(),'/lenden/entries',{branchId:'main',customerId:id,amount:'100',direction:'Out',businessDate:'2026-12-03'},u=>postRoute(u,'/lenden/entries',{})),/license/);
 await assert.rejects(()=>command(actor,randomUUID(),'/products/with-stock',{},u=>postRoute(u,'/products/with-stock',{})),/license/);
 assert.equal(await command(actor,key,'/customers',body,u=>postRoute(u,'/customers',body)),id);
 const data=await read(actor,u=>getRoute(u,'/customers',{}));assert.equal(data.items[0].name,'Preserved Customer');
 await db().doc('platformBilling/config').delete();
});

test('QR claims await verification, reject cross-shop reuse and preserve approval/refund history',async()=>{
 const {submitManualClaim,reviewManualClaim,manualPaymentQr}=await import('../../src/licensing-manual.js');
 const actor=await fixture(),other=await fixture(),c={manualPaymentsEnabled:true,manualUpiId:'8109300454@ybl',manualPayeeName:'Vahid Kha Mansuri'};
 const qr=await manualPaymentQr(actor,c);assert(qr.qrBase64.startsWith('iVBOR'));assert.match(qr.upiUri,/499/);
 const key=randomUUID(),claim=await submitManualClaim(actor,key,{reference:'123456789012',amount:'1',status:'Approved'},c);
 assert.equal(claim.status,'Pending');assert.equal(claim.amount,49900);assert.equal((await db().doc(`shops/${actor.shopId}/subscriptions/current`).get()).exists,false);
 assert.equal((await submitManualClaim(actor,key,{reference:'123456789012'},c)).id,claim.id);
 await assert.rejects(()=>submitManualClaim(other,randomUUID(),{reference:'123456789012'},c),/already/);
 await assert.rejects(()=>submitManualClaim(actor,randomUUID(),{reference:'123456789013'},c),/previous/);
 await assert.rejects(()=>manualPaymentQr(actor,c),/awaiting/);
 await assert.rejects(()=>submitManualClaim({...actor,isOwner:false},randomUUID(),{reference:'123456789014'},c),/owner/);
 const v={operator:'test operator',reason:'Bank receipt checked',confirmedReceived:true,reference:'123456789012',amount:49900};
 await assert.rejects(()=>reviewManualClaim(actor.shopId,claim.id,'Approve',{...v,amount:100}),/exactly/);
 await assert.rejects(()=>reviewManualClaim(actor.shopId,claim.id,'Approve',{...v,reference:'123456789013'}),/match/);
 await Promise.all([reviewManualClaim(actor.shopId,claim.id,'Approve',v),reviewManualClaim(actor.shopId,claim.id,'Approve',v)]);
 assert.equal((await db().doc(`shops/${actor.shopId}/subscriptions/current`).get()).get('paidYears'),1);
 assert.equal((await db().collection(`shops/${actor.shopId}/payments`).get()).size,0);assert.equal((await db().collection(`shops/${actor.shopId}/licenseAudit`).get()).size,1);
 await reviewManualClaim(actor.shopId,claim.id,'Refunded',{operator:'test operator',reason:'Refund checked',confirmedRefunded:true,refundReference:'BANKREF123'});
 assert.equal((await db().doc(`shops/${actor.shopId}/subscriptions/current`).get()).get('paidYears'),0);
 await assert.rejects(()=>reviewManualClaim(actor.shopId,claim.id,'Approve',v),/refunded/);
 const snap=await snapshot(actor.shopId);assert.equal(snap.collections.manualLicenseRequests[0].status,'Refunded');
});

test('only the verified shop owner email grants complimentary access; staff emails and forged contacts cannot bypass expiry',async()=>{
 const {getAuth}=await import('firebase-admin/auth');
 const actor=await fixture(),email=`free-${randomUUID()}@example.test`;await getAuth().createUser({uid:actor.id,email,emailVerified:true});
 await db().doc('platformBilling/config').set({...config,freeOwnerEmails:[email.toUpperCase()]});
 assert.equal((await getLicense(actor)).status,'Complimentary');
 await command(actor,randomUUID(),'/customers',{name:'Free customer',phone:'9876500222',stateCode:'23'},u=>postRoute(u,'/customers',{name:'Free customer',phone:'9876500222',stateCode:'23'}));
 const {manualPaymentQr}=await import('../../src/licensing-manual.js');await assert.rejects(()=>manualPaymentQr(actor,{...config,freeOwnerEmails:[email]}),/complimentary/);
 const staffUid=randomUUID();await getAuth().createUser({uid:staffUid,email:`staff-${randomUUID()}@example.test`,emailVerified:true});await db().doc(`profiles/${staffUid}`).set({shopId:actor.shopId});await db().doc(`shops/${actor.shopId}/members/${staffUid}`).set({isOwner:false,isActive:true,permissions:['customers.view','customers.manage'],branchIds:['main'],email:'forged@example.test'});
 const staff=await context(staffUid);assert.equal((await getLicense(staff)).status,'Complimentary');
 await db().doc('platformBilling/config').update({freeOwnerEmails:[]});assert.equal((await getLicense(actor)).writeAllowed,false);
 await db().doc('platformBilling/config').update({freeOwnerEmails:[(await getAuth().getUser(staffUid)).email]});assert.equal((await getLicense(staff)).complimentary,false);
 const unverified=await fixture(),unverifiedEmail=`not-verified-${randomUUID()}@example.test`;await getAuth().createUser({uid:unverified.id,email:unverifiedEmail,emailVerified:false});await db().doc('platformBilling/config').update({freeOwnerEmails:[unverifiedEmail]});assert.equal((await getLicense(unverified)).complimentary,false);
 await db().doc('platformBilling/config').delete();
});
test('operator can add 14 days idempotently without changing paid expiry and trial access remains tenant scoped',async()=>{
 const {extendShopTrial}=await import('../../src/license-admin.js');const actor=await fixture(),other=await fixture(),key=randomUUID();await db().doc('platformBilling/config').set({...config});
 const paid='2020-01-01T00:00:00Z';await db().doc(`shops/${actor.shopId}/subscriptions/current`).set({expiresAtUtc:paid});
 const [a,b]=await Promise.all([extendShopTrial(actor.shopId,14,'test operator',key,'Approved extra trial'),extendShopTrial(actor.shopId,14,'test operator',key,'Approved extra trial')]);assert.equal(a.trialUntilUtc,b.trialUntilUtc);
 assert.equal((await getLicense(actor)).status,'Trial');assert.equal((await getLicense(other)).writeAllowed,false);
 await command(actor,randomUUID(),'/customers',{name:'Trial customer',phone:'9876500333',stateCode:'23'},u=>postRoute(u,'/customers',{name:'Trial customer',phone:'9876500333',stateCode:'23'}));
 assert.equal((await db().doc(`shops/${actor.shopId}/subscriptions/current`).get()).get('expiresAtUtc'),paid);
 const next=await extendShopTrial(actor.shopId,14,'test operator',randomUUID(),'Second extension');assert.equal(Date.parse(next.trialUntilUtc)-Date.parse(a.trialUntilUtc),14*86400000);
 await assert.rejects(()=>extendShopTrial(actor.shopId,15,'test operator',key,'Approved extra trial'),/request key/);
 await db().doc(`shops/${actor.shopId}/subscriptions/trial`).update({enabled:false});assert.equal((await getLicense(actor)).writeAllowed,false);
 const snap=await snapshot(actor.shopId);assert.equal(snap.collections.subscriptions.find((r:any)=>r.id==='trial').enabled,false);
 await db().doc('platformBilling/config').delete();
});
