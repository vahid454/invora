# Thermal item labels · current Firebase app

Applies to Flutter Android/web 3.8.2 and the Firebase API. The older .NET label generator is retired.

1. Open **Stock**, select an item/device and open its details.
2. Choose **Print product label** for quantity items, or **Print label** for a device.
3. Choose the printer's actual paper: **50 × 30 mm** (recommended), **40 × 20 mm** or **30 × 20 mm**.
4. Enter **Copies**, a whole number from 1 to 50. For accessories, use the number of identical items to sticker. Each phone label belongs to that specific device; do not attach its duplicates to other phones.
5. Set **Show price on label**. Accessories default on, including custom categories assigned to the Accessories group. Mobiles, electronics and unrecognised categories default off. Override this choice for the current print job; it does not change the item's price or category settings.
6. Choose **Preview labels**, inspect the PDF, then print or share/save it. Each PDF page is one sticker. Print at **Actual size / 100%**, no fit/shrink scaling, with the matching paper and correct printer gap calibration. Test one sticker first.

Every sticker includes the shop name, item/model, QR and readable IMEI/serial or SKU. RAM, ROM/storage and colour appear when available, in that order. Price labels use the current saved **selling price**, not MRP or purchase cost. The server reads the shop/item itself; a client cannot supply a different shop name or label price. Cost, margin, supplier notes and customer details are never printed. A missing price blocks price-label generation instead of inventing ₹0; a deliberately saved zero price remains valid.

The QR keeps the same shop/item identity whether price is shown or hidden. Scanning in Invora resolves the current saved details and price; it does not trust the printed price. Replace price stickers after changing selling prices. Checkout discounts can change the actual sale total. Short model names work best on compact labels; long names/variant text may abbreviate. Full identities are never silently shortened: if they do not fit, choose larger paper or use a stock report.

Printing requires inventory-view and reports-export permission, and device labels require access to the device's branch. It creates no stock, payment or financial record. The API caps each PDF at 200 stickers and validates whole copy counts. The current UI prints one selected item/device at a time; it does not yet provide a batch-selection label workflow.

Use a **2D QR-capable scanner** or the app scanner. A 1D-only reader cannot read these QR codes. The PDF workflow uses the printer's normal system driver; raw printer commands and automatic Bluetooth printer setup are not implemented. Physical thermal-paper and scanner acceptance must be checked with the shop's own hardware.
