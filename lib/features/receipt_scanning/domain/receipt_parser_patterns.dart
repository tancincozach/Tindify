/// Thresholds and keyword patterns used by `ReceiptParserService`.
///
/// Every numeric threshold here is an UNCALIBRATED starting value chosen
/// from synthetic fixtures. Re-tune them once real OCR dumps exist in
/// `test/fixtures/receipts/` (the golden test reports when it is empty).
library;

// ---------------------------------------------------------------------------
// Thresholds (uncalibrated starting values)
// ---------------------------------------------------------------------------

/// ML Kit confidence below which a line gets `lowOcrConfidence`. Only used
/// when ML Kit reports a confidence at all.
const double kLowOcrConfidence = 0.5;

/// How far (fraction of content width) a token's right edge may sit from
/// the detected amount column's right edge and still count as in it.
const double kAmountColumnTolerance = 0.06;

/// When no amount column can be detected, a rightmost token counts as an
/// amount when its right edge is at least this far across the content.
const double kAmountColumnFallbackMinRight = 0.8;

/// Largest integer accepted as a receipt quantity.
const int kMaxQuantity = 999;

/// Largest amount accepted as money on a supplier receipt (₱9,999,999.99).
/// Longer digit runs are barcodes, TINs or phone numbers.
const int kMaxPlausibleAmountCentavos = 999999999;

/// Minimum horizontal gap, in row heights, between the description and a
/// lone integer for that integer to be read as a quantity column. Smaller
/// gaps mean the number belongs to the description ("LUCKY ME 55").
const double kQuantityColumnMinGap = 1.0;

/// Printed SKU or barcode at the start of an item row.
final RegExp kItemCodePattern = RegExp(r'^\d{8,14}$');

// ---------------------------------------------------------------------------
// Row keywords. Matched against the upper-cased row text.
// ---------------------------------------------------------------------------

/// Counts or other figures that are not money (ignored).
final RegExp kInfoRowPattern = RegExp(
  r'TOTAL\s*(?:QTY|QUANTITY|ITEMS?|PCS|UNITS?|NO\.?)\b|'
  r'\bNO\.?\s*OF\s*(?:ITEMS?|PCS|UNITS?)\b|\bITEMS?\s*(?:COUNT|SOLD)\b|'
  r'\bITEM\s*\(S\)|^\s*ITEMS?\s*:',
);

final RegExp kSubtotalPattern = RegExp(r'\bSUB\s*-?\s*TOTAL\b');

final RegExp kDiscountPattern = RegExp(r'\bDISC(?:OUNT)?\b|\bDISC\.|\bLESS\b');

/// Words allowed next to a discount keyword on an item-level discount row
/// ("ITEM DISC", "SC DISCOUNT", "PROMO LESS"). Any other word means the row
/// has a description of its own and is an item.
const Set<String> kDiscountFillerWords = {
  'ITEM',
  'ITEMS',
  'LINE',
  'SC',
  'PWD',
  'SENIOR',
  'CITIZEN',
  'PROMO',
  'SPECIAL',
  'VOLUME',
  'TRADE',
  'CASH',
  'SUKI',
  'AMOUNT',
  'AMT',
  'TOTAL',
};

/// Payment lines (ignored). Only applied to rows with few words, so a
/// product such as "GREETING CARD ASSORTED" is not dropped.
final RegExp kPaymentPattern = RegExp(
  r'\bCASH\b|\bCHANGE\b|\bTENDER(?:ED)?\b|\bCARD\b|\bG-?CASH\b|\bMAYA\b|'
  r'\bPAYMAYA\b|\bAMOUNT\s+PAID\b|\bAMT\s+PAID\b|\bPAYMENT\b|\bPAID\b|'
  r'\bCHECK\b|\bCHEQUE\b|\bCREDIT\b|\bDEBIT\b|\bBALANCE\b',
);

/// Most words a payment row may have besides its amount.
const int kPaymentRowMaxWords = 4;

final RegExp kVatExemptPattern = RegExp(r'VAT\s*-?\s*EXEMPT|\bEXEMPT\b');
final RegExp kZeroRatedPattern = RegExp(r'\bZERO\s*-?\s*RATED\b');
final RegExp kVatableSalesPattern = RegExp(r'\bVAT\s*-?\s*ABLE\b');

/// The VAT amount ("VAT AMOUNT", "12% VAT", "VAT 12%", "VAT").
final RegExp kVatAmountPattern = RegExp(
  r'\bVAT\s*AMOUNT\b|\d{1,2}\s*%\s*VAT\b|\bVAT\s*\(?\s*\d{1,2}\s*%|'
  r'^\s*(?:TOTAL\s+)?VAT\b(?!\s*-?\s*(?:REG|INC|EXCL|ABLE|EXEMPT))',
);

/// "AMOUNT DUE" style totals win over a plain "TOTAL" printed before a
/// discount.
final RegExp kStrongTotalPattern = RegExp(
  r'\bGRAND\s+TOTAL\b|\bAMOUNT\s+DUE\b|\bAMT\s+DUE\b|\bTOTAL\s+DUE\b|'
  r'\bTOTAL\s+AMOUNT\b|\bTOTAL\s+AMT\b|\bNET\s+(?:AMOUNT|TOTAL|AMT)\b',
);
final RegExp kTotalPattern = RegExp(r'\bTOTAL\b');

// ---------------------------------------------------------------------------
// Header
// ---------------------------------------------------------------------------

/// Header lines that are never the supplier name.
final RegExp kHeaderLabelPattern = RegExp(
  r'OFFICIAL\s+RECEIPT|SALES\s+INVOICE|CHARGE\s+INVOICE|CASH\s+INVOICE|'
  r'DELIVERY\s+RECEIPT|ACKNOWLEDGE?MENT\s+RECEIPT|\bINVOICE\b|\bRECEIPT\b|'
  r'\bTIN\b|VAT\s*-?\s*REG|NON\s*-?\s*VAT|\bTEL\b|\bTEL\.|\bTELEPHONE\b|'
  r'\bPHONE\b|\bCEL+(?:PHONE)?\b|\bMOBILE\b|\bCONTACT\b|\bFAX\b|\bE-?MAIL\b|'
  r'\w@[A-Z]|WWW\.|\.COM\b|\bCASHIER\b|\bTERMINAL\b|\bPOS\b|\bMIN\b|'
  r'\bS/?N\b|\bPTU\b|\bACCRED|\bBIR\b|\bTIME\b|\bDATE\b|\bCUSTOMER\b|'
  r'\bSOLD\s+TO\b|\bADDRESS\b|\bBUS(?:INESS)?\s+STYLE\b|\bWELCOME\b|'
  r'\bTHANK|\bOPERATED\s+BY\b|\bPROP(?:RIETOR)?\.?\b|\bOWNER\b|\bBRANCH\b',
);

/// Address lines.
final RegExp kAddressPattern = RegExp(
  r'\bSTREET\b|\bAVE\b|\bAVE\.|\bAVENUE\b|\bBRGY\b|\bBRGY\.|\bBARANGAY\b|'
  r'\bCITY\b|\bPROV(?:INCE)?\b|\bBLVD\b|\bROAD\b|\bRD\.|\bPUROK\b|\bBLK\b|'
  r'\bLOT\b|\bHWY\b|\bHIGHWAY\b|\bSUBD\b|\bVILLAGE\b|\bPHILIPPINES\b|'
  r'\bMUNICIPALITY\b|\bST\.\s*,|\bBLDG\b',
);

/// Column-header words; a row with two or more is a column header.
final RegExp kColumnHeaderWord = RegExp(
  r'\b(?:QTY|QUANTITY|DESCRIPTION|DESC|ITEM|ITEMS|PARTICULARS|PRICE|'
  r'AMOUNT|AMT|UNIT|U/P|UOM)\b',
);

/// A row made only of company-form words continues the supplier name on the
/// row above ("ABC TRADING" / "CORPORATION").
final RegExp kCompanySuffixRow = RegExp(
  r'^(?:(?:INC|CORP|CORPORATION|CO|COMPANY|ENTERPRISES?|TRADING|'
  r'MARKETING|DISTRIBUTORS?|WHOLESALE|LTD|OPC)\.?,?\s*)+$',
);

/// Receipt or invoice number after a label such as "OR#", "OR No.",
/// "SI No", "Invoice No", "Receipt No", "Ref". Group 1 is the number.
final RegExp kReceiptNumberPattern = RegExp(
  r'\b(?:O\.?\s?R|S\.?\s?I|INVOICE|INV|RECEIPT|REF(?:ERENCE)?|TXN|'
  r'TRANS(?:ACTION)?|D\.?\s?R)\.?'
  r'(?:\s*(?:NO|NUMBER|NUM)\.?\s*[:#.]?|\s*#\s*[:.]?|\s*:)'
  r'\s*([A-Z0-9][A-Z0-9/-]*)',
  caseSensitive: false,
);

/// Standalone tokens that join a quantity to a unit price ("24 @ 12.50").
const Set<String> kQuantityMarkers = {'@', 'x', 'X', '×', '*'};

/// Unit words printed after a quantity ("24 PCS @ 12.50").
final RegExp kQuantityUnitWord = RegExp(
  r'^(?:PCS?|PKS?|PACKS?|CS|CASES?|BX|BOX(?:ES)?|EA|SETS?|BTLS?|CANS?)\.?$',
  caseSensitive: false,
);

/// A quantity glued to a unit word or marker: "24PCS", "x2", "2x".
final RegExp kGluedQuantity = RegExp(
  r'^(?:[x×](\d{1,3})|(\d{1,3})[x×]|'
  r'(\d{1,3})(?:PCS?|PKS?|PACKS?|CS|BX|BOX|EA|SETS?|BTLS?|CANS?))$',
  caseSensitive: false,
);

/// A quantity, marker and unit price in one token: "24@12.50", "24X12.50".
final RegExp kGluedQuantityPrice = RegExp(
  r'^(\d{1,4})\s*([@x×*])\s*((?:₱|PHP|Php|P)?-?\d[\d,]*(?:\.\d{1,2})?)$',
  caseSensitive: false,
);

/// Currency or sign printed as its own OCR element before an amount.
final RegExp kStandaloneCurrency = RegExp(r'^(?:₱|P|PHP|Php|php|-)$');
