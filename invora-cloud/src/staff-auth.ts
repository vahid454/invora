import { getAuth } from "firebase-admin/auth";
import { check, hash, now, Problem, text, type Row } from "./core.js";
import { command, context, db, read, type UnitOfWork } from "./store.js";

export function staffPhone(value: unknown, required = false): string {
  const raw = String(value ?? "").trim();
  if (!raw) {
    check(!required, "Enter the staff mobile number.");
    return "";
  }
  const digits = raw.replace(/[\s()-]/g, "");
  if (/^\d{10}$/.test(digits)) return `+91${digits}`;
  if (/^91\d{10}$/.test(digits)) return `+${digits}`;
  check(
    /^\+[1-9]\d{9,14}$/.test(digits),
    "Enter a 10-digit mobile number or an international number with +country code.",
  );
  return digits;
}
export const phoneAliasPath = (phone: string) =>
  `staffPhoneAliases/${hash([phone])}`;
export async function bindStaffPhone(
  u: UnitOfWork,
  uid: string,
  phone: string,
  previous = "",
) {
  if (!phone && !previous) return;
  const ref = db().doc(phoneAliasPath(phone || previous));
  const alias = phone ? await u.tx.get(ref) : null;
  check(
    !alias?.exists ||
      (alias.get("uid") === uid && alias.get("shopId") === u.shopId),
    "This staff phone is already assigned. Use a different number.",
    409,
  );
  if (previous && previous !== phone) {
    const old = db().doc(phoneAliasPath(previous)),
      d = await u.tx.get(old);
    if (d.exists && d.get("uid") === uid && d.get("shopId") === u.shopId)
      u.tx.delete(old);
  }
  if (phone) u.tx.set(ref, { uid, shopId: u.shopId, updatedAtUtc: now() });
}
async function throttle(value: string, ip: string, maximum = 15) {
  const ref = db().doc(`staffLoginLimits/${hash([value, ip])}`),
    clock = Date.now();
  await db().runTransaction(async (tx) => {
    const d = await tx.get(ref),
      fresh = Number(d.get("until") ?? 0) <= clock,
      count = fresh ? 0 : Number(d.get("count") ?? 0);
    check(
      count < maximum,
      "Too many sign-in attempts. Wait ten minutes or use your email.",
      429,
    );
    tx.set(ref, {
      count: count + 1,
      until: fresh ? clock + 600000 : d.get("until"),
    });
  });
}
export function strongStaffPassword(value: unknown): string {
  check(
    typeof value === "string" && value.length >= 12 && value.length <= 128,
    "Use a password of 12–128 characters.",
  );
  return value;
}
export async function verifyStaffPassword(
  uid: string,
  password: string,
  apiKey: unknown,
): Promise<void> {
  const user = await getAuth().getUser(uid);
  const key = text(apiKey, 200);
  check(/^[A-Za-z0-9_-]+$/.test(key), "Invalid Firebase configuration.");
  const host = process.env.FIREBASE_AUTH_EMULATOR_HOST;
  const root = host
    ? `http://${host}/identitytoolkit.googleapis.com`
    : "https://identitytoolkit.googleapis.com";
  const response = await fetch(
    `${root}/v1/accounts:signInWithPassword?key=${encodeURIComponent(key)}`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        email: user.email,
        password,
        returnSecureToken: true,
      }),
      signal: AbortSignal.timeout(15000),
    },
  );
  const result = (await response.json()) as Row;
  if (
    response.status === 429 ||
    result.error?.message === "TOO_MANY_ATTEMPTS_TRY_LATER"
  )
    throw new Problem(
      429,
      "Too many sign-in attempts. Please wait and try again.",
    );
  check(
    response.ok && result.localId === uid && result.idToken,
    "Email / phone or password is incorrect.",
    401,
  );
  const token = await getAuth().verifyIdToken(result.idToken);
  check(
    token.uid === uid && !user.disabled,
    "Email / phone or password is incorrect.",
    401,
  );
}
/** No email enumeration: a private alias is resolved only after its password succeeds. */
export async function phonePasswordLogin(body: Row, ip: string): Promise<Row> {
  const phone = staffPhone(body.phone, true);
  await throttle("phone-signin", ip, 60);
  await throttle(phone, ip);
  const alias = await db().doc(phoneAliasPath(phone)).get();
  check(alias.exists, "Email / phone or password is incorrect.", 401);
  try {
    const actor = await context(alias.get("uid"));
    check(
      actor.shopId === alias.get("shopId") &&
        actor.phone === phone &&
        !actor.isOwner,
      "Email / phone or password is incorrect.",
      401,
    );
    check(
      typeof body.password === "string" &&
        body.password.length > 0 &&
        body.password.length <= 128,
      "Email / phone or password is incorrect.",
      401,
    );
    await verifyStaffPassword(actor.id, body.password, body.apiKey);
    const user = await getAuth().getUser(actor.id);
    return { email: user.email };
  } catch (e) {
    if (e instanceof Problem && e.status === 429) throw e;
    throw new Problem(401, "Email / phone or password is incorrect.");
  }
}
export async function changeStaffPassword(actor: Row, body: Row): Promise<Row> {
  check(!actor.isOwner, "Use the owner password-change flow.");
  const next = strongStaffPassword(body.newPassword);
  check(
    next !== body.currentPassword,
    "Choose a new password different from the temporary/current password.",
  );
  await throttle(actor.id, "password-change");
  check(
    typeof body.currentPassword === "string" &&
      body.currentPassword.length > 0 &&
      body.currentPassword.length <= 128,
    "Enter your current password.",
  );
  try {
    await verifyStaffPassword(actor.id, body.currentPassword, body.apiKey);
  } catch (e) {
    if (e instanceof Problem && e.status === 401)
      throw new Problem(400, "Current password is incorrect.");
    throw e;
  }
  const before = await db().runTransaction(async (tx) => {
    const ref = db().doc(`shops/${actor.shopId}/members/${actor.id}`),
      d = await tx.get(ref);
    check(
      d.get("isActive") && !d.get("isOwner"),
      "Staff access changed. Sign in again.",
      403,
    );
    check(
      Math.max(
        Number(d.get("passwordResetLeaseUntil") ?? 0),
        Number(d.get("passwordChangeLeaseUntil") ?? 0),
      ) < Date.now(),
      "A password update is in progress. Wait and try again.",
      409,
    );
    tx.update(ref, { passwordChangeLeaseUntil: Date.now() + 120000 });
    return d.data()!;
  });
  await getAuth().updateUser(actor.id, { password: next });
  await getAuth().revokeRefreshTokens(actor.id);
  await db().runTransaction(async (tx) => {
    const member = db().doc(`shops/${actor.shopId}/members/${actor.id}`),
      shop = db().doc(`shops/${actor.shopId}`);
    const [d, shopRow] = await tx.getAll(member, shop);
    check(
      d.get("isActive") && !d.get("isOwner"),
      "Staff access changed. Sign in again.",
      403,
    );
    check(
      (d.get("passwordResetRequestId") ?? null) ===
        (before.passwordResetRequestId ?? null),
      "A newer password reset is pending. Ask the owner.",
      409,
    );
    const revision = Number(shopRow.get("revision") ?? 0) + 1,
      at = now(),
      audit = db().collection(`shops/${actor.shopId}/audit`).doc();
    tx.update(member, {
      requiresPasswordChange: false,
      passwordChangedAtUtc: at,
      passwordChangeLeaseUntil: 0,
      revision,
    });
    tx.update(shop, { revision, updatedAtUtc: at });
    tx.create(audit, {
      action: "staff-password-changed",
      resourceId: actor.id,
      actorId: actor.id,
      createdAtUtc: at,
      revision,
    });
    tx.create(
      shop.collection("outbox").doc(String(revision).padStart(16, "0")),
      {
        revision,
        createdAtUtc: at,
        paths: [`members/${actor.id}`, `audit/${audit.id}`],
        status: "pending",
      },
    );
  });
  return { changed: true };
}
/** Auth secrets are used in memory only; the journal stores operation state, never passwords. */
export async function resetStaffPassword(
  actor: Row,
  uid: string,
  body: Row,
  key: string,
): Promise<Row> {
  await read(actor, async (u) => {
    u.allow("users.manage");
    check(u.actor.isOwner, "Only the owner may reset staff passwords.", 403);
  });
  const password = strongStaffPassword(body.password);
  check(
    typeof key === "string" && /^[A-Za-z0-9_-]{8,140}$/.test(key),
    "A stable request key is required.",
  );
  const operationId = hash([actor.id, key, uid]);
  await command(actor, key, `/users/${uid}/password`, { uid }, async (u) => {
    u.allow("users.manage");
    check(u.actor.isOwner, "Only the owner may reset staff passwords.", 403);
    const target = (await u.get(`members/${uid}`))!;
    check(
      !target.isOwner && target.isActive,
      "Choose an active staff account.",
      403,
    );
    check(
      Math.max(
        Number(target.passwordResetLeaseUntil ?? 0),
        Number(target.passwordChangeLeaseUntil ?? 0),
      ) < Date.now(),
      "A password update is in progress. Wait before resetting again.",
      409,
    );
    const profile = await u.tx.get(db().doc(`profiles/${uid}`));
    check(
      profile.get("shopId") === u.shopId,
      "Staff belongs to another shop.",
      403,
    );
    u.put(`members/${uid}`, {
      ...target,
      requiresPasswordChange: true,
      passwordResetRequestId: operationId,
      passwordResetLeaseUntil: Date.now() + 120000,
    });
    u.create(
      "credentialOperations",
      { uid, kind: "PasswordReset", status: "Pending" },
      operationId,
    );
    return { id: uid, operationId };
  });
  const ref = db().doc(
    `shops/${actor.shopId}/credentialOperations/${operationId}`,
  );
  const completed = await db().runTransaction(async (tx) => {
    const member = await tx.get(
        db().doc(`shops/${actor.shopId}/members/${uid}`),
      ),
      op = await tx.get(ref);
    if (op.get("status") === "Completed") return true;
    check(
      member.get("passwordResetRequestId") === operationId,
      "A newer reset exists. Refresh staff details.",
      409,
    );
    check(
      Number(op.get("leaseUntil") ?? 0) < Date.now(),
      "This password reset is in progress. Wait before retrying.",
      409,
    );
    tx.update(ref, { leaseUntil: Date.now() + 120000 });
    return false;
  });
  if (completed) return { id: uid, requiresPasswordChange: true };
  await getAuth().updateUser(uid, { password });
  await getAuth().revokeRefreshTokens(uid);
  await command(
    actor,
    `${key}-finish`,
    `/users/${uid}/password-complete`,
    { operationId },
    async (u) => {
      check(u.actor.isOwner, "Only the owner may finish the reset.", 403);
      const member = (await u.get(`members/${uid}`))!;
      check(
        member.passwordResetRequestId === operationId,
        "A newer password reset exists.",
        409,
      );
      const op = (await u.get(`credentialOperations/${operationId}`))!;
      u.put(`credentialOperations/${operationId}`, {
        ...op,
        status: "Completed",
        completedAtUtc: now(),
      });
      u.put(`members/${uid}`, { ...member, passwordResetLeaseUntil: 0 });
      return { id: uid };
    },
  );
  return { id: uid, requiresPasswordChange: true };
}
