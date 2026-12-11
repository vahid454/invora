import { check, now, text, type Row } from "./core.js";
import type { UnitOfWork } from "./store.js";
import { requireLenDenOwner } from "./lenden-access.js";
/** A note correction changes annotations only; money and invoice snapshots stay intact. */
export async function updateLenDenNote(
  u: UnitOfWork,
  collection: "ledger" | "followups",
  id: string,
  b: Row,
): Promise<Row> {
  requireLenDenOwner(u.actor, "edit LenDen notes");
  const old = (await u.get(`${collection}/${text(id)}`))!;
  u.branch(old.branchId);
  const party = (await u.get(`parties/${old.partyId ?? old.customerId}`))!;
  check(party.type === "Customer", "Choose a customer LenDen note.");
  check(
    b.expectedRevision === Number(old.revision ?? 0),
    "This note changed. Reload it before saving.",
    409,
  );
  const note = text(b.note, 2000),
    reason = text(b.reason, 1000);
  check(note !== old.note, "Change the existing note before saving.");
  const updated = {
    ...old,
    note,
    lastNoteReason: reason,
    lastNoteEditedAtUtc: now(),
  };
  const correction = u.create("corrections", {
    kind: "LenDenNote",
    entryId: collection === "ledger" ? id : null,
    followupId: collection === "followups" ? id : null,
    partyId: party.id,
    branchId: old.branchId,
    reason,
    before: old,
    after: updated,
  });
  u.put(`${collection}/${id}`, {
    ...updated,
    lastNoteCorrectionId: correction.id,
  });
  return { id, correctionId: correction.id };
}
