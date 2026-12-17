# Voucher card printing

## Implemented flow
- The manager or the owning approved distributor selects voucher identities in the `assigned` state.
- Sold cards are deliberately excluded from the print selection to reduce accidental re-issue.
- The app decrypts only the selected cards' passwords after the user explicitly requests printing.
- A PDF is assembled as an A4 sheet with up to ten cards per page, including the configured network name, package snapshot, username, password, data allowance, usage duration, validity, and price.
- Android's installed Noto Arabic font is loaded from the system font directory so Arabic network/package names and labels can be rendered without downloading fonts. If no supported Arabic font is found, PDF generation stops with an explicit error instead of silently corrupting Arabic text.
- The Android printing/share sheet is opened by the `printing` package.

## Security notes
- PDF files contain recoverable voucher passwords. Treat exported/printed PDFs as sensitive credentials.
- Print only cards in the distributor's assigned stock. This is a UI guard; the router remains the authority for actual voucher validity and redemption.
- The PDF is generated on demand and is not persisted in the app's SQLite database.

## Not yet verified
- The PDF generation flow has not yet been run on a physical Android device or verified on different printer models.
- Font file names differ between Android builds; the runtime checks known Noto Arabic font paths and fails safely if none is available.
- Logo embedding, custom card dimensions, paper-size selection, and French/English print-language selection remain future enhancements.
