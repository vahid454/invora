import {check, date, decimal, hash, money, Problem, text, type Row} from './core.js';
import {command, type UnitOfWork} from './store.js';
import {canCollectLenDen} from './lenden-access.js';

export class CollectionAccessDenied extends Problem {
  constructor(readonly attempt: Row) {
    super(403, 'Your role does not allow collecting existing LenDen dues. Ask the owner to collect.');
  }
}

/** Called only with a server-resolved customer and validated money/branch. */
export function requireCollectionAccess(u: UnitOfWork, customer: Row, attempt: Row) {
  if (u.actor.isOwner || (attempt.operation === 'Receipt' && canCollectLenDen(u.actor))) return;
  throw new CollectionAccessDenied({...attempt, customerId: customer.id});
}

export async function createCollectionReview(u: UnitOfWork, b: Row, source: 'Staff request' | 'Blocked API') {
  u.allow('payments.create');
  check(!u.actor.isOwner, 'The owner can collect directly.');
  const branchId = u.branch(b.branchId);
  const customer = (await u.get(`parties/${text(b.customerId)}`))!;
  check(customer.type === 'Customer', 'Choose a customer.');
  const amount = money(b.amount);
  check(amount > 0, 'Enter an amount greater than zero.');
  const note = b.note ? text(b.note, 500) : '';
  const row = u.create('approvals', {
    kind: 'CollectionAttempt', status: 'Pending', branchId,
    requesterId: u.actor.id, requesterName: u.actor.displayName ?? 'Staff',
    customerId: customer.id, customerName: customer.name,
    amount: decimal(amount), businessDate: date(b.businessDate),
    reason: note || 'Staff tried to receive existing LenDen dues.',
    attemptSource: source, moneyPosted: false,
    operation: source === 'Blocked API' && b.operation === 'PayoutReversal' ? 'Payout reversal' : 'Receive money',
  });
  return {id: row.id, status: 'Pending', moneyPosted: false};
}

/** Separate transaction: the denied financial transaction must remain rolled back. */
export async function recordBlockedCollection(actor: Row, denied: CollectionAccessDenied, requestKey: unknown) {
  const key = `collection-${hash([actor.id, requestKey, denied.attempt])}`;
  return command(actor, key, '/collection-attempts/blocked', denied.attempt,
    u => createCollectionReview(u, denied.attempt, 'Blocked API'));
}
