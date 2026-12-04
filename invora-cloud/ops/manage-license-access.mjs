import {initializeOperator} from './operator-client.mjs';
import {getAuth} from 'firebase-admin/auth';import {getFirestore} from 'firebase-admin/firestore';
import {extendShopTrial} from '../lib/license-admin.js';
import {getLicense} from '../lib/licensing.js';
let raw='';for await(const b of process.stdin)raw+=b;const input=JSON.parse(raw);if(input.project!=='smartplaza-12656'||!input.accessToken)throw new Error('Invalid operator configuration.');
initializeOperator(input.project,input.accessToken);
try{
 const owner=await getAuth().getUserByEmail(input.email);if(owner.disabled||!owner.emailVerified)throw new Error('The owner email must be verified and active.');
 const profile=await getFirestore().doc(`profiles/${owner.uid}`).get(),shopId=profile.get('shopId');if(!shopId)throw new Error('This email has not registered an Invora shop.');
 const member=await getFirestore().doc(`shops/${shopId}/members/${owner.uid}`).get();if(!member.get('isOwner')||!member.get('isActive'))throw new Error('Choose the registered shop owner, not a staff account.');
 if(input.action==='status'){const state=await getLicense({shopId,id:owner.uid,isOwner:true},false);console.log(JSON.stringify({status:state.status,complimentary:state.complimentary,writeAllowed:state.writeAllowed,trialUntilUtc:state.trialUntilUtc}));process.exit(0);}
 console.log(JSON.stringify(await extendShopTrial(shopId,input.days,input.operator,input.requestKey,input.reason)));
}catch(e){console.error('Access update stopped:',e.message);process.exitCode=1;}
