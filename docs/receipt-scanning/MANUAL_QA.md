# Receipt Scanning — device QA checklist

These checks cover what automated tests cannot: SPEC §9, the "verified by me on a device" list. None of them has been run yet. Tick each box only after doing it on a real Android phone.

**Setup**
- Use a release build: `flutter build apk --release`, then `adb install -r build/app/outputs/flutter-apk/app-release.apk`.
- Prepare at least 5 real printed supplier receipts: one long receipt, one with a discount, one with VAT lines, one with case or pack items, and one crumpled or faded.
- Note the stock and cost of 3 products that appear on those receipts (Inventory → product).

## 1. Camera and gallery capture
- [ ] Inventory → scanner icon opens **Scan Supplier Receipt** with the four photo tips.
- [ ] **Take photo**, on first use: the camera permission prompt appears. Allow it, and the system camera opens.
- [ ] Deny permission. The screen shows a permission notice with **Try again** and **Open settings**. **Open settings** opens this app's settings page. Choose "Don't ask again", then **Try again**, and the notice stays with the settings route.
- [ ] Cancel inside the camera. The app returns to the tips screen with no error, and no unfinished scan is listed.
- [ ] **Choose from gallery** imports a photo.

## 2. Crop, rotate, preview, retake
- [ ] After capture, the cropper opens. Rotate 90° and crop to the receipt edges. The preview shows the cropped, rotated image, and pinch-zoom works.
- [ ] Cancel the cropper. The scan is listed as unfinished and **Resume** continues it.
- [ ] **Retake** from the preview returns to capture, and the old scan is gone from the unfinished list.

## 3. Offline OCR on a fresh install
- [ ] Uninstall the app, turn on airplane mode, and install the APK.
- [ ] Scan a receipt. **Receipt text captured** appears with no network.
- [ ] A blank or very blurry photo shows **Photo unreadable** with **Retake**.

## 4. Review and correct
- [ ] After **Continue**, a readable receipt opens **Review receipt** by itself, with one card per printed item (under **All**). The supplier, receipt number and date are filled when printed.
- [ ] Each chip state appears at least once across your receipts. Tapping a chip explains it in plain language.
- [ ] Edit a line:
  - change the quantity so quantity × price disagrees with the total; the editor asks which value is right;
  - both choices work;
  - pack size 72 shows 72 stock units per purchased unit on the card.
- [ ] Choose product: search works, the suggestions are sensible, and a fuzzy suggestion needs your confirmation.
- [ ] Create product:
  - near matches appear first;
  - the product form opens with the name and cost filled;
  - no product exists in Products until you confirm the purchase.
- [ ] Skip a plastic bag or delivery fee. It stays in the totals but adds no stock.
- [ ] Remove an OCR mistake, then **Undo**. **Add line** adds a missed item.
- [ ] Pick a saved supplier. The supplier name changes to match. Typing a different name clears the saved supplier.
- [ ] Switch the app language to Filipino. Every review, confirm and error text is in Filipino.

## 5. Recovery after the app is killed
For each step, kill the app from Recents and reopen it:
- [ ] **During capture**, with the camera open: reopen Inventory → scanner. The photo is recovered into the preview, or the empty scan is cleaned up.
- [ ] **During review**, after a few edits: the scan is listed as unfinished. **Resume** opens review with every edit kept.
- [ ] **During confirmation**: kill the app right after tapping Confirm. On reopening, either the purchase exists once with correct stock, or the scan is still unfinished. Confirming again never adds stock twice.

## 6. End-to-end stock and cost
For each real receipt:
- [ ] Confirm. **Purchase saved** shows the purchase number and lines. Back or **Done** leaves the flow and does not resubmit.
- [ ] Stock rose by quantity × pack size for each line.
- [ ] The cost matches the worked example in README.md: discount spread across lines, then the weighted average.
- [ ] Profit for earlier sales in Reports is unchanged.
- [ ] Scan the same receipt again. The confirm screen warns that it may be a duplicate of the earlier purchase.
- [ ] Image files: `adb shell run-as com.tindify.tindify ls -R app_flutter/receipt_images`
  - only `purchases/<id>.jpg` remains for confirmed scans;
  - nothing remains for discarded scans.

## 7. Backup and restore with receipt photos
- [ ] After confirming a scanned purchase, go to Settings → Backup and create a backup.
- [ ] Restore it. After the restart, the purchase's photo still opens.
- [ ] Export CSV. The ZIP contains `purchases.csv` and `purchase_items.csv` with the scanned purchase.

## 8. Outdoor readability
- [ ] In direct sunlight at full brightness, the review screen is readable: chips have both icon and label, amounts are legible, and warnings are clear in light and dark theme.

## Record results
Note the device model and Android version, which receipts were tried, and every line that was read wrongly. Then save OCR dumps of the misread receipts (debug build → **Save OCR dump**) and add them to `test/fixtures/receipts/` to calibrate the parser.
