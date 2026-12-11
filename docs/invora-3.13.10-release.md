# Invora 3.13.10 — compact Statement label

The LenDen card's Statement label uses smaller medium-weight text and stays on a single line. It scales down only when its button is constrained, preserving the complete word and the existing touch target. The action still opens the same customer statement.

Collection permission is unchanged: Billing & customers includes LenDen viewing. Turning Collect existing LenDen dues off does not remove that viewing permission. Staff can inspect the ledger and statements and send an owner collection request, while the owner records the collection. Receiving payment during a new invoice remains separate. Viewing requires the existing customers.credit.view permission and the appropriate branch access.

Phone-size regression checks exercise the label's bounds and button action at normal and enlarged text. The complete Flutter suite and analysis/build evidence are recorded in `artifacts/mobile-release/invora-3.13.10/validation.json`. Backend behavior and security rules are unchanged from 3.13.9. No live records, access grants or staff credentials were changed for this adjustment.

All 205 Flutter tests passed. Analysis is clean, web and signed APK builds passed, and hosting is deployed. APK build 33 preserves the previous signing identity. SHA-256: `b483338df8fab0209e03e8da807df1f9892d8d707bc325b3f621ea1988bbb606`. Physical Android hardware was not tested.
