// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Filipino Pilipino (`fil`).
class AppLocalizationsFil extends AppLocalizations {
  AppLocalizationsFil([String locale = 'fil']) : super(locale);

  @override
  String get appTitle => 'Tindify';

  @override
  String get tagline => 'Your Store. Smarter.';

  @override
  String get navBenta => 'Benta';

  @override
  String get navProdukto => 'Produkto';

  @override
  String get navUtang => 'Utang';

  @override
  String get navKita => 'Kita';

  @override
  String get navMore => 'Iba pa';

  @override
  String get onboardingTitle => 'I-set up ang tindahan mo';

  @override
  String get storeName => 'Pangalan ng tindahan';

  @override
  String get ownerName => 'Pangalan ng may-ari';

  @override
  String get address => 'Address (opsyonal)';

  @override
  String get openingCash => 'Pera sa kaha ngayon';

  @override
  String get lowStockThreshold =>
      'Paalalahanan ako kapag ang stock ng produkto ay umabot sa';

  @override
  String get startUsingTindify => 'Simulan ang Tindify';

  @override
  String get requiredField => 'Kailangan ito';

  @override
  String get invalidAmount => 'Maglagay ng tamang halaga';

  @override
  String get invalidNumber => 'Maglagay ng buong numero';

  @override
  String get save => 'I-save';

  @override
  String get cancel => 'Kanselahin';

  @override
  String get add => 'Idagdag';

  @override
  String get close => 'Isara';

  @override
  String get ok => 'OK';

  @override
  String get delete => 'Burahin';

  @override
  String get archive => 'I-archive';

  @override
  String get archiveProduct => 'I-archive ang produkto';

  @override
  String get archiveCustomer => 'I-archive ang suki';

  @override
  String get search => 'Hanapin';

  @override
  String get products => 'Produkto';

  @override
  String get categories => 'Mga kategorya';

  @override
  String get addProduct => 'Magdagdag ng produkto';

  @override
  String get edit => 'I-edit';

  @override
  String get editProduct => 'I-edit ang produkto';

  @override
  String get editCustomer => 'I-edit ang suki';

  @override
  String get addCategory => 'Magdagdag ng kategorya';

  @override
  String get productName => 'Pangalan ng produkto';

  @override
  String get category => 'Kategorya';

  @override
  String get noCategory => 'Walang kategorya';

  @override
  String get sku => 'SKU (opsyonal)';

  @override
  String get baseUnit => 'Pangunahing unit';

  @override
  String basePrice(String unit) {
    return 'Presyo bawat $unit';
  }

  @override
  String get barcode => 'Barcode (opsyonal)';

  @override
  String get shareReceipt => 'I-share ang resibo';

  @override
  String referenceCost(String unit) {
    return 'Puhunan bawat $unit';
  }

  @override
  String referenceCostQty(String unit) {
    return 'Ilan ang sakop ng puhunang ito ($unit)';
  }

  @override
  String get lowStockForProduct =>
      'Paalalahanan ako kapag ang stock ay umabot sa';

  @override
  String openingStockQty(String unit) {
    return 'Stock na hawak ngayon ($unit)';
  }

  @override
  String get openingStockCost => 'Kabuuang puhunan ng stock na hawak';

  @override
  String get extraUnit => 'Binebenta rin bilang (pack, kahon…)';

  @override
  String unitFactor(String unit) {
    return 'Ilan sa isang pack ($unit)';
  }

  @override
  String get unitPrice => 'Presyo bawat unit';

  @override
  String get allowsFraction => 'Puwedeng tingi';

  @override
  String get defaultSaleUnit => 'Karaniwang unit ng benta';

  @override
  String get noProducts => 'Wala pang produkto';

  @override
  String get inventory => 'Imbentaryo';

  @override
  String get suppliers => 'Mga supplier';

  @override
  String get units => 'Mga unit';

  @override
  String get addUnit => 'Magdagdag ng unit';

  @override
  String get unitSymbol => 'Simbolo';

  @override
  String get rebuildCaches => 'I-rebuild ang cache';

  @override
  String get rebuildCachesHint =>
      'Kuwentahin ulit ang stock, halaga ng imbentaryo at utang mula sa mga talaan';

  @override
  String get rebuildDone => 'Na-rebuild na ang cache mula sa mga talaan';

  @override
  String get addSupplier => 'Magdagdag ng supplier';

  @override
  String get supplier => 'Supplier';

  @override
  String get restock => 'Mag-restock';

  @override
  String get adjustStock => 'Ayusin ang stock';

  @override
  String get stockCount => 'Bilang ng stock';

  @override
  String get reason => 'Dahilan';

  @override
  String get quantity => 'Dami';

  @override
  String get totalCost => 'Kabuuang puhunan';

  @override
  String get paymentMethod => 'Paraan ng bayad';

  @override
  String get supplierRef => 'Supplier / reference (opsyonal)';

  @override
  String get movements => 'Galaw ng stock';

  @override
  String get lowStock => 'Paubos na';

  @override
  String get outOfStock => 'Ubos na';

  @override
  String get inStock => 'May stock';

  @override
  String get onHand => 'Hawak';

  @override
  String get pos => 'Benta';

  @override
  String get cart => 'Cart';

  @override
  String get cartEmpty => 'Walang laman ang cart';

  @override
  String get clearCart => 'I-clear ang cart';

  @override
  String get orderDiscount => 'Discount';

  @override
  String get lineDiscount => 'Discount sa item';

  @override
  String get total => 'Kabuuan';

  @override
  String get subtotal => 'Subtotal';

  @override
  String get checkout => 'Bayaran';

  @override
  String get paymentTitle => 'Bayad';

  @override
  String get addPayment => 'Magdagdag ng bayad';

  @override
  String get cashTendered => 'Perang ibinigay';

  @override
  String get change => 'Sukli';

  @override
  String get completeSale => 'Tapusin ang benta';

  @override
  String get customer => 'Suki';

  @override
  String get walkIn => 'Walk-in';

  @override
  String get utang => 'Utang';

  @override
  String get cash => 'Cash';

  @override
  String saleComplete(String receipt) {
    return 'Na-save ang benta $receipt';
  }

  @override
  String get insufficientStockConfirm => 'Kulang ang stock. Ibenta pa rin?';

  @override
  String get creditLimitConfirm =>
      'Lampas na ito sa limit ng utang ng suki. Ituloy?';

  @override
  String get pricesChanged => 'Nagbago ang presyo. Na-update ang cart.';

  @override
  String get sellAnyway => 'Ibenta pa rin';

  @override
  String get sales => 'Benta';

  @override
  String get salesHistory => 'Mga nakaraang benta';

  @override
  String get receipt => 'Resibo';

  @override
  String get items => 'Mga item';

  @override
  String get returnSale => 'Ibalik ang item';

  @override
  String get returnReason => 'Dahilan ng pagbalik';

  @override
  String get restockLine => 'Ibalik sa stock';

  @override
  String get discardLine => 'Itapon';

  @override
  String get refundMethod => 'Paraan ng refund';

  @override
  String get confirmReturn => 'Kumpirmahin ang balik';

  @override
  String get returnedQty => 'Dami ng ibinalik';

  @override
  String get customers => 'Mga suki';

  @override
  String get addCustomer => 'Magdagdag ng suki';

  @override
  String get customerName => 'Pangalan ng suki';

  @override
  String get contact => 'Contact (opsyonal)';

  @override
  String get creditLimit => 'Limit ng utang';

  @override
  String get openingBalance => 'Dati na nilang utang';

  @override
  String get balance => 'Balanse';

  @override
  String get noCustomers => 'Wala pang suki';

  @override
  String get ledger => 'Talaan';

  @override
  String get collectPayment => 'Maningil';

  @override
  String get adjustment => 'Adjustment';

  @override
  String get amount => 'Halaga';

  @override
  String get note => 'Tala';

  @override
  String get charge => 'Inutang';

  @override
  String get ledgerPayment => 'Bayad';

  @override
  String get returnEntry => 'Balik';

  @override
  String get openingBalanceEntry => 'Dating utang';

  @override
  String get expenses => 'Gastos';

  @override
  String get addExpense => 'Magdagdag ng gastos';

  @override
  String get description => 'Paglalarawan';

  @override
  String get voidExpense => 'I-void ang gastos';

  @override
  String get voidAction => 'I-void';

  @override
  String get voided => 'Na-void';

  @override
  String get noExpenses => 'Wala pang gastos';

  @override
  String get cashDrawer => 'Kaha';

  @override
  String get openSession => 'Buksan ang kaha';

  @override
  String get noOpenSession => 'Walang bukas na kaha';

  @override
  String get expectedCash => 'Dapat na pera';

  @override
  String get openingCashLabel => 'Panimulang pera';

  @override
  String get cashIn => 'Dagdag pera';

  @override
  String get withdrawal => 'Kinuhang pera';

  @override
  String get closeDrawer => 'Isara ang kaha';

  @override
  String get countedCash => 'Nabilang na pera';

  @override
  String get discrepancy => 'Kulang/sobra';

  @override
  String get closeSession => 'Isara ang kaha';

  @override
  String get closedSessions => 'Mga saradong kaha';

  @override
  String get autoOpened => 'Awtomatikong nagbukas ng bagong kaha';

  @override
  String get reports => 'Ulat';

  @override
  String get dashboard => 'Kita';

  @override
  String get netSales => 'Benta (net)';

  @override
  String get grossSales => 'Kabuuang benta';

  @override
  String get discounts => 'Mga discount';

  @override
  String get returns => 'Mga balik';

  @override
  String get cogs => 'Puhunan ng nabenta';

  @override
  String get grossProfit => 'Kita bago gastos';

  @override
  String get operatingExpenses => 'Gastos sa tindahan';

  @override
  String get inventoryLosses => 'Lugi sa imbentaryo';

  @override
  String get estimatedNetProfit => 'Tantiyang malinis na kita';

  @override
  String get transactions => 'Mga transaksyon';

  @override
  String get cashCollected => 'Perang nakolekta';

  @override
  String get receivables => 'Utang sa iyo';

  @override
  String get inventoryValue => 'Halaga ng imbentaryo';

  @override
  String get bestSellers => 'Pinakamabenta';

  @override
  String get day => 'Ngayon';

  @override
  String get week => 'Linggo';

  @override
  String get month => 'Buwan';

  @override
  String get settings => 'Settings';

  @override
  String get allowNegativeStock => 'Payagan ang negatibong stock';

  @override
  String get allowNegativeStockHint =>
      'Puwedeng magbenta kahit kulang ang stock, basta kumpirmahin';

  @override
  String get pin => 'PIN';

  @override
  String get confirmPin => 'Ulitin ang PIN';

  @override
  String get pinSetup => 'Mag-set ng PIN';

  @override
  String get pinDisable => 'Tanggalin ang PIN';

  @override
  String get pinHint =>
      '4 hanggang 6 na numero. Hihingin bago magbura o magbago ng mahalagang data.';

  @override
  String get enterPin => 'Ilagay ang PIN';

  @override
  String get incorrectPin => 'Mali ang PIN';

  @override
  String get pinMismatch => 'Hindi magkapareho ang PIN';

  @override
  String get pinEnabled => 'Naka-on ang PIN';

  @override
  String get pinDisabled => 'Naka-off ang PIN';

  @override
  String get unlock => 'Buksan';

  @override
  String get restoreConfirmTitle => 'I-restore ang backup na ito?';

  @override
  String restoreConfirmMessage(String store, String date) {
    return 'Tindahan: $store\nGinawa: $date\n\nIba-backup muna ang kasalukuyang data, saka papalitan. I-restart ang app pagkatapos mag-restore.';
  }

  @override
  String get restoreStaged =>
      'Tinanggap ang backup. I-restart ang app para magamit ang na-restore na data.';

  @override
  String get exportBackupDone => 'Na-export ang backup';

  @override
  String get restoreInvalid => 'Hindi tamang backup file';

  @override
  String get backupPrivateWarning =>
      'Nakikita sa backup ang pangalan ng mga suki at ang utang nila. Itago nang maayos ang file.';

  @override
  String get backup => 'Backup at restore';

  @override
  String get exportBackup => 'I-export ang backup';

  @override
  String get exportCsv => 'I-export ang CSV';

  @override
  String get exportCsvDone => 'Na-export ang CSV';

  @override
  String get restoreBackup => 'I-restore ang backup';

  @override
  String get backupNotImplemented => 'Wala pang backup sa bersyong ito';

  @override
  String get noData => 'Wala pang data';

  @override
  String get more => 'Iba pa';

  @override
  String get navHome => 'Home';

  @override
  String get navReports => 'Ulat';

  @override
  String get loading => 'Naglo-load';

  @override
  String get errorGeneric => 'May nangyaring mali. Subukan ulit.';

  @override
  String get skip => 'Laktawan';

  @override
  String get next => 'Susunod';

  @override
  String get getStarted => 'Magsimula';

  @override
  String get introTitle1 => 'Madaling patakbuhin ang tindahan';

  @override
  String get introBody1 => 'Benta, stock, utang at iba pa, nasa iisang app na.';

  @override
  String get introTitle2 => 'Bantayan ang benta at stock';

  @override
  String get introBody2 =>
      'Alamin kung ano ang mabenta, ano ang paubos, at kailan mag-restock.';

  @override
  String get introTitle3 => 'Listahan ng utang';

  @override
  String get introBody3 =>
      'Ilista ang inutang ng mga suki, tanggapin ang bayad, at alamin palagi kung sino ang may utang at magkano.';

  @override
  String introPage(int current, int total) {
    return 'Pahina $current ng $total';
  }

  @override
  String get setupSubtitle => 'Ilang detalye lang at puwede ka nang magbenta.';

  @override
  String get featureSellFaster => 'Mas mabilis magbenta';

  @override
  String get featureTrackInventory => 'Bantayan ang stock';

  @override
  String get featureManageUtang => 'Ilista ang utang';

  @override
  String get quickAccess => 'Mabilisang puntahan';

  @override
  String get todaysSummary => 'Buod';

  @override
  String get lowStockAlerts => 'Paalala sa stock';

  @override
  String get utangTitle => 'Utang';

  @override
  String get utangSubtitle => 'Sino ang may utang, at magkano';

  @override
  String get searchCustomer => 'Hanapin ang suki…';

  @override
  String filterAll(int count) {
    return 'Lahat ($count)';
  }

  @override
  String filterWithBalance(int count) {
    return 'May utang ($count)';
  }

  @override
  String filterSettled(int count) {
    return 'Bayad na ($count)';
  }

  @override
  String limitLabel(String amount) {
    return 'Limit: $amount';
  }

  @override
  String get noLimit => 'Walang limit ng utang';

  @override
  String get settled => 'Bayad na';

  @override
  String get outstanding => 'Natitirang utang';

  @override
  String get noCustomersMatch => 'Walang suking tugma sa hinanap mo';

  @override
  String get customerAccount => 'Account ng suki';

  @override
  String get totalPurchases => 'Kabuuang inutang';

  @override
  String get totalPayments => 'Kabuuang bayad';

  @override
  String get availableCredit => 'Puwede pang utangin';

  @override
  String get recordPurchase => 'Ilista ang utang';

  @override
  String get recordPayment => 'Ilista ang bayad';

  @override
  String get statement => 'Statement';

  @override
  String get transactionHistory => 'Mga transaksyon';

  @override
  String get currentBalance => 'Kasalukuyang utang';

  @override
  String get filterPurchases => 'Inutang';

  @override
  String get filterPayments => 'Bayad';

  @override
  String itemsSummary(int count, String names) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count item',
    );
    return '$_temp0 ($names)';
  }

  @override
  String get phoneNumber => 'Numero ng telepono';

  @override
  String get fullName => 'Buong pangalan';

  @override
  String get notesOptional => 'Tala (opsyonal)';

  @override
  String get recordCreditPurchase => 'Ilista ang utang';

  @override
  String get addItems => 'Magdagdag ng item';

  @override
  String get searchProduct => 'Hanapin ang produkto…';

  @override
  String get totalUtang => 'Kabuuang utang';

  @override
  String get saveCreditPurchase => 'I-save ang utang';

  @override
  String get noItemsYet => 'Maghanap at pindutin ang produkto para idagdag.';

  @override
  String creditPurchaseSaved(String receipt) {
    return 'Na-save ang utang $receipt';
  }

  @override
  String get remove => 'Tanggalin';

  @override
  String get increase => 'Dagdagan';

  @override
  String get decrease => 'Bawasan';

  @override
  String get noCreditMethod =>
      'Hindi available ang utang bilang paraan ng bayad.';

  @override
  String get paymentAmount => 'Halaga ng bayad';

  @override
  String get payFullBalance => 'Bayaran lahat';

  @override
  String get previousBalance => 'Dating utang';

  @override
  String get remainingBalance => 'Natitirang utang';

  @override
  String get savePayment => 'I-save ang bayad';

  @override
  String get paymentSaved => 'Na-save ang bayad';

  @override
  String get amountExceedsBalance =>
      'Mas malaki ang halaga kaysa sa natitirang utang';

  @override
  String get amountMustBePositive => 'Maglagay ng halagang higit sa zero';

  @override
  String get noBalanceToCollect => 'Walang utang ang suking ito.';

  @override
  String get customerStatement => 'Statement ng suki';

  @override
  String get dateRange => 'Petsa mula–hanggang';

  @override
  String get dateLabel => 'Petsa';

  @override
  String get shareStatement => 'I-share';

  @override
  String get noTransactionsInRange => 'Walang transaksyon sa panahong ito';

  @override
  String get closingBalance => 'Huling balanse';

  @override
  String get changeDue => 'Sukli';

  @override
  String get amountShort => 'Kulang na bayad';

  @override
  String get tapToAddHint =>
      'Pindutin para magdagdag ng isa · pindutin nang matagal para ilagay ang dami';

  @override
  String get customerSaved => 'Na-save ang suki';

  @override
  String get selectedMethod => 'Napili';

  @override
  String get creditLimitLabel => 'Limit ng utang';

  @override
  String get newBalance => 'Bagong balanse';

  @override
  String get statementOpening => 'Simulang balanse';

  @override
  String get pricingSection => 'Presyo at kita';

  @override
  String get defaultProfitPercent => 'Karaniwang porsyento ng tubo';

  @override
  String get defaultProfitHint =>
      'Ginagamit para magmungkahi ng presyo mula sa puhunan ng bawat produkto.';

  @override
  String get pricingExample => 'Halimbawa';

  @override
  String get purchaseCost => 'Puhunan';

  @override
  String get profitPercentage => 'Porsyento ng tubo';

  @override
  String get estimatedProfit => 'Tantiyang tubo';

  @override
  String get suggestedSellingPrice => 'Mungkahing presyo';

  @override
  String get profitSaved => 'Na-save ang karaniwang porsyento ng tubo';

  @override
  String get profitErrorEmpty => 'Maglagay ng porsyento';

  @override
  String get profitErrorInvalid => 'Maglagay ng numero, gaya ng 3 o 2.5';

  @override
  String get profitErrorNegative => 'Hindi puwedeng negatibo ang porsyento';

  @override
  String get profitErrorDecimals => 'Hanggang 2 decimal lang';

  @override
  String get profitErrorTooHigh => '1000% ang pinakamataas';

  @override
  String get productProfitPercent => 'Tubo % (produktong ito)';

  @override
  String productProfitHint(String percent) {
    return 'Kapag blangko, gagamitin ang karaniwan ng tindahan ($percent%)';
  }

  @override
  String get useSuggestedPrice => 'Gamitin ito';

  @override
  String suggestedPriceLine(String price, String profit, String percent) {
    return 'Mungkahi $price · tubo $profit ($percent%)';
  }

  @override
  String get suggestedPriceNeedsCost =>
      'Ilagay ang puhunan para makakuha ng mungkahing presyo';

  @override
  String get exportPdf => 'I-export ang PDF';

  @override
  String get date => 'Petsa';

  @override
  String get required => 'Kailangan';

  @override
  String get selected => 'Napili';

  @override
  String availableAmount(String amount) {
    return 'Puwede pa: $amount';
  }

  @override
  String get discount => 'Discount';

  @override
  String get bannerSubtitle => 'Benta, stock, utang at iba pa, hawak mo.';

  @override
  String get productsSubtitle => 'Ayusin ang produkto, presyo, at stock';

  @override
  String get noProductsMatch => 'Walang tugmang produkto';

  @override
  String get currentOrder => 'Order';

  @override
  String get orderEmpty =>
      'Wala pang item. Pindutin ang produkto para idagdag.';

  @override
  String get addDiscount => 'Lagyan ng discount';

  @override
  String discountAmount(String amount) {
    return 'Discount: $amount';
  }

  @override
  String get showOrder => 'Ipakita ang order';

  @override
  String get hideOrder => 'Itago ang order';

  @override
  String get splitPayment => 'Hatiin ang bayad';

  @override
  String get singlePayment => 'Isang bayad';

  @override
  String get quickCash => 'Mabilisang halaga';

  @override
  String get scanBarcode => 'I-scan ang barcode';

  @override
  String get flashlight => 'Flashlight';

  @override
  String get pointCameraAtBarcode => 'Itapat ang camera sa barcode';

  @override
  String get cameraPermissionDenied =>
      'Naka-off ang camera. Payagan ito sa Settings para maka-scan ng barcode.';

  @override
  String get cameraUnavailable =>
      'Hindi mabuksan ang camera. Tingnan ang permiso o subukan ang gallery.';

  @override
  String noProductForBarcode(String code) {
    return 'Walang produktong may barcode na $code';
  }

  @override
  String get discardChangesTitle => 'Itapon ang mga binago?';

  @override
  String get discardChangesMessage => 'Mawawala ang mga inilagay mo rito.';

  @override
  String get discard => 'Itapon';

  @override
  String get keepEditing => 'Ituloy ang pag-edit';

  @override
  String get moreDetails => 'Iba pang detalye';

  @override
  String get moreDetailsHint =>
      'Kategorya, SKU, unit, tubo %, paalala sa stock, pack';

  @override
  String get referenceCostQtyHint =>
      'Binili nang naka-pack? Ilagay sa itaas ang presyo ng pack at dito ang bilang ng piraso.';

  @override
  String get openingStockCostHint =>
      'Iwanang blangko para gamitin ang puhunan × stock';

  @override
  String get unitNone => 'Wala nang ibang paraan ng benta';

  @override
  String get extraUnitPick => 'Unit';

  @override
  String get fixFieldsAbove => 'Tingnan ang mga naka-highlight';

  @override
  String get undo => 'I-undo';

  @override
  String get cartCleared => 'Na-clear ang order';

  @override
  String get gettingStartedTitle => 'Ihanda ang tindahan mo';

  @override
  String get gettingStartedSubtitle => 'Dalawang hakbang bago ang unang benta.';

  @override
  String get stepAddProduct => 'Idagdag ang unang produkto';

  @override
  String get stepAddProductHint =>
      'Pangalan, puhunan at presyo lang, puwede ka nang magbenta.';

  @override
  String get stepFirstSale => 'Gawin ang unang benta';

  @override
  String get stepFirstSaleHint =>
      'Buksan ang Benta, pindutin ang produkto, tapos Bayaran.';

  @override
  String get stepAddCustomer => 'Magdagdag ng suking umuutang';

  @override
  String get stepAddCustomerHint =>
      'Opsyonal. Alamin kung sino ang may utang at magkano.';

  @override
  String get stepDone => 'Tapos na';

  @override
  String get noProductsToSell =>
      'Magdagdag muna ng produkto, saka ito lalabas dito para ibenta.';

  @override
  String get retry => 'Subukan ulit';

  @override
  String get language => 'Wika';

  @override
  String get languageSystem => 'Kapareho ng phone';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageFilipino => 'Filipino';

  @override
  String get seeFullReport => 'Tingnan ang buong ulat';

  @override
  String salesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count benta',
    );
    return '$_temp0';
  }

  @override
  String grossProfitLine(String amount) {
    return 'Kita bago gastos $amount';
  }

  @override
  String get reportSales => 'Benta';

  @override
  String get reportProfit => 'Kita';

  @override
  String get reportMoney => 'Pera at stock';

  @override
  String get saleSavedTitle => 'Naitala ang benta';

  @override
  String receiptNumber(String receipt) {
    return 'Resibo $receipt';
  }

  @override
  String get giveChange => 'Ibigay ang sukli';

  @override
  String get newSale => 'Bagong benta';

  @override
  String get viewReceipt => 'Tingnan ang resibo';

  @override
  String get noChangeDue => 'Sakto ang bayad, walang sukli';

  @override
  String get product => 'Produkto';

  @override
  String itemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count item',
    );
    return '$_temp0';
  }

  @override
  String get appearance => 'Itsura';

  @override
  String get themeLight => 'Maliwanag';

  @override
  String get themeDark => 'Madilim';

  @override
  String get returnDisposition => 'Saan mapupunta ang ibinalik';

  @override
  String get scanReceipt => 'I-scan ang Resibo ng Supplier';

  @override
  String get receiptTipsTitle => 'Mga tip para sa malinaw na larawan ng resibo';

  @override
  String get receiptTipFlat =>
      'Ilagay ang resibo sa patag at madilim na ibabaw.';

  @override
  String get receiptTipLight =>
      'Gumamit ng maliwanag at pantay na ilaw at iwasan ang anino.';

  @override
  String get receiptTipFrame => 'Isama ang buong resibo sa kuha.';

  @override
  String get takeReceiptPhoto => 'Kumuha ng larawan';

  @override
  String get chooseReceiptPhoto => 'Pumili mula sa gallery';

  @override
  String get unfinishedScans => 'Hindi natapos na scan';

  @override
  String get discardScanConfirmTitle => 'Itapon ang scan na ito?';

  @override
  String get discardScanConfirmMessage =>
      'Buburahin ang larawan at draft na data.';

  @override
  String get retake => 'Kumuha ulit';

  @override
  String get continueLabel => 'Magpatuloy';

  @override
  String get receiptPreviewTitle => 'Tingnan ang resibo';

  @override
  String get receiptImageMissing =>
      'Kulang ang larawan ng resibo. Kumuha ulit.';

  @override
  String get receiptImageLoadFailed =>
      'Hindi mabuksan ang larawan ng resibo. Kumuha ulit.';

  @override
  String get cropReceiptFailed => 'Hindi ma-edit ang larawan. Subukan ulit.';

  @override
  String get receiptCaptureFailed => 'Hindi makuha ang resibo. Subukan ulit.';

  @override
  String get receiptProcessingTitle => 'Binabasa ang resibo';

  @override
  String get readingReceipt => 'Binabasa ang resibo…';

  @override
  String get receiptUnreadableTitle => 'Hindi mabasa ang larawan';

  @override
  String get receiptUnreadableMessage =>
      'Kulang ang teksto o halaga na nakita. Kumuha ulit ng resibo sa patag na ibabaw na may maliwanag na ilaw.';

  @override
  String get receiptOcrFailedTitle => 'Hindi nabasa ang resibo';

  @override
  String get receiptOcrFailedMessage =>
      'May nangyaring problema habang binabasa ang larawan. Subukan ulit o kumuha ulit ng larawan.';

  @override
  String get saveOcrDump => 'I-save ang OCR dump';

  @override
  String ocrDumpSaved(String path) {
    return 'Na-save ang OCR dump: $path';
  }

  @override
  String get ocrDumpFailed => 'Hindi ma-save ang OCR dump.';

  @override
  String get cameraPermissionNeeded =>
      'Kailangan ang permiso sa camera para makakuha ng larawan ng resibo.';

  @override
  String get openSettings => 'Buksan ang settings';

  @override
  String get receiptReviewTitle => 'Suriin ang resibo';

  @override
  String get receiptSupplierName => 'Pangalan ng supplier';

  @override
  String get receiptNumberLabel => 'Numero ng resibo o invoice';

  @override
  String get receiptDateLabel => 'Petsa ng resibo';

  @override
  String get receiptDateInvalid => 'Gamitin ang ayos na YYYY-MM-DD';

  @override
  String get receiptPhoto => 'Larawan ng resibo';

  @override
  String get receiptTapToEnlarge => 'I-tap para palakihin';

  @override
  String get receiptItemsTitle => 'Mga item';

  @override
  String get receiptNoLines =>
      'Walang nakitang item. Idagdag ito nang mano-mano o kumuha ulit ng larawan.';

  @override
  String get receiptAddLine => 'Magdagdag ng linya';

  @override
  String get receiptTotalsTitle => 'Mga kabuuan';

  @override
  String get receiptPrintedSubtotal => 'Nakalimbag na subtotal';

  @override
  String get receiptPrintedDiscount => 'Discount';

  @override
  String get receiptPrintedTax => 'VAT / buwis';

  @override
  String get receiptPrintedTotal => 'Nakalimbag na kabuuan';

  @override
  String get receiptComputedTotal => 'Kabuuan ng mga linya';

  @override
  String get receiptPurchaseAmount => 'Halaga ng binili';

  @override
  String get receiptVatOnTop => 'Idinagdag ang VAT sa ibabaw ng presyo';

  @override
  String get receiptVatOnTopHint =>
      'I-on lang kung ang kabuuan ay presyo ng mga item dagdag ang VAT. Idadagdag ang VAT sa puhunan ng mga item.';

  @override
  String get receiptReviewAndConfirm => 'Suriin at kumpirmahin';

  @override
  String get receiptValueMissing => 'Kulang';

  @override
  String get receiptValueComputed => 'Kinuwenta';

  @override
  String receiptValueEdit(String field) {
    return 'I-edit ang $field';
  }

  @override
  String get receiptDraftUnreadable =>
      'Hindi mabasa ang naka-save na scan na ito. Itapon ito at mag-scan ulit.';

  @override
  String get receiptScanClosed => 'Tapos na ang scan na ito.';

  @override
  String get lineStatusMatched => 'Tugma';

  @override
  String get lineStatusNeedsReview => 'Kailangang suriin';

  @override
  String get lineStatusUnmatched => 'Walang katugma';

  @override
  String get lineStatusManual => 'Itinama mo';

  @override
  String get lineStatusSkipped => 'Nilaktawan';

  @override
  String get lineNoProduct => 'Wala pang produkto';

  @override
  String lineNewProduct(String name) {
    return 'Bagong produkto: $name';
  }

  @override
  String lineSuggestedProduct(String name) {
    return 'Mungkahi: $name';
  }

  @override
  String lineStock(String qty, int pack, String stock) {
    return '$qty × $pack = $stock unit sa stock';
  }

  @override
  String lineCostPerUnit(String amount) {
    return '$amount bawat unit sa stock';
  }

  @override
  String lineNumber(int number) {
    return 'Linya $number';
  }

  @override
  String get lineEdit => 'I-edit ang linya';

  @override
  String get lineChooseProduct => 'Pumili ng produkto';

  @override
  String get lineConfirmSuggestion => 'Gamitin ang mungkahing produkto';

  @override
  String get lineCreateProduct => 'Gumawa ng produkto';

  @override
  String get lineSkip => 'Laktawan (hindi imbentaryo)';

  @override
  String get lineUnskip => 'Isama sa imbentaryo';

  @override
  String get lineRemove => 'Tanggalin (mali ng pagbasa)';

  @override
  String get lineRemoved => 'Natanggal ang linya';

  @override
  String get lineReasonsTitle => 'Bakit kailangang tingnan ang linyang ito';

  @override
  String get lineReasonsNone => 'Walang kailangang tingnan sa linyang ito.';

  @override
  String get reasonArithmeticMismatch =>
      'Hindi tugma ang dami × presyo sa kabuuan ng linya.';

  @override
  String get reasonDerivedValue =>
      'May halagang kinuwenta mula sa ibang numero, hindi nabasa sa resibo.';

  @override
  String get reasonMissingQuantity => 'Hindi mabasa ang dami.';

  @override
  String get reasonMissingUnitPrice => 'Hindi mabasa ang presyo bawat unit.';

  @override
  String get reasonMissingLineTotal => 'Hindi mabasa ang kabuuan ng linya.';

  @override
  String get reasonLowOcrConfidence =>
      'Malabo ang pagkabasa. Ihambing sa larawan.';

  @override
  String get reasonNormalizedDigits =>
      'Binasa bilang numero ang mga titik na kamukha ng numero (halimbawa O bilang 0).';

  @override
  String get reasonFuzzyMatch =>
      'Hula lang ang produkto mula sa kahawig na pangalan. Kumpirmahin o palitan.';

  @override
  String get reasonMultipleCandidates =>
      'Maraming produktong magkakahawig. Piliin ang tama.';

  @override
  String get reasonUnmatched =>
      'Walang produktong tugma sa linyang ito. Pumili o gumawa, o laktawan ito.';

  @override
  String get reasonZeroPrice => 'Zero ang kabuuan ng linya (libreng produkto).';

  @override
  String get reasonAmbiguousDate =>
      'Dalawa ang puwedeng basa sa petsa. Binasa ito na buwan muna.';

  @override
  String get reasonFutureDate => 'Nasa hinaharap ang petsa ng resibo.';

  @override
  String get reasonMissingDate => 'Hindi mabasa ang petsa ng resibo.';

  @override
  String get reasonTotalMismatch =>
      'Hindi tugma ang suma ng mga linya sa nakalimbag na kabuuan.';

  @override
  String get reasonPossibleDuplicate => 'Baka naka-save na ang resibong ito.';

  @override
  String get reasonVatAddedOnTop => 'Idinagdag ang VAT sa ibabaw ng presyo.';

  @override
  String get reasonAliasProductArchived =>
      'Dating tugma ang linyang ito sa produktong naka-archive na.';

  @override
  String get lineEditorAddTitle => 'Magdagdag ng linya';

  @override
  String get lineDescription => 'Paglalarawan sa resibo';

  @override
  String get linePackSize => 'Laman bawat binili';

  @override
  String get linePackSizeHint =>
      'Ilang unit sa stock ang isang binili, hal. 72 para sa kahon na may 72.';

  @override
  String get linePackSizeFromAlias =>
      'Natandaan mula sa huli mong bili ng item na ito.';

  @override
  String get lineTotalLabel => 'Kabuuan ng linya';

  @override
  String lineArithmetic(String qty, String price, String result) {
    return '$qty × $price = $result';
  }

  @override
  String get lineArithmeticOk => 'Tugma sa kabuuan ng linya.';

  @override
  String lineArithmeticMismatch(String total) {
    return '$total ang nakasulat na kabuuan. Alin ang tama?';
  }

  @override
  String lineUseComputedTotal(String amount) {
    return 'Ang kabuuan ay $amount';
  }

  @override
  String lineUseComputedUnitPrice(String amount) {
    return 'Ang presyo bawat unit ay $amount';
  }

  @override
  String get lineWholeNumber => 'Maglagay ng buong bilang na higit sa 0';

  @override
  String get lineProductRequired =>
      'Pumili o gumawa ng produkto, o laktawan ang linyang ito.';

  @override
  String get productPickerSearch => 'Maghanap ng produkto';

  @override
  String get productPickerSuggestions => 'Mga mungkahi';

  @override
  String get productPickerPending => 'Mga bagong produkto sa resibong ito';

  @override
  String get productPickerAll => 'Lahat ng produkto';

  @override
  String get productPickerEmpty => 'Walang nahanap na produkto.';

  @override
  String get productPickerCreate => 'Gumawa ng bagong produkto';

  @override
  String get nearMatchesTitle => 'Isa ba ito sa mga ito?';

  @override
  String get nearMatchesMessage =>
      'Kahawig ng mga produktong ito. Gamitin ang isa para walang dobleng produkto.';

  @override
  String get nearMatchesCreateAnyway => 'Gumawa pa rin ng bago';

  @override
  String get confirmPurchaseTitle => 'Kumpirmahin ang pagbili';

  @override
  String get confirmLines => 'Mga linya';

  @override
  String get confirmExistingProducts => 'Mga dati nang produkto';

  @override
  String get confirmNewProducts => 'Mga bagong produkto';

  @override
  String get confirmSkippedLines => 'Mga nilaktawang linya';

  @override
  String get confirmWarningsTitle => 'Tingnan bago kumpirmahin';

  @override
  String get confirmNoWarnings => 'Walang babala. Tugma ang resibo.';

  @override
  String get confirmBlockingTitle => 'Ayusin muna ang mga ito';

  @override
  String get confirmPurchaseAction =>
      'Kumpirmahin ang Pagbili at I-update ang Imbentaryo';

  @override
  String get confirmFailed =>
      'Hindi na-save ang pagbili at walang nagbago sa imbentaryo. Subukan ulit.';

  @override
  String warningArithmetic(int line, String computed, String printed) {
    return 'Linya $line: $computed ang dami × presyo, pero $printed ang kabuuan ng linya. Ang kabuuan ng linya ang gagamitin.';
  }

  @override
  String warningZeroPrice(int line) {
    return 'Walang bayad ang linya $line (libre).';
  }

  @override
  String warningSubtotal(String computed, String printed) {
    return '$computed ang suma ng mga linya, pero $printed ang nakalimbag na subtotal.';
  }

  @override
  String warningTotal(String computed, String printed) {
    return '$computed ang halaga ng binili, pero $printed ang nakalimbag na kabuuan.';
  }

  @override
  String get warningVatOnTop =>
      'Idinagdag ang VAT sa presyo ng mga item at hinati sa kanilang puhunan.';

  @override
  String get warningMissingDate => 'Walang petsa ang resibo.';

  @override
  String get warningFutureDate => 'Nasa hinaharap ang petsa ng resibo.';

  @override
  String get warningAmbiguousDate =>
      'Dalawa ang puwedeng basa sa petsa. Tingnan ito.';

  @override
  String warningDuplicate(String numbers) {
    return 'Baka pareho ang resibong ito sa pagbiling $numbers.';
  }

  @override
  String get blockNoItems =>
      'Mag-iwan ng kahit isang linyang hindi nilaktawan.';

  @override
  String blockNoProduct(int line) {
    return 'Linya $line: pumili o kumpirmahin ang produkto.';
  }

  @override
  String blockQuantity(int line) {
    return 'Linya $line: maglagay ng dami na higit sa 0.';
  }

  @override
  String blockLineTotal(int line) {
    return 'Linya $line: ilagay ang kabuuan ng linya.';
  }

  @override
  String blockPackSize(int line) {
    return 'Linya $line: dapat 1 o higit ang laman bawat binili.';
  }

  @override
  String get blockDiscount => 'Mas malaki ang discount kaysa sa mga item.';

  @override
  String get purchaseSavedTitle => 'Na-save ang pagbili';

  @override
  String purchaseSavedNumber(String number) {
    return '$number · Na-update ang imbentaryo';
  }

  @override
  String get purchaseAlreadySaved =>
      'Naka-save na ang resibong ito. Hindi na muling nadagdagan ang stock.';

  @override
  String get purchaseSavedLines => 'Ang naitala';

  @override
  String get receiptDone => 'Tapos na';

  @override
  String confirmErrorProductMissing(int line) {
    return 'Linya $line: wala na ang produktong ito. Pumili ng ibang produkto.';
  }

  @override
  String confirmErrorProductArchived(int line, String name) {
    return 'Linya $line: naka-archive ang $name. Pumili ng ibang produkto.';
  }

  @override
  String confirmErrorUnit(int line, String name) {
    return 'Linya $line: hindi unit ng $name ang napili. Piliin ulit ang produkto.';
  }

  @override
  String confirmErrorNoBaseUnit(String name) {
    return 'Walang base unit ang $name. Ayusin muna ito sa Produkto.';
  }

  @override
  String get confirmErrorNotRead =>
      'Hindi pa nababasa ang resibong ito. Bumalik at suriin ang mga item.';

  @override
  String get lineEditorGone =>
      'Wala na ang linyang ito sa resibo. Bumalik para makita ang kasalukuyang mga linya.';

  @override
  String receiptFixToContinue(int count) {
    return 'Ayusin muna ang $count';
  }

  @override
  String lineActions(int number) {
    return 'Mga aksyon sa linya $number';
  }

  @override
  String receiptFilterAttention(int count) {
    return 'Susuriin ($count)';
  }

  @override
  String receiptFilterAll(int count) {
    return 'Lahat ($count)';
  }

  @override
  String get receiptAllChecked =>
      'Nasuri na ang lahat ng linya. I-tap ang Lahat para makita.';

  @override
  String receiptAcceptSuggestions(int count) {
    return 'Gamitin ang $count mungkahing produkto';
  }

  @override
  String receiptSuggestionsAccepted(int count) {
    return '$count mungkahi ang ginamit';
  }

  @override
  String get confirmCheckingDuplicates =>
      'Tinitingnan kung may kaparehong resibo…';

  @override
  String get confirmSaving => 'Sine-save…';

  @override
  String get receiptDraftNotRead => 'Hindi pa nababasa';

  @override
  String get receiptDraftNoSupplier => 'Walang supplier';

  @override
  String receiptDraftSummary(int count, String amount) {
    return '$count item · $amount';
  }

  @override
  String get receiptSupplierHint => 'I-type ang pangalan ng supplier';

  @override
  String receiptSupplierUseTyped(String name) {
    return 'Gamitin ang “$name”';
  }

  @override
  String get receiptSupplierLeaveBlank => 'Iwanang blangko';

  @override
  String get receiptSupplierSavedList => 'Mga naka-save na supplier';

  @override
  String get receiptSupplierSavedBadge => 'Naka-save';

  @override
  String purchaseSavedLineAdded(int qty) {
    return 'Nadagdag ang $qty sa stock';
  }

  @override
  String get receiptMatchingProducts => 'Hinahanap ang mga produkto…';

  @override
  String get confirmStockUnits => 'Madadagdag sa stock';
}
