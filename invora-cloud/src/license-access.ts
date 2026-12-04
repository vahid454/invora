import { getAuth } from "firebase-admin/auth";
import type { DocumentReference, Transaction } from "firebase-admin/firestore";
import { freeOwnerEmails } from "./licensing-policy.js";
import type { Row } from "./core.js";
const owners = new Map<string, { email: string; expires: number }>();
/** Verify the actual active shop owner, never the current staff member or editable shop contact email. */
export async function verifiedLicenseOwner(
  tx: Transaction,
  shop: DocumentReference,
  config: Row,
): Promise<string | undefined> {
  if (!freeOwnerEmails(config).size) return undefined;
  const records = await tx.get(
    shop.collection("members").where("isOwner", "==", true).limit(2),
  );
  if (records.size !== 1) return undefined;
  const owner = records.docs[0];
  if (owner.get("isActive") !== true) return undefined;
  const cached = owners.get(owner.id);
  if (cached && cached.expires > Date.now()) return cached.email;
  try {
    const account = await getAuth().getUser(owner.id);
    if (account.disabled || !account.emailVerified || !account.email)
      return undefined;
    const email = account.email.trim().toLowerCase();
    if (owners.size >= 256) owners.delete(owners.keys().next().value!);
    owners.set(owner.id, { email, expires: Date.now() + 60000 });
    return email;
  } catch (_) {
    return undefined;
  } // Fails closed; paid/grace/trial access is still evaluated independently.
}
