# Invora 3.13.12 — build 39

Staff collection actions use the short label **Request** in the LenDen toolbar, customer cards and customer profile. The request screen is titled **Request collection**, and its primary action is **Send request**. The explanatory text still states that no money is recorded and the owner must collect. The card provides a descriptive tooltip and a single-line fitted label; its actions remain in one row at a 320 logical-pixel phone width with normal text. Larger accessibility text uses the existing wrapping layout. Touch targets remain at least 48 pixels high.

This is a client presentation update. Collection permissions, owner review notifications, financial commands and customer balances are unchanged. Display version 3.13.12 is preserved; Android build number increases to 39 for installation over earlier builds.

Validation: Flutter analysis and all 219 Flutter tests pass. Tests cover narrow screens, enlarged text, callable request actions and submitting an owner request without posting a payment or changing a balance. The 320- and 375-pixel rendered card previews were generated for visual inspection. Backend code is unchanged; backend/emulator suites were not rerun for this label/layout update. No physical Android device test was performed.

Release files and build/deployment evidence are under `artifacts/mobile-release`. Existing Google-console sign-in for workbook OAuth origins remains pending and is unrelated to these buttons.
