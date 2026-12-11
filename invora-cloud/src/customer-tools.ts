import { check, hash, type Row } from "./core.js";
import { STATES } from "./gst.js";
import type { UnitOfWork } from "./store.js";

export function contactPhone(value: unknown): string {
  const raw = String(value ?? "")
    .trim()
    .replace(/^tel:/i, "")
    .replace(/^'/, "");
  check(/^[+\d\s().-]+$/.test(raw), "Enter a valid phone number.");
  let digits = raw.replace(/\D/g, "");
  if (digits.length === 12 && digits.startsWith("91")) digits = digits.slice(2);
  if (digits.length === 11 && digits.startsWith("0")) digits = digits.slice(1);
  check(/^\d{10,15}$/.test(digits), "Enter a valid phone number.");
  return digits;
}
const limited = (v: unknown, max: number, label: string, required = false) => {
  check(v == null || typeof v === "string", `${label} must be text.`);
  const s = String(v ?? "").trim();
  check(
    (!required || !!s) && s.length <= max,
    `${label} is required or too long.`,
  );
  return s;
};
export function billingIdentity(raw: unknown): Row {
  check(
    !!raw && typeof raw === "object" && !Array.isArray(raw),
    "Enter the billing recipient details.",
  );
  const b = raw as Row,
    businessName = limited(b.businessName, 180, "Business / GST name"),
    name = limited(b.name, 120, "Billing name") || businessName;
  check(!!name, "Enter a billing name or business name.");
  const phone = b.phone ? contactPhone(b.phone) : "",
    alternatePhone = b.alternatePhone ? contactPhone(b.alternatePhone) : "";
  const stateCode = String(b.stateCode ?? ""),
    gstin = limited(b.gstin, 15, "Billing GSTIN").toUpperCase(),
    address = limited(b.address, 1000, "Billing address");
  check(
    STATES.some((s) => s.code === stateCode),
    "Choose the billing recipient state.",
  );
  check(
    !gstin ||
      (/^\d{2}[A-Z]{5}\d{4}[A-Z][1-9A-Z]Z[0-9A-Z]$/.test(gstin) &&
        gstin.startsWith(stateCode)),
    "Billing GSTIN must have a valid format and match the recipient state.",
  );
  check(
    !gstin || (!!businessName && !!address),
    "Enter the GST business name and billing address.",
  );
  const email = limited(b.email, 200, "Billing email");
  check(
    !email || /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email),
    "Enter a valid billing email.",
  );
  return {
    name,
    businessName,
    phone,
    alternatePhone,
    address,
    stateCode,
    gstin,
    email,
  };
}
export function planContacts(
  rows: unknown,
  existing: Row[],
  stateCode: string,
): Row {
  check(
    Array.isArray(rows) && rows.length > 0 && rows.length <= 50,
    "Review 1–50 contacts per batch.",
  );
  check(
    STATES.some((s) => s.code === stateCode),
    "Choose the default customer state.",
  );
  const owners = new Map<string, Set<string>>();
  for (const p of existing)
    for (const raw of [
      p.phone,
      p.alternatePhone,
      ...(p.additionalPhones ?? []),
    ]) {
      if (!raw) continue;
      try {
        const phone = contactPhone(raw),
          ids = owners.get(phone) ?? new Set<string>();
        ids.add(p.id);
        owners.set(phone, ids);
      } catch {
        /* Legacy invalid contacts remain untouched. */
      }
    }
  const seen = new Set<string>(),
    result: Row[] = [];
  for (const [index, raw] of rows.entries()) {
    try {
      check(
        raw && typeof raw === "object" && !Array.isArray(raw),
        "Invalid contact row.",
      );
      const name = limited(raw.name, 120, "Customer name", true),
        numbers = [
          ...new Set(
            [
              raw.phone,
              raw.alternatePhone,
              ...(Array.isArray(raw.additionalPhones)
                ? raw.additionalPhones
                : []),
            ]
              .filter(Boolean)
              .map(contactPhone),
          ),
        ];
      check(
        numbers.length > 0 && numbers.length <= 10,
        "Use 1–10 valid phone numbers per contact.",
      );
      const data = {
        name,
        phone: numbers[0],
        alternatePhone: numbers[1] ?? "",
        additionalPhones: numbers.slice(2),
        stateCode,
        gstin: "",
        address: limited(raw.address, 1000, "Address"),
        email: limited(raw.email, 200, "Email"),
        notes: limited(raw.notes, 2000, "Notes"),
      };
      const matches = new Set(
        numbers.flatMap((n) => [...(owners.get(n) ?? [])]),
      );
      if (matches.size) {
        result.push({
          index,
          status: "Existing",
          message:
            matches.size > 1
              ? "Shared phone needs review; existing customers preserved."
              : "Customer already exists; details and safety flags preserved.",
          existingCustomerId: matches.size === 1 ? [...matches][0] : null,
          data,
        });
        continue;
      }
      if (numbers.some((n) => seen.has(n))) {
        result.push({
          index,
          status: "Duplicate",
          message: "Phone already appears in this import batch.",
          data,
        });
        continue;
      }
      numbers.forEach((n) => seen.add(n));
      result.push({ index, status: "Create", data });
    } catch (e) {
      result.push({
        index,
        status: "Invalid",
        message: e instanceof Error ? e.message : "Invalid contact.",
      });
    }
  }
  return {
    rows: result,
    created: result.filter((r) => r.status === "Create").length,
    skipped: result.filter((r) => ["Existing", "Duplicate"].includes(r.status))
      .length,
    invalid: result.filter((r) => r.status === "Invalid").length,
    importToken: hash({ rows, stateCode }),
  };
}
export async function contactImport(u: UnitOfWork, b: Row, preview: boolean) {
  u.allow("customers.manage");
  const settings = await u.get("config/settings"),
    state = String(b.stateCode ?? settings?.stateCode ?? "");
  const plan = planContacts(
    b.rows,
    await u.list("parties", "type", "Customer"),
    state,
  );
  if (preview) return plan;
  check(
    b.importToken === plan.importToken,
    "Contact selection changed. Review the import again.",
    409,
  );
  const records: Row[] = [];
  for (const row of plan.rows.filter((r: Row) => r.status === "Create")) {
    const person = u.create("parties", {
      ...row.data,
      type: "Customer",
      safetyStatus: "Clear",
      importSource: ["Device contacts", "CSV", "vCard"].includes(b.source)
        ? b.source
        : "Contact import",
    });
    for (const phone of [person.phone, person.alternatePhone].filter(Boolean))
      u.put(`phones/${hash(["Customer", phone])}`, { partyId: person.id });
    records.push({ id: person.id, name: person.name, phone: person.phone });
  }
  return { ...plan, created: records.length, records };
}
