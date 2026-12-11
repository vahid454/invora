> Active shop update — 08/12/2026: the reference register has been reconciled into the verified `vahidmansuri702@gmail.com` shop and its separately assigned private workbook. The old 022 workbook now mirrors the cleared shop. The source register is unchanged. See [the guarded account migration](owner-account-migration.md).

# Full-shop Google workbook

Firestore remains authoritative. The linked, private shop workbook is a one-way reporting copy. The original Smart Plaza register is not modified or imported by this generator.

The workbook opens on Dashboard, then LenDen Lookup, Recovery Print, Collections, Customer Directory, Stock Register, Sales Register, Purchase Register, Money Register and Operations. Detailed source tabs are retained and hidden to reduce clutter. Dashboard lists those source tabs; Google Sheets View → Hidden sheets makes them available. Hidden tabs are not an access-control boundary. The workbook contains the shop's business records, so share it only with people authorized to read the entire shop.

Dashboard separates current customer/finance balances and current stock from lifetime transaction totals. Cash/UPI/card figures are net money movements, including outflows/expenses, not a bank balance or just sales receipts. Source line items, returns, audit history, transfers, catalog/configuration and repair details remain in detailed reporting tabs. Credentials and encryption keys are not exported.

## LenDen lookup

Edit only the highlighted controls on LenDen Lookup:

- B4: name, primary/alternate/supporting phone, notes, customer or entry/reference ID. Words match literally, case-insensitively; all words must match. Numeric phone pastes strip formatting and an Indian +91 prefix.
- B5 / E5: optional original-date range.
- H5 / K5: optional remaining amount minimum/maximum, in INR.
- B6: All dues, Safe to contact, or Flagged only.
- E6 / H6: sort field and ascending/descending order.
- B7 / E7: page and rows per page (20, 50 or 100).
- H7: branch, or All branches.

Invalid date/amount/page values produce a visible correction message. A page beyond the result count asks for a valid page instead of silently returning unrelated records. Clear search/date/amount fields and choose page 1 to reset.

Repayments are allocated against full ledger history before filters. Repeated advances remain separate dated sources with original, received/applied and remaining amounts. Applied amounts include historical receipts imported with an original register entry; they are not all new cash collected in Invora. The lookup shows open dues. Full historical Give/Receive records are retained in the detailed LenDen source tab, and settled customers remain in Customer Directory.

Recovery Print uses all matching entries across every page. It independently excludes internally flagged accounts and invalid primary contacts even when the lookup includes them. It includes original dates, both phone numbers where present, original/applied/remaining amounts, notes with a wider wrapped column, without addresses. Dashboard opens Recovery Print; only Recovery Print has the direct PRINT A4 / SAVE PDF link. It exports only the Recovery Print tab on A4 landscape, fit-to-width, bounded to matching rows, with headings only on the first page. This dedicated print tab has no frozen rows, so ordinary native exports also avoid repeating the header. Use the PDF viewer’s Print action to send it to a printer. Review the resulting page count/legibility before handing it to staff.

Search controls are shared workbook cells, not private per-user filters. If several people need independent simultaneous searches, use Invora's per-session LenDen filters. Give/Receive, profile corrections and safety flags are entered in Invora; changing a report never posts a payment.

## Sync and protection

A per-shop lease and the workbook assignment registry prevent concurrent publishers or another shop's configuration from overwriting this workbook. Each refresh builds one consistent snapshot and publishes the source rows, summaries, formulas and formatting in one atomic Sheets batch. A failed batch retains the previous complete report. User-entered filter cells are omitted from refresh value writes, so searches survive retries and later financial revisions. Text is written as explicit string cells; untrusted names/notes cannot execute formulas.

Generated cells are protected for the runtime writer and the file owner. The linked shop owner needs Editor access to use the unprotected filter cells; Reader access can view current results but cannot enter a search. This generator does not alter sharing. No workbook is made public. Staff passwords, auth tokens and recovery keys remain outside the workbook.

The reporting worker retries on the existing five-minute schedule. Mirror schema 3.20 forces an upgrade even when no financial revision changed. The current publication is bounded by existing snapshot limits and an 8 MiB request check; an oversized update fails visibly and keeps the old workbook. Larger tenants need an export design before reaching that limit. Nightly GCS/Backblaze backups remain separate recovery copies.

Operator verification: `python3 scripts/refresh-invora-workbook.py --workbook WORKBOOK_ID` checks the current verified owner, membership, profile, registry, integration and sync checkpoint. Add `--run-sync` to request the existing mirror scheduler job after a reviewed deployment. Neither option modifies financial records or sharing.

## Collection workspace update (7 December 2026)

The Dashboard now leads with devices available, quantity stock, product models, current stock purchase value, lifetime net sales and completed invoices. Smaller bordered sections show brands, categories, customers, staff, repairs, purchase counts, finance and customer credit. Lifetime receipts, cash/UPI/card net movement and expenses stay distinct from current balances. LenDen is a compact section below the shop overview rather than the dominant headline. Empty inventory is shown as zero; imported customer debt is not presented as a new receipt or sale.

LenDen Lookup adds **B3 Customer**, an exact name/phone dropdown for accounts with recorded history, including settled accounts, and **H3 Focus**: All pending, Promises overdue, Contact due, No promise, Older than 90 days and Older than 365 days. Clear Customer and Focus to return to all dues. Text search, dates, amounts, sort and pagination still combine with these controls. Distinct customer IDs disambiguate otherwise identical name/phone labels. If a saved label becomes stale after a contact correction, the page asks for a fresh selection rather than selecting an unrelated account. The primary table groups contact numbers and shows Original, Applied, Remaining, age and notes together. The A4 collection tab continues to use every eligible matching entry across pages.

Customer Statement follows the exact Customer and Branch selected in LenDen Lookup. It includes fully settled sources, subsequent advances, receipts and reversals in original-date order. Its own date, note/reference, movement and page controls apply only to statement display. Running balances are computed over full recorded history before these filters. Give / added increases the balance; Receive / reduced decreases it. Positive means the customer owes the shop, negative means the shop owes / holds credit. An account-versus-history reconciliation message reports differences instead of silently adjusting records.

For brought-forward entries, Original source and Prior receipts explain the historical register figures. The Give / added column contains only the net opening due actually added to Invora; prior receipts are never posted again or reported as fresh cash. Selecting one branch uses that branch's running balance; All branches uses the combined running balance. Ordinary posting and corrections remain in Invora. Statement and lookup controls are shared workbook inputs and survive scheduled refreshes. The generated cells stay protected; the linked owner now has explicitly approved Editor access to use the highlighted controls. Generated cells remain protected.

Mirror schema 3.19 publishes these additional reporting projections at the current shop revision. No shop financial or customer records are changed by this workbook upgrade.


## Per-owner Google Drive setup

The workbook name is `ShopName_Shop`; the current verified pilot workbook is `Smart Plaza_Shop`. Names are for display only. Tenant isolation uses the registered Firebase UID, shop ID and workbook assignment registry, never a file-name match or a hardcoded owner email.

New owners open **Workspace → Data & recovery → Connect Google Sheets** in Invora web. After one-time Google consent, the browser creates the workbook in the same Google account as the verified shop owner, grants the existing reporting service account Editor access to only that file, and submits only the file ID and setup request ID to Invora. `openid`, `userinfo.email` and `drive.file` are the only requested scopes. No Google access token enters Firestore, preferences, pending financial commands or backend requests; no Google refresh token is obtained. The browser uses the short-lived token directly with Google and keeps it only in memory.

A server-side setup lease prevents two devices creating simultaneously. A stable file marker survives a retry or expired lease, so the browser looks for the same owner-created file before creating another. The server independently checks live file ownership, tenant/setup marker and runtime editing access, then atomically claims the workbook. A claimed workbook cannot silently be reassigned across shops or replaced. Disabled staff cannot finalize a prepared setup. Connection does not post money or increase the financial revision. Existing linked shops reopen their current workbook instead of creating another.

On Android, open the web setup once; the same connection is then shown in the app. Setup identifiers can persist in the secure vault; credentials cannot. Google account consent cannot be inferred from signing up with an email. Owners whose email is not associated with a Google account must arrange a matching Google account before Drive setup.

The public OAuth Web client ID is read server-side from `platform/workbooks.googleWebClientId` (or `INVORA_GOOGLE_WEB_CLIENT_ID`). It is a public identifier, not a secret. Authorized JavaScript origins are the two existing Firebase Hosting origins. Hosting uses `Cross-Origin-Opener-Policy: same-origin-allow-popups` for the Google popup response. No OAuth client secret is used by this browser token flow. Google’s app audience must be Production for arbitrary customer accounts; Testing restricts it to listed test users. Public app and data-use pages are `/about.html` and `/privacy.html`.

Revoking OAuth alone does not revoke the reporting account’s separate file permission. Remove that account from the workbook’s Share settings to stop ongoing mirroring; the primary shop records remain in Firebase. Invora does not delete customer workbooks during setup or disconnection. The original imported register remains unchanged.

The Google connection was published to an External Production audience on 7 December 2026 after explicit approval of the consent policy, exact website origins and three scopes. Drive API is enabled. The existing pilot file retains its original Drive owner (`vahidmansuri702@gmail.com`) and explicitly approved Editor access for the registered shop email (`vahidmansuri022@gmail.com`); it was renamed, not transferred or duplicated. New consent-created workbooks are owned by the consenting registered owner’s Google account. A Google publication state is not a claim that the entire SaaS has passed a security certification.


## DD/MM/YYYY and print update — 7 December 2026

Dates in visible reports, date controls and printed recovery rows use `DD/MM/YYYY`. Visible date cells are real spreadsheet date values, so native sorting remains chronological. Hidden Receivables and Ledger Trace keep canonical ISO days for exact range comparisons and historical calculations. Explicit day/month parsing prevents ambiguous pasted dates from being reversed; invalid calendar days show an error. The workbook uses Google-supported `en_GB` locale with the existing India time zone.

Recovery Print has the direct **PRINT A4 / SAVE PDF** link; Dashboard now opens that tab rather than exporting a different range. It is restricted to the Recovery tab, seven columns and all matching eligible rows, independent of lookup pagination. Headers appear only on the first page. `Received / adjusted` replaces Applied and includes historical receipts and credits, not only fresh cash. Wider columns, larger print text, a taller table header and wrapped notes improve readability. Lookup rows accommodate the longest existing source note across every selectable page.

Rows (E7) accepts 20, 50 or 100, including numeric text pasted from another Sheet. Page and size are normalized before validation and slicing; all-page totals and print selection remain separate from the displayed page.

The app, invoice/credit-note PDF renderers and CSV exports use the same DD/MM convention. The API and reviewed register import accept DD/MM input and normalize it to an ISO business day. Firestore, API record values, backups and immutable posted history retain canonical ISO dates / UTC instants. This avoids a destructive history migration and preserves reliable date queries and replay protection. Free-text notes are not rewritten.
