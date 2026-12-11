import { ledgerWorkbookGrids } from "./workbook-ledger.js";
import { businessGrids, shopMetrics } from "./workbook-business.js";
import { decimal, money, type Row } from "./core.js";
import { ledgerAccounts } from "./ledger-query.js";
export const COLLECTION_HEADERS = [
  "Original date",
  "Customer",
  "Phone",
  "Alternate phone",
  "Supporting contact",
  "Address",
  "Original amount INR",
  "Remaining INR",
  "Reference",
  "Notes",
  "Branch",
  "Promise date",
  "Next contact date",
  "Last outcome",
];
export function readableWorkbook(snap: Row, ownerEmail: string) {
  const c = snap.collections ?? {},
    parties: Row[] = c.parties ?? [],
    accounts: Row[] = c.accounts ?? [],
    ledger: Row[] = c.ledger ?? [];
  const business = (c.config ?? []).find((r: Row) => r.id === "business") ?? {};
  const rows = ledgerAccounts(accounts, parties, ledger, c.followups ?? [], {
    filter: "owed",
  });
  const allowed = rows.filter(
    (r) =>
      (!r.safetyStatus || r.safetyStatus === "Clear") &&
      /^\d{10,15}$/.test(String(r.phone ?? "").replace(/\D/g, "")),
  );
  const collectionRows = allowed
    .flatMap((r) =>
      r.origins.map((o: Row) => [
        o.businessDate,
        r.name,
        String(r.phone ?? ""),
        String(r.alternatePhone ?? ""),
        [r.companionName, r.companionPhone].filter(Boolean).join(" · "),
        r.address ?? "",
        Number(o.originalAmount ?? o.sourceOriginalAmount ?? o.debit),
        Number(o.remaining),
        o.sourceReference ?? o.sourceId ?? o.kind,
        [o.note, r.latestNote].filter(Boolean).join(" · "),
        (c.branches ?? []).find((b: Row) => b.id === r.branchId)?.name ??
          r.branchId,
        r.promiseDate ?? "",
        r.nextContactDate ?? "",
        r.lastOutcome ?? "",
      ]),
    )
    .sort(
      (a: any[], b: any[]) =>
        String(a[0]).localeCompare(String(b[0])) ||
        String(a[1]).localeCompare(String(b[1])),
    );
  const receivables = rows
    .flatMap((r) =>
      r.origins.map((o: Row) => {
        const original = money(
            o.originalAmount ?? o.sourceOriginalAmount ?? o.debit,
          ),
          remaining = money(o.remaining);
        const notes = [
          ...new Set([o.note, r.latestNote, r.notes].filter(Boolean)),
        ].join(" · ");
        return [
          o.businessDate,
          r.name,
          String(r.phone ?? ""),
          String(r.alternatePhone ?? ""),
          [r.companionName, r.companionPhone].filter(Boolean).join(" · "),
          r.address ?? "",
          Number(decimal(original)),
          Number(decimal(original - remaining)),
          Number(o.remaining),
          o.sourceReference ?? o.sourceId ?? o.kind ?? "",
          notes,
          (c.branches ?? []).find((b: Row) => b.id === r.branchId)?.name ??
            r.branchId,
          r.safetyStatus ?? "Clear",
          r.promiseDate ?? "",
          r.nextContactDate ?? "",
          r.lastOutcome ?? "",
          r.id,
          o.id ?? "",
          [
            r.name,
            r.phone,
            r.alternatePhone,
            r.companionName,
            r.companionPhone,
            r.address,
            r.sourceCustomerId,
            r.notes,
            notes,
            o.sourceReference,
            o.sourceId,
            o.id,
            r.id,
          ]
            .filter(Boolean)
            .join(" ")
            .normalize("NFKC")
            .toLowerCase(),
          [r.phone, r.alternatePhone, r.companionPhone]
            .filter(Boolean)
            .map((v) =>
              String(v)
                .replace(/\D/g, "")
                .replace(/^91(?=\d{10}$)/, ""),
            )
            .join(" "),
        ];
      }),
    )
    .sort(
      (a: any[], b: any[]) =>
        String(a[0]).localeCompare(String(b[0])) ||
        String(a[1]).localeCompare(String(b[1])),
    );
  const total = (list: Row[], key: string) =>
    decimal(list.reduce((n, r) => n + money(r[key], true), 0));
  return {
    Overview: [
      ["Shop information", "Value"],
      ["Shop name", business.tradeName ?? snap.shop?.name ?? "Invora shop"],
      ["Shop Gmail", ownerEmail],
      ["Shop ID", snap.shopId],
      ["Current revision", snap.revision],
      ["Generated UTC", snap.exportedAtUtc],
      ["Customers", parties.filter((p) => p.type === "Customer").length],
      ["Customer Lena hai INR", Number(total(rows, "lenaHai"))],
      [
        "Customer Dena hai INR",
        Number(
          decimal(
            accounts
              .filter(
                (a) =>
                  money(a.netBalance, true) < 0 &&
                  parties.some(
                    (p) => p.id === a.partyId && p.type === "Customer",
                  ),
              )
              .reduce((n, a) => n - money(a.netBalance, true), 0),
          ),
        ),
      ],
      ["Eligible collection amount INR", Number(total(allowed, "lenaHai"))],
      ["Accounts excluded from calling", rows.length - allowed.length],
      ["Collection rows", collectionRows.length],
      [
        "Sync direction",
        "Firestore → workbook reporting mirror. Sheet edits do not post transactions.",
      ],
      [
        "Collection policy",
        "Flagged customers are excluded from Collections. Full records remain in LenDen and Balances.",
      ],
      ["Data owner", "Shop data stays linked to this verified shop and Gmail."],
      ...shopMetrics(snap),
    ],
    Collections: [COLLECTION_HEADERS, ...collectionRows],
    Receivables: [
      [
        "Original date",
        "Customer",
        "Phone",
        "Alternate phone",
        "Supporting contact",
        "Address",
        "Original amount INR",
        "Received / applied INR",
        "Remaining INR",
        "Reference",
        "Notes",
        "Branch",
        "Safety status",
        "Promise date",
        "Next contact date",
        "Last outcome",
        "Customer ID",
        "Entry ID",
        "Search text",
        "Phone digits",
      ],
      ...receivables,
    ],
    ...businessGrids(snap),
    ...ledgerWorkbookGrids(snap),
  };
}
