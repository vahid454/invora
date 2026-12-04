import {initializeOperator} from './operator-client.mjs';
// Operator CLI only. Access token arrives on stdin, never in process arguments or logs.

import {reviewManualClaim} from '../lib/licensing-manual.js';
let bytes='';for await(const chunk of process.stdin)bytes+=chunk;const input=JSON.parse(bytes);
if(input.project!=='smartplaza-12656'||!input.accessToken)throw new Error('Operator configuration is invalid.');
initializeOperator(input.project,input.accessToken);
try{const result=await reviewManualClaim(input.shopId,input.claimId,input.decision,input.verification);console.log(JSON.stringify(result));}
catch(e){console.error('Review stopped:',e instanceof Error?e.message:'Unknown error');process.exitCode=1;}
