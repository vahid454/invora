import {check, text, type Row} from './core.js';

export const CUSTOMER_CONTACT_STATUSES = ['Clear','DoNotContact','Blocked','Defaulter','Fraud'] as const;

/** A contact preference does not by itself prohibit an in-person sale. */
export function customerDealingsAllowed(party: Row): boolean {
  return !party.safetyStatus || ['Clear','DoNotContact'].includes(party.safetyStatus);
}

export function customerStatusChange(old: Row, body: Row, actorId: string, clock: string): Row {
  const status = body.status ?? body.safetyStatus;
  const normalized = status === 'Blacklist' ? 'Blocked' : status;
  check(CUSTOMER_CONTACT_STATUSES.includes(normalized), 'Choose a valid internal contact status.');
  check(body.expectedStatus === undefined || body.expectedStatus === (old.safetyStatus ?? 'Clear'), 'Contact status changed. Reload the current status before saving.', 409);
  const reason = text(body.reason ?? body.note, 500);
  return {...old,safetyStatus:normalized,safetyNote:reason,safetyUpdatedAtUtc:clock,safetyUpdatedById:actorId};
}
