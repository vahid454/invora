import { initializeApp } from "firebase-admin/app";
import { setGlobalOptions } from "firebase-functions/v2";
import { onRequest } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { onDocumentCreated } from "firebase-functions/v2/firestore";
import { app } from "./http.js";

initializeApp();
setGlobalOptions({
  serviceAccount: "invora-runtime@smartplaza-12656.iam.gserviceaccount.com",
});
export const retail = onRequest(
  {
    region: "asia-south1",
    minInstances: 0,
    maxInstances: 2,
    concurrency: 20,
    timeoutSeconds: 60,
    memory: "512MiB",
    invoker: "public",
  },
  app,
);
export const mirror = onDocumentCreated(
  {
    document: "shops/{shopId}/outbox/{eventId}",
    region: "asia-south1",
    retry: false,
    maxInstances: 2,
    timeoutSeconds: 540,
    memory: "512MiB",
  },
  async (event) => {
    const {mirrorShop} = await import("./sync.js");
    await mirrorShop(event.params.shopId);
  },
);
export const retryMirrors = onSchedule(
  {
    schedule: "every 5 minutes",
    timeZone: "Asia/Kolkata",
    region: "asia-south1",
    maxInstances: 1,
  },
  async () => { const {mirrorAll} = await import("./sync.js"); await mirrorAll(); },
);
export const nightlyBackup = onSchedule(
  {
    schedule: "0 21 * * *",
    timeZone: "Asia/Kolkata",
    region: "asia-south1",
    maxInstances: 1,
    timeoutSeconds: 540,
    memory: "512MiB",
    secrets: [
      "INVORA_BACKUP_KEY",
      "INVORA_B2_ACCESS_KEY",
      "INVORA_B2_SECRET_KEY",
    ],
  },
  async () => { const {backupAll} = await import("./sync.js"); await backupAll(); },
);
