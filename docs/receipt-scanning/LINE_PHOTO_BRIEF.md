# Brief: show each line's strip of the receipt photo

Status: proposed, not built. This came out of the design critique of 2026-12-23
(`.impeccable/critique/`). It needs a decision before anyone writes code.

## Job and audience

The store owner is checking a scanned supplier receipt, usually one-handed at
the counter, with the paper receipt beside the phone or already put away.
Today, to check a line they read the OCR text on the card, open the 72×96
thumbnail, pinch-zoom, and hunt for the row. Checking turns into remembering.

The goal: when the owner checks a line, the printed row it came from is in
view, so they compare instead of recall.

## Outcome and proof

- In the line editor (and optionally the reasons sheet), a strip of the photo
  shows the printed row, cropped across the full receipt width with a little
  margin above and below.
- Success: the owner can confirm or correct a line without opening the full
  photo. The real test is a receipt with a misread quantity, like `1O` for `10`.

## What is true today

- `OcrResult` keeps a box (`OcrRect`) for every element in image pixels.
- `ReceiptRowBuilder` groups elements into `ReceiptRow`s using de-skewed
  coordinates (`ReceiptToken.left/top/right/bottom`), not the original
  image's coordinates.
- `ParsedReceiptLine` and `DraftLine` keep no position. Once parsed, a line
  can't be traced back to where it sits on the photo.
- The working image is `<draftId>/working.jpg`, already cropped and rotated
  by the owner. OCR runs on that same file, so OCR coordinates line up with
  it.

## Direction

1. **Data.** Add `sourceBox` (left, top, right, bottom in working-image
   pixels) to `ParsedReceiptLine`. Build it from the union of the row's
   **original** element boxes, not the de-skewed ones. Carry it into
   `DraftLine`, and save it in the draft JSON as an optional field so older
   drafts still load. A line the owner added by hand has no box.
2. **Rendering.** Add a `ReceiptLineCrop` widget: it decodes the working image
   once per screen (`cacheWidth` matched to the screen), then shows the box's
   area across the full width at a fixed height of about 72dp. Tapping it
   opens the full photo zoomed to that row.
3. **Placement.**
   - Line editor: at the top, above Description.
   - Reasons sheet: under the title, when the line has a box.
   - Line cards: **not** in the first version, because decoding 30 crops in a
     scrolling list costs too much for the benefit.

## States and ranges

- No box (added by hand, or a draft from before this change): show nothing.
  Don't show a placeholder.
- Box partly outside the image (bad skew): clamp it to the image.
- Image missing (cleaned up): show nothing. The editor still works.
- Rows the parser merged across two printed rows: the crop covers both, which
  is the honest answer.
- Very tall receipts (about 4000 px): decode at the display width, never at
  full size.

## Constraints and open decisions

- No new dependency. Flutter's `Image` + `Alignment`/`FractionalTranslation`
  or a `CustomPainter` with `drawImageRect` is enough.
- Accessibility: the crop is decorative next to the editable fields. Give it a
  semantics label ("Receipt photo of line 3") and make sure TalkBack doesn't
  read it as content.
- **Open:** should the reasons sheet show the crop as well, or only the
  editor? Showing it there makes "Use suggested product" safer, but the sheet
  gets taller.
- **Open:** keep the boxes after confirmation (on purchase items) so the
  saved-purchase screen can show crops too? That's a schema change. Leave it
  out unless the owner asks for it.

## Out of scope

Highlighting rows on the full photo, editing the box, and running OCR again
on a crop.
