// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Tindify';

  @override
  String get tagline => 'Your Store. Smarter.';

  @override
  String get navBenta => 'Sell';

  @override
  String get navProdukto => 'Products';

  @override
  String get navUtang => 'Credit';

  @override
  String get navKita => 'Earnings';

  @override
  String get navMore => 'More';

  @override
  String get onboardingTitle => 'Set up your store';

  @override
  String get storeName => 'Store name';

  @override
  String get ownerName => 'Owner name';

  @override
  String get address => 'Address (optional)';

  @override
  String get openingCash => 'Cash in the drawer now';

  @override
  String get lowStockThreshold => 'Warn me when a product\'s stock falls to';

  @override
  String get startUsingTindify => 'Start using Tindify';

  @override
  String get requiredField => 'This field is required';

  @override
  String get invalidAmount => 'Enter a valid amount';

  @override
  String get invalidNumber => 'Enter a valid whole number';

  @override
  String get save => 'Save';

  @override
  String get cancel => 'Cancel';

  @override
  String get add => 'Add';

  @override
  String get close => 'Close';

  @override
  String get ok => 'OK';

  @override
  String get delete => 'Delete';

  @override
  String get archive => 'Archive';

  @override
  String get archiveProduct => 'Archive product';

  @override
  String get archiveCustomer => 'Archive customer';

  @override
  String get search => 'Search';

  @override
  String get products => 'Products';

  @override
  String get categories => 'Categories';

  @override
  String get addProduct => 'Add product';

  @override
  String get edit => 'Edit';

  @override
  String get editProduct => 'Edit product';

  @override
  String get editCustomer => 'Edit customer';

  @override
  String get addCategory => 'Add category';

  @override
  String get productName => 'Product name';

  @override
  String get category => 'Category';

  @override
  String get noCategory => 'No category';

  @override
  String get sku => 'SKU (optional)';

  @override
  String get baseUnit => 'Base unit';

  @override
  String basePrice(String unit) {
    return 'Selling price per $unit';
  }

  @override
  String get barcode => 'Barcode (optional)';

  @override
  String get shareReceipt => 'Share receipt';

  @override
  String referenceCost(String unit) {
    return 'Cost per $unit';
  }

  @override
  String referenceCostQty(String unit) {
    return 'Quantity this cost covers ($unit)';
  }

  @override
  String get lowStockForProduct => 'Warn me when stock falls to';

  @override
  String openingStockQty(String unit) {
    return 'Stock on hand ($unit)';
  }

  @override
  String get openingStockCost => 'Total cost of stock on hand';

  @override
  String get extraUnit => 'Also sold as (pack, box…)';

  @override
  String unitFactor(String unit) {
    return 'Quantity in one pack ($unit)';
  }

  @override
  String get unitPrice => 'Price per unit';

  @override
  String get allowsFraction => 'Allows fraction';

  @override
  String get defaultSaleUnit => 'Default sale unit';

  @override
  String get noProducts => 'No products yet';

  @override
  String get inventory => 'Inventory';

  @override
  String get suppliers => 'Suppliers';

  @override
  String get units => 'Units';

  @override
  String get addUnit => 'Add unit';

  @override
  String get unitSymbol => 'Symbol';

  @override
  String get rebuildCaches => 'Rebuild caches';

  @override
  String get rebuildCachesHint =>
      'Recalculate stock, inventory value and credit balances from their ledgers';

  @override
  String get rebuildDone => 'Caches rebuilt from ledgers';

  @override
  String get addSupplier => 'Add supplier';

  @override
  String get supplier => 'Supplier';

  @override
  String get restock => 'Restock';

  @override
  String get adjustStock => 'Adjust stock';

  @override
  String get stockCount => 'Stock count';

  @override
  String get reason => 'Reason';

  @override
  String get quantity => 'Quantity';

  @override
  String get totalCost => 'Total cost';

  @override
  String get paymentMethod => 'Payment method';

  @override
  String get supplierRef => 'Supplier / reference (optional)';

  @override
  String get movements => 'Movements';

  @override
  String get lowStock => 'Low stock';

  @override
  String get outOfStock => 'Out of stock';

  @override
  String get inStock => 'In stock';

  @override
  String get onHand => 'On hand';

  @override
  String get pos => 'Sell';

  @override
  String get cart => 'Cart';

  @override
  String get cartEmpty => 'Cart is empty';

  @override
  String get clearCart => 'Clear cart';

  @override
  String get orderDiscount => 'Order discount';

  @override
  String get lineDiscount => 'Line discount';

  @override
  String get total => 'Total';

  @override
  String get subtotal => 'Subtotal';

  @override
  String get checkout => 'Checkout';

  @override
  String get paymentTitle => 'Payment';

  @override
  String get addPayment => 'Add payment';

  @override
  String get cashTendered => 'Cash tendered';

  @override
  String get change => 'Change';

  @override
  String get completeSale => 'Complete sale';

  @override
  String get customer => 'Customer';

  @override
  String get walkIn => 'Walk-in';

  @override
  String get utang => 'Credit';

  @override
  String get cash => 'Cash';

  @override
  String saleComplete(String receipt) {
    return 'Sale $receipt saved';
  }

  @override
  String get insufficientStockConfirm => 'Not enough stock. Sell anyway?';

  @override
  String get creditLimitConfirm =>
      'This exceeds the customer\'s credit limit. Continue?';

  @override
  String get pricesChanged => 'Prices changed. Cart was updated.';

  @override
  String get sellAnyway => 'Sell anyway';

  @override
  String get sales => 'Sales';

  @override
  String get salesHistory => 'Sales history';

  @override
  String get receipt => 'Receipt';

  @override
  String get items => 'Items';

  @override
  String get returnSale => 'Return items';

  @override
  String get returnReason => 'Reason for return';

  @override
  String get restockLine => 'Restock';

  @override
  String get discardLine => 'Discard';

  @override
  String get refundMethod => 'Refund method';

  @override
  String get confirmReturn => 'Confirm return';

  @override
  String get returnedQty => 'Returned quantity';

  @override
  String get customers => 'Customers';

  @override
  String get addCustomer => 'Add customer';

  @override
  String get customerName => 'Customer name';

  @override
  String get contact => 'Contact (optional)';

  @override
  String get creditLimit => 'Credit limit';

  @override
  String get openingBalance => 'Balance they already owe';

  @override
  String get balance => 'Balance';

  @override
  String get noCustomers => 'No customers yet';

  @override
  String get ledger => 'Ledger';

  @override
  String get collectPayment => 'Collect payment';

  @override
  String get adjustment => 'Adjustment';

  @override
  String get amount => 'Amount';

  @override
  String get note => 'Note';

  @override
  String get charge => 'Credit purchase';

  @override
  String get ledgerPayment => 'Payment';

  @override
  String get returnEntry => 'Return';

  @override
  String get openingBalanceEntry => 'Opening balance';

  @override
  String get expenses => 'Expenses';

  @override
  String get addExpense => 'Add expense';

  @override
  String get description => 'Description';

  @override
  String get voidExpense => 'Void expense';

  @override
  String get voidAction => 'Void';

  @override
  String get voided => 'Voided';

  @override
  String get noExpenses => 'No expenses yet';

  @override
  String get cashDrawer => 'Cash drawer';

  @override
  String get openSession => 'Open session';

  @override
  String get noOpenSession => 'No open cash session';

  @override
  String get expectedCash => 'Expected cash';

  @override
  String get openingCashLabel => 'Opening cash';

  @override
  String get cashIn => 'Cash in';

  @override
  String get withdrawal => 'Withdrawal';

  @override
  String get closeDrawer => 'Close drawer';

  @override
  String get countedCash => 'Counted cash';

  @override
  String get discrepancy => 'Discrepancy';

  @override
  String get closeSession => 'Close session';

  @override
  String get closedSessions => 'Closed sessions';

  @override
  String get autoOpened => 'A new cash session was opened automatically';

  @override
  String get reports => 'Reports';

  @override
  String get dashboard => 'Earnings';

  @override
  String get netSales => 'Sales (net)';

  @override
  String get grossSales => 'Gross sales';

  @override
  String get discounts => 'Discounts';

  @override
  String get returns => 'Returns';

  @override
  String get cogs => 'Cost of items sold';

  @override
  String get grossProfit => 'Gross profit';

  @override
  String get operatingExpenses => 'Operating expenses';

  @override
  String get inventoryLosses => 'Inventory losses';

  @override
  String get estimatedNetProfit => 'Estimated net profit';

  @override
  String get transactions => 'Transactions';

  @override
  String get cashCollected => 'Cash collected';

  @override
  String get receivables => 'Owed to you (credit)';

  @override
  String get inventoryValue => 'Inventory value';

  @override
  String get bestSellers => 'Best sellers';

  @override
  String get day => 'Today';

  @override
  String get week => 'This week';

  @override
  String get month => 'This month';

  @override
  String get settings => 'Settings';

  @override
  String get allowNegativeStock => 'Allow negative stock';

  @override
  String get allowNegativeStockHint =>
      'Lets you sell beyond on-hand stock after confirmation';

  @override
  String get pin => 'PIN';

  @override
  String get confirmPin => 'Confirm PIN';

  @override
  String get pinSetup => 'Set PIN';

  @override
  String get pinDisable => 'Remove PIN';

  @override
  String get pinHint =>
      '4 to 6 digits. Required for destructive actions when enabled.';

  @override
  String get enterPin => 'Enter PIN';

  @override
  String get incorrectPin => 'Incorrect PIN';

  @override
  String get pinMismatch => 'PINs do not match';

  @override
  String get pinEnabled => 'PIN is enabled';

  @override
  String get pinDisabled => 'PIN is disabled';

  @override
  String get unlock => 'Unlock';

  @override
  String get restoreConfirmTitle => 'Restore this backup?';

  @override
  String restoreConfirmMessage(String store, String date) {
    return 'Store: $store\nCreated: $date\n\nThe current data will be backed up first, then replaced. Restart the app after restore.';
  }

  @override
  String get restoreStaged =>
      'Backup accepted. Restart the app to apply the restored data.';

  @override
  String get exportBackupDone => 'Backup exported';

  @override
  String get restoreInvalid => 'Invalid backup file';

  @override
  String get backupPrivateWarning =>
      'Backups contain customer names and credit balances in plain form. Keep the file private.';

  @override
  String get backup => 'Backup & restore';

  @override
  String get exportBackup => 'Export backup';

  @override
  String get exportCsv => 'Export CSV';

  @override
  String get exportCsvDone => 'CSV exported';

  @override
  String get restoreBackup => 'Restore backup';

  @override
  String get backupNotImplemented => 'Backup is not available in this build';

  @override
  String get noData => 'No data yet';

  @override
  String get more => 'More';

  @override
  String get navHome => 'Home';

  @override
  String get navReports => 'Reports';

  @override
  String get loading => 'Loading';

  @override
  String get errorGeneric => 'Something went wrong. Please try again.';

  @override
  String get skip => 'Skip';

  @override
  String get next => 'Next';

  @override
  String get getStarted => 'Get started';

  @override
  String get introTitle1 => 'Run your store with ease';

  @override
  String get introBody1 =>
      'Handle sales, stock, credit and more, all in one app.';

  @override
  String get introTitle2 => 'Track sales and stock';

  @override
  String get introBody2 =>
      'Know what\'s selling, what\'s low, and when to restock.';

  @override
  String get introTitle3 => 'Keep track of credit';

  @override
  String get introBody3 =>
      'Record what customers buy on credit, take payments, and always know who owes what.';

  @override
  String introPage(int current, int total) {
    return 'Page $current of $total';
  }

  @override
  String get setupSubtitle => 'A few details and you\'re ready to sell.';

  @override
  String get featureSellFaster => 'Sell faster';

  @override
  String get featureTrackInventory => 'Track inventory';

  @override
  String get featureManageUtang => 'Manage credit';

  @override
  String get quickAccess => 'Quick access';

  @override
  String get todaysSummary => 'Summary';

  @override
  String get lowStockAlerts => 'Stock alerts';

  @override
  String get utangTitle => 'Credit';

  @override
  String get utangSubtitle => 'Who owes you, and how much';

  @override
  String get searchCustomer => 'Search customer…';

  @override
  String filterAll(int count) {
    return 'All ($count)';
  }

  @override
  String filterWithBalance(int count) {
    return 'With balance ($count)';
  }

  @override
  String filterSettled(int count) {
    return 'Settled ($count)';
  }

  @override
  String limitLabel(String amount) {
    return 'Limit: $amount';
  }

  @override
  String get noLimit => 'No credit limit';

  @override
  String get settled => 'Settled';

  @override
  String get outstanding => 'Outstanding';

  @override
  String get noCustomersMatch => 'No customers match your search';

  @override
  String get customerAccount => 'Customer account';

  @override
  String get totalPurchases => 'Total purchases';

  @override
  String get totalPayments => 'Total payments';

  @override
  String get availableCredit => 'Available credit';

  @override
  String get recordPurchase => 'Record purchase';

  @override
  String get recordPayment => 'Record payment';

  @override
  String get statement => 'Statement';

  @override
  String get transactionHistory => 'Transaction history';

  @override
  String get currentBalance => 'Current balance';

  @override
  String get filterPurchases => 'Purchases';

  @override
  String get filterPayments => 'Payments';

  @override
  String itemsSummary(int count, String names) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0 ($names)';
  }

  @override
  String get phoneNumber => 'Phone number';

  @override
  String get fullName => 'Full name';

  @override
  String get notesOptional => 'Notes (optional)';

  @override
  String get recordCreditPurchase => 'Record credit purchase';

  @override
  String get addItems => 'Add items';

  @override
  String get searchProduct => 'Search product…';

  @override
  String get totalUtang => 'Total on credit';

  @override
  String get saveCreditPurchase => 'Save credit purchase';

  @override
  String get noItemsYet => 'Search and tap a product to add it.';

  @override
  String creditPurchaseSaved(String receipt) {
    return 'Credit purchase $receipt saved';
  }

  @override
  String get remove => 'Remove';

  @override
  String get increase => 'Increase';

  @override
  String get decrease => 'Decrease';

  @override
  String get noCreditMethod => 'The credit payment method is not available.';

  @override
  String get paymentAmount => 'Payment amount';

  @override
  String get payFullBalance => 'Pay full balance';

  @override
  String get previousBalance => 'Previous balance';

  @override
  String get remainingBalance => 'Remaining balance';

  @override
  String get savePayment => 'Save payment';

  @override
  String get paymentSaved => 'Payment saved';

  @override
  String get amountExceedsBalance =>
      'Amount is more than the outstanding balance';

  @override
  String get amountMustBePositive => 'Enter an amount greater than zero';

  @override
  String get noBalanceToCollect => 'This customer has no outstanding balance.';

  @override
  String get customerStatement => 'Customer statement';

  @override
  String get dateRange => 'Date range';

  @override
  String get dateLabel => 'Date';

  @override
  String get shareStatement => 'Share';

  @override
  String get noTransactionsInRange => 'No transactions in this period';

  @override
  String get closingBalance => 'Closing balance';

  @override
  String get changeDue => 'Change';

  @override
  String get amountShort => 'Amount short';

  @override
  String get tapToAddHint => 'Tap to add one · long-press to enter quantity';

  @override
  String get customerSaved => 'Customer saved';

  @override
  String get selectedMethod => 'Selected';

  @override
  String get creditLimitLabel => 'Credit limit';

  @override
  String get newBalance => 'New balance';

  @override
  String get statementOpening => 'Opening balance';

  @override
  String get pricingSection => 'Pricing and profit';

  @override
  String get defaultProfitPercent => 'Default profit percentage';

  @override
  String get defaultProfitHint =>
      'Used to suggest a selling price from each product\'s cost.';

  @override
  String get pricingExample => 'Example';

  @override
  String get purchaseCost => 'Purchase cost';

  @override
  String get profitPercentage => 'Profit percentage';

  @override
  String get estimatedProfit => 'Estimated profit';

  @override
  String get suggestedSellingPrice => 'Suggested selling price';

  @override
  String get profitSaved => 'Default profit percentage saved';

  @override
  String get profitErrorEmpty => 'Enter a percentage';

  @override
  String get profitErrorInvalid => 'Enter a number, like 3 or 2.5';

  @override
  String get profitErrorNegative => 'Percentage cannot be negative';

  @override
  String get profitErrorDecimals => 'Use up to 2 decimal places';

  @override
  String get profitErrorTooHigh => 'Maximum is 1000%';

  @override
  String get productProfitPercent => 'Profit % (this product)';

  @override
  String productProfitHint(String percent) {
    return 'Blank uses the store default ($percent%)';
  }

  @override
  String get useSuggestedPrice => 'Use suggested';

  @override
  String suggestedPriceLine(String price, String profit, String percent) {
    return 'Suggested $price · profit $profit ($percent%)';
  }

  @override
  String get suggestedPriceNeedsCost =>
      'Enter the cost to get a suggested price';

  @override
  String get exportPdf => 'Export PDF';

  @override
  String get date => 'Date';

  @override
  String get required => 'Required';

  @override
  String get selected => 'Selected';

  @override
  String availableAmount(String amount) {
    return 'Available: $amount';
  }

  @override
  String get discount => 'Discount';

  @override
  String get bannerSubtitle => 'Manage sales, stock, credit and more.';

  @override
  String get productsSubtitle => 'Manage products, prices, and stock';

  @override
  String get noProductsMatch => 'No products match';

  @override
  String get currentOrder => 'Current order';

  @override
  String get orderEmpty => 'No items yet. Tap a product to add it.';

  @override
  String get addDiscount => 'Add discount';

  @override
  String discountAmount(String amount) {
    return 'Discount: $amount';
  }

  @override
  String get showOrder => 'Show order';

  @override
  String get hideOrder => 'Hide order';

  @override
  String get splitPayment => 'Split payment';

  @override
  String get singlePayment => 'Single payment';

  @override
  String get quickCash => 'Quick cash amounts';

  @override
  String get scanBarcode => 'Scan barcode';

  @override
  String get flashlight => 'Flashlight';

  @override
  String get pointCameraAtBarcode => 'Point the camera at a barcode';

  @override
  String get cameraPermissionDenied =>
      'Camera access is off. Allow it in Settings to scan barcodes.';

  @override
  String get cameraUnavailable =>
      'Could not open the camera. Check permission or try the gallery.';

  @override
  String noProductForBarcode(String code) {
    return 'No product with barcode $code';
  }

  @override
  String get discardChangesTitle => 'Discard changes?';

  @override
  String get discardChangesMessage => 'What you entered here will be lost.';

  @override
  String get discard => 'Discard';

  @override
  String get keepEditing => 'Keep editing';

  @override
  String get moreDetails => 'More details';

  @override
  String get moreDetailsHint =>
      'Category, SKU, unit, profit %, stock alert, packs';

  @override
  String get referenceCostQtyHint =>
      'Bought as a pack? Enter the pack cost above and the number of pieces here.';

  @override
  String get openingStockCostHint => 'Leave blank to use cost × stock';

  @override
  String get unitNone => 'Not sold another way';

  @override
  String get extraUnitPick => 'Unit';

  @override
  String get fixFieldsAbove => 'Check the highlighted fields';

  @override
  String get undo => 'Undo';

  @override
  String get cartCleared => 'Order cleared';

  @override
  String get gettingStartedTitle => 'Get your store ready';

  @override
  String get gettingStartedSubtitle => 'Two steps to your first sale.';

  @override
  String get stepAddProduct => 'Add your first product';

  @override
  String get stepAddProductHint =>
      'Name, cost and price are enough to start selling.';

  @override
  String get stepFirstSale => 'Make your first sale';

  @override
  String get stepFirstSaleHint => 'Open Sell, tap a product, then Checkout.';

  @override
  String get stepAddCustomer => 'Add a customer who buys on credit';

  @override
  String get stepAddCustomerHint =>
      'Optional. Track who owes you and how much.';

  @override
  String get stepDone => 'Done';

  @override
  String get noProductsToSell =>
      'Add products first, then they show up here to sell.';

  @override
  String get retry => 'Try again';

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'Same as phone';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageFilipino => 'Filipino';

  @override
  String get seeFullReport => 'See full report';

  @override
  String salesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sales',
      one: '1 sale',
    );
    return '$_temp0';
  }

  @override
  String grossProfitLine(String amount) {
    return 'Gross profit $amount';
  }

  @override
  String get reportSales => 'Sales';

  @override
  String get reportProfit => 'Profit';

  @override
  String get reportMoney => 'Money and stock';

  @override
  String get saleSavedTitle => 'Sale saved';

  @override
  String receiptNumber(String receipt) {
    return 'Receipt $receipt';
  }

  @override
  String get giveChange => 'Give change';

  @override
  String get newSale => 'New sale';

  @override
  String get viewReceipt => 'View receipt';

  @override
  String get noChangeDue => 'Exact amount, no change';

  @override
  String get product => 'Product';

  @override
  String itemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String get appearance => 'Appearance';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get returnDisposition => 'Returned item goes';

  @override
  String get scanReceipt => 'Scan Supplier Receipt';

  @override
  String get receiptTipsTitle => 'Tips for a clear receipt photo';

  @override
  String get receiptTipFlat => 'Place the receipt on a flat, dark surface.';

  @override
  String get receiptTipLight => 'Use bright, even light and avoid shadows.';

  @override
  String get receiptTipFrame => 'Keep the whole receipt in the frame.';

  @override
  String get takeReceiptPhoto => 'Take photo';

  @override
  String get chooseReceiptPhoto => 'Choose from gallery';

  @override
  String get unfinishedScans => 'Unfinished scans';

  @override
  String get discardScanConfirmTitle => 'Discard this scan?';

  @override
  String get discardScanConfirmMessage =>
      'The photo and draft data will be deleted.';

  @override
  String get retake => 'Retake';

  @override
  String get continueLabel => 'Continue';

  @override
  String get receiptPreviewTitle => 'Preview receipt';

  @override
  String get receiptImageMissing =>
      'Receipt image is missing. Retake the photo.';

  @override
  String get receiptImageLoadFailed =>
      'Could not load the receipt photo. Retake it.';

  @override
  String get cropReceiptFailed => 'Could not edit the photo. Try again.';

  @override
  String get receiptCaptureFailed =>
      'Could not capture the receipt. Try again.';

  @override
  String get receiptProcessingTitle => 'Reading receipt';

  @override
  String get readingReceipt => 'Reading receipt…';

  @override
  String get receiptUnreadableTitle => 'Photo unreadable';

  @override
  String get receiptUnreadableMessage =>
      'Not enough text or amounts were found. Retake the receipt on a flat surface in good light.';

  @override
  String get receiptOcrFailedTitle => 'Could not read the receipt';

  @override
  String get receiptOcrFailedMessage =>
      'Something went wrong while reading the photo. Try again or retake it.';

  @override
  String get saveOcrDump => 'Save OCR dump';

  @override
  String ocrDumpSaved(String path) {
    return 'OCR dump saved: $path';
  }

  @override
  String get ocrDumpFailed => 'Could not save the OCR dump.';

  @override
  String get cameraPermissionNeeded =>
      'Camera permission is needed to photograph receipts.';

  @override
  String get openSettings => 'Open settings';

  @override
  String get receiptReviewTitle => 'Review receipt';

  @override
  String get receiptSupplierName => 'Supplier name';

  @override
  String get receiptNumberLabel => 'Receipt or invoice no.';

  @override
  String get receiptDateLabel => 'Receipt date';

  @override
  String get receiptDateInvalid => 'Use the format YYYY-MM-DD';

  @override
  String get receiptPhoto => 'Receipt photo';

  @override
  String get receiptTapToEnlarge => 'Tap to enlarge';

  @override
  String get receiptItemsTitle => 'Items';

  @override
  String get receiptNoLines =>
      'No item lines were found. Add them by hand or retake the photo.';

  @override
  String get receiptAddLine => 'Add line';

  @override
  String get receiptTotalsTitle => 'Totals';

  @override
  String get receiptPrintedSubtotal => 'Printed subtotal';

  @override
  String get receiptPrintedDiscount => 'Discount';

  @override
  String get receiptPrintedTax => 'VAT / tax';

  @override
  String get receiptPrintedTotal => 'Printed total';

  @override
  String get receiptComputedTotal => 'Lines added up';

  @override
  String get receiptPurchaseAmount => 'Purchase amount';

  @override
  String get receiptVatOnTop => 'VAT was added on top of prices';

  @override
  String get receiptVatOnTopHint =>
      'Turn on only if the total is the item prices plus VAT. The VAT is then added to item costs.';

  @override
  String get receiptReviewAndConfirm => 'Review and confirm';

  @override
  String get receiptValueMissing => 'Missing';

  @override
  String get receiptValueComputed => 'Computed';

  @override
  String receiptValueEdit(String field) {
    return 'Edit $field';
  }

  @override
  String get receiptDraftUnreadable =>
      'This scan\'s saved data could not be read. Discard it and scan again.';

  @override
  String get receiptScanClosed => 'This scan is already finished.';

  @override
  String get lineStatusMatched => 'Matched';

  @override
  String get lineStatusNeedsReview => 'Needs review';

  @override
  String get lineStatusUnmatched => 'Unmatched';

  @override
  String get lineStatusManual => 'Manually corrected';

  @override
  String get lineStatusSkipped => 'Skipped';

  @override
  String get lineNoProduct => 'No product yet';

  @override
  String lineNewProduct(String name) {
    return 'New product: $name';
  }

  @override
  String lineSuggestedProduct(String name) {
    return 'Suggested: $name';
  }

  @override
  String lineStock(String qty, int pack, String stock) {
    return '$qty × $pack = $stock stock units';
  }

  @override
  String lineCostPerUnit(String amount) {
    return '$amount per stock unit';
  }

  @override
  String lineNumber(int number) {
    return 'Line $number';
  }

  @override
  String get lineEdit => 'Edit line';

  @override
  String get lineChooseProduct => 'Choose product';

  @override
  String get lineConfirmSuggestion => 'Use suggested product';

  @override
  String get lineCreateProduct => 'Create product';

  @override
  String get lineSkip => 'Skip (not inventory)';

  @override
  String get lineUnskip => 'Count as inventory';

  @override
  String get lineRemove => 'Remove (OCR mistake)';

  @override
  String get lineRemoved => 'Line removed';

  @override
  String get lineReasonsTitle => 'Why this line needs a look';

  @override
  String get lineReasonsNone => 'Nothing to check on this line.';

  @override
  String get reasonArithmeticMismatch =>
      'Quantity × price does not equal the line total.';

  @override
  String get reasonDerivedValue =>
      'A value was computed from the other numbers, not read from the receipt.';

  @override
  String get reasonMissingQuantity => 'The quantity could not be read.';

  @override
  String get reasonMissingUnitPrice => 'The price per unit could not be read.';

  @override
  String get reasonMissingLineTotal => 'The line total could not be read.';

  @override
  String get reasonLowOcrConfidence =>
      'The text was hard to read. Compare it with the photo.';

  @override
  String get reasonNormalizedDigits =>
      'Letters that look like numbers were read as numbers (for example O as 0).';

  @override
  String get reasonFuzzyMatch =>
      'The product is a guess from a similar name. Confirm or change it.';

  @override
  String get reasonMultipleCandidates =>
      'Several products look alike. Pick the right one.';

  @override
  String get reasonUnmatched =>
      'No product matches this line. Choose or create one, or skip the line.';

  @override
  String get reasonZeroPrice => 'The line total is zero (free goods).';

  @override
  String get reasonAmbiguousDate =>
      'The date can be read two ways. It was read month first.';

  @override
  String get reasonFutureDate => 'The receipt date is in the future.';

  @override
  String get reasonMissingDate => 'The receipt date could not be read.';

  @override
  String get reasonTotalMismatch =>
      'The lines do not add up to the printed total.';

  @override
  String get reasonPossibleDuplicate => 'This receipt may already be saved.';

  @override
  String get reasonVatAddedOnTop => 'VAT was added on top of the prices.';

  @override
  String get reasonAliasProductArchived =>
      'This line used to match a product that is now archived.';

  @override
  String get lineEditorAddTitle => 'Add line';

  @override
  String get lineDescription => 'Description on receipt';

  @override
  String get linePackSize => 'Pack size';

  @override
  String get linePackSizeHint =>
      'Stock units in one purchased unit, e.g. 72 for a case of 72.';

  @override
  String get linePackSizeFromAlias =>
      'Remembered from your last purchase of this item.';

  @override
  String get lineTotalLabel => 'Line total';

  @override
  String lineArithmetic(String qty, String price, String result) {
    return '$qty × $price = $result';
  }

  @override
  String get lineArithmeticOk => 'Matches the line total.';

  @override
  String lineArithmeticMismatch(String total) {
    return 'The line total says $total. Which value is right?';
  }

  @override
  String lineUseComputedTotal(String amount) {
    return 'Line total is $amount';
  }

  @override
  String lineUseComputedUnitPrice(String amount) {
    return 'Price per unit is $amount';
  }

  @override
  String get lineWholeNumber => 'Enter a whole number greater than 0';

  @override
  String get lineProductRequired =>
      'Choose a product, create one, or skip this line.';

  @override
  String get productPickerSearch => 'Search products';

  @override
  String get productPickerSuggestions => 'Suggestions';

  @override
  String get productPickerPending => 'New products on this receipt';

  @override
  String get productPickerAll => 'All products';

  @override
  String get productPickerEmpty => 'No products found.';

  @override
  String get productPickerCreate => 'Create new product';

  @override
  String get nearMatchesTitle => 'Is it one of these?';

  @override
  String get nearMatchesMessage =>
      'These products look similar. Using one avoids a duplicate product.';

  @override
  String get nearMatchesCreateAnyway => 'Create new anyway';

  @override
  String get confirmPurchaseTitle => 'Confirm purchase';

  @override
  String get confirmLines => 'Lines';

  @override
  String get confirmExistingProducts => 'Existing products';

  @override
  String get confirmNewProducts => 'New products';

  @override
  String get confirmSkippedLines => 'Skipped lines';

  @override
  String get confirmWarningsTitle => 'Check before confirming';

  @override
  String get confirmNoWarnings => 'No warnings. The receipt adds up.';

  @override
  String get confirmBlockingTitle => 'Fix these first';

  @override
  String get confirmPurchaseAction => 'Confirm Purchase and Update Inventory';

  @override
  String get confirmFailed =>
      'The purchase was not saved and your inventory did not change. Try again.';

  @override
  String warningArithmetic(int line, String computed, String printed) {
    return 'Line $line: quantity × price is $computed, but the line total is $printed. The line total is used.';
  }

  @override
  String warningZeroPrice(int line) {
    return 'Line $line costs nothing (free goods).';
  }

  @override
  String warningSubtotal(String computed, String printed) {
    return 'Lines add up to $computed, but the printed subtotal is $printed.';
  }

  @override
  String warningTotal(String computed, String printed) {
    return 'The purchase comes to $computed, but the printed total is $printed.';
  }

  @override
  String get warningVatOnTop =>
      'VAT is added on top of the item prices and spread across their costs.';

  @override
  String get warningMissingDate => 'The receipt has no date.';

  @override
  String get warningFutureDate => 'The receipt date is in the future.';

  @override
  String get warningAmbiguousDate =>
      'The date could be read two ways. Check it.';

  @override
  String warningDuplicate(String numbers) {
    return 'This may be the same receipt as purchase $numbers.';
  }

  @override
  String get blockNoItems => 'Keep at least one item line that is not skipped.';

  @override
  String blockNoProduct(int line) {
    return 'Line $line: choose or confirm a product.';
  }

  @override
  String blockQuantity(int line) {
    return 'Line $line: enter a quantity greater than 0.';
  }

  @override
  String blockLineTotal(int line) {
    return 'Line $line: enter the line total.';
  }

  @override
  String blockPackSize(int line) {
    return 'Line $line: pack size must be at least 1.';
  }

  @override
  String get blockDiscount => 'The discount is bigger than the item lines.';

  @override
  String get purchaseSavedTitle => 'Purchase saved';

  @override
  String purchaseSavedNumber(String number) {
    return '$number · Inventory updated';
  }

  @override
  String get purchaseAlreadySaved =>
      'This receipt was already saved. Stock was not added again.';

  @override
  String get purchaseSavedLines => 'What was recorded';

  @override
  String get receiptDone => 'Done';

  @override
  String confirmErrorProductMissing(int line) {
    return 'Line $line: this product no longer exists. Choose another product.';
  }

  @override
  String confirmErrorProductArchived(int line, String name) {
    return 'Line $line: $name is archived. Choose another product.';
  }

  @override
  String confirmErrorUnit(int line, String name) {
    return 'Line $line: the unit is not one of $name\'s units. Choose the product again.';
  }

  @override
  String confirmErrorNoBaseUnit(String name) {
    return '$name has no base unit. Fix the product in Products first.';
  }

  @override
  String get confirmErrorNotRead =>
      'This receipt has not been read yet. Go back and review the items.';

  @override
  String get lineEditorGone =>
      'This line is no longer on the receipt. Go back to see the current lines.';

  @override
  String receiptFixToContinue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Fix $count items first',
      one: 'Fix 1 item first',
    );
    return '$_temp0';
  }

  @override
  String lineActions(int number) {
    return 'Actions for line $number';
  }

  @override
  String receiptFilterAttention(int count) {
    return 'To check ($count)';
  }

  @override
  String receiptFilterAll(int count) {
    return 'All ($count)';
  }

  @override
  String get receiptAllChecked => 'Every line is checked. Tap All to see them.';

  @override
  String receiptAcceptSuggestions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Use $count suggested products',
      one: 'Use 1 suggested product',
    );
    return '$_temp0';
  }

  @override
  String receiptSuggestionsAccepted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count suggestions used',
      one: '1 suggestion used',
    );
    return '$_temp0';
  }

  @override
  String get confirmCheckingDuplicates => 'Checking for duplicate receipts…';

  @override
  String get confirmSaving => 'Saving…';

  @override
  String get receiptDraftNotRead => 'Not read yet';

  @override
  String get receiptDraftNoSupplier => 'Supplier not set';

  @override
  String receiptDraftSummary(int count, String amount) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items · $amount',
      one: '1 item · $amount',
    );
    return '$_temp0';
  }

  @override
  String get receiptSupplierHint => 'Type a supplier name';

  @override
  String receiptSupplierUseTyped(String name) {
    return 'Use “$name”';
  }

  @override
  String get receiptSupplierLeaveBlank => 'Leave blank';

  @override
  String get receiptSupplierSavedList => 'Saved suppliers';

  @override
  String get receiptSupplierSavedBadge => 'Saved';

  @override
  String purchaseSavedLineAdded(int qty) {
    return 'Added $qty to stock';
  }

  @override
  String get receiptMatchingProducts => 'Matching products…';

  @override
  String get confirmStockUnits => 'Stock units added';
}
