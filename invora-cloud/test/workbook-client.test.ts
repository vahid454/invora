import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';
const source=readFileSync(new URL('../../invora-app/web/workbook-connect.js',import.meta.url),'utf8');
const options={clientId:'public-client',ownerEmail:'shop@example.test',provisionId:'nonce',shopId:'shop-a',requestId:'request-a',workbookName:'ABCShop_Shop',runtimeEmail:'reporting@example.test'};
async function connect({email='shop@example.test',files=[] as any[],acl=[] as any[]}={}) {
 const calls:any[]=[];
 const sandbox:any={URLSearchParams,JSON,Promise,Error};sandbox.window=sandbox;
 sandbox.google={accounts:{oauth2:{initTokenClient:(config:any)=>({requestAccessToken:()=>config.callback({access_token:'ephemeral-test-token'})})}}};
 sandbox.fetch=async(url:string,init:any={})=>{
  calls.push({url,init});
  const data=url.includes('/userinfo')?{email,email_verified:true}:url.includes('/permissions')?{permissions:acl}:init.method==='POST'?{id:'new-workbook',name:options.workbookName}:{files};
  return {ok:true,status:200,json:async()=>data};
 };
 vm.runInNewContext(source,sandbox);
 try {return {value:JSON.parse(await sandbox.invoraConnectWorkbook(JSON.stringify(options))),calls};} catch(error){return {error,calls};}
}
test('Google account mismatch creates no file or sharing grant',async()=>{
 const r=await connect({email:'other@example.test'});assert.match(String(r.error),/Select the Google account/);assert.equal(r.calls.length,1);
});
test('setup creates a named tenant-marked workbook and grants only its reporting account',async()=>{
 const r=await connect();assert(!r.error);assert.deepEqual(r.value,{spreadsheetId:'new-workbook',requestId:'request-a'});
 const create=r.calls.find(c=>c.url.includes('files?fields=id,name'));
 assert.deepEqual(JSON.parse(create.init.body),{name:'ABCShop_Shop',mimeType:'application/vnd.google-apps.spreadsheet',properties:{invoraShopId:'shop-a',invoraProvisionId:'nonce'}});
 const grant=r.calls.find(c=>c.url.includes('sendNotificationEmail=false'));
 assert.deepEqual(JSON.parse(grant.init.body),{type:'user',role:'writer',emailAddress:'reporting@example.test'});
 assert(!JSON.stringify(r.value).includes('ephemeral-test-token'));
});
test('retry reuses the same owner file and existing writer grant without duplicates',async()=>{
 const file={id:'existing-workbook',properties:{invoraShopId:'shop-a'},owners:[{emailAddress:'shop@example.test'}]};
 const r=await connect({files:[file],acl:[{type:'user',emailAddress:'reporting@example.test',role:'writer'}]});
 assert(!r.error);assert.equal(r.value.spreadsheetId,'existing-workbook');assert(!r.calls.some(c=>c.init.method==='POST'));
 const duplicate=await connect({files:[file,{...file,id:'other-file'}]});assert.match(String(duplicate.error),/More than one/);assert(!duplicate.calls.some(c=>c.init.method==='POST'));
});
