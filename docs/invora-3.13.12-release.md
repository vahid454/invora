# Invora 3.13.12 — quick notes and promises

The customer card menu now separates Add note, Promise and View / edit notes. Add note opens a single note field directly, with Save note. Promise opens the promised date and note directly, with Save promise. There is no intermediate history page, record-type selector or next-contact field in these quick flows. Existing call/outcome and promise-clearing controls remain available through the full follow-up form in notes history.

Saving a new note or promise returns to the same LenDen list, preserving search, filters, page/page size, scroll and expanded customer. View / edit notes opens the retained history and audited existing-note correction flow. Blank notes and missing promise dates are validated before saving. Both quick actions use the existing idempotent follow-up command and unchanged server owner-only authorization; staff cannot add/edit follow-ups against existing LenDen.

The existing full-shell regression tests now exercise the direct Add note and Promise paths on page two. They verify the selected LenDen tab, search, page size 50, expansion and scroll after save. Existing-note editing and contact status retain their corresponding state tests. Staff tests verify that the new promise and edit-note callbacks are unavailable, including with legacy collection grants.

Backend calculations, database schema, backup schedules and financial permissions are unchanged from 3.13.11. Validation/build/deployment evidence is under artifacts/mobile-release/invora-3.13.12. Physical Android hardware is not available for testing.

All 212 Flutter tests passed and analysis reports no issues. Web hosting is deployed. A published-site demo check verified the direct single-field Add note form. Signed Android build 35 preserves the existing signing identity. SHA-256: `c855a061f3c1cc3cc9b0bfda5b6238cc4416dcd05eb4daea49dbe6ad852c7f2c`.
