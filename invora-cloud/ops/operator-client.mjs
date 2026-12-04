import {initializeApp,applicationDefault} from 'firebase-admin/app';
import {getFirestore} from 'firebase-admin/firestore';
import {OAuth2Client} from 'google-auth-library';
/** Reuse the operator's existing short-lived CLI OAuth token. No service-account key or token file is created. */
export function initializeOperator(project,accessToken){
 if(project!=='smartplaza-12656'||!accessToken)throw new Error('Invalid operator configuration.');
 const credential=applicationDefault();
 credential.getAccessToken=async()=>({access_token:accessToken,expires_in:3000});
 const app=initializeApp({projectId:project,credential});
 const authClient=new OAuth2Client();authClient.setCredentials({access_token:accessToken,expiry_date:Date.now()+3000000});
 // Firestore accepts a Google-auth client via its settings; Auth uses the credential above.
 getFirestore(app).settings({authClient});return app;
}
