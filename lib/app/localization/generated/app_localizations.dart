import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_fil.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('fil'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Tindify'**
  String get appTitle;

  /// No description provided for @tagline.
  ///
  /// In en, this message translates to:
  /// **'Your Store. Smarter.'**
  String get tagline;

  /// No description provided for @navBenta.
  ///
  /// In en, this message translates to:
  /// **'Sell'**
  String get navBenta;

  /// No description provided for @navProdukto.
  ///
  /// In en, this message translates to:
  /// **'Products'**
  String get navProdukto;

  /// No description provided for @navUtang.
  ///
  /// In en, this message translates to:
  /// **'Credit'**
  String get navUtang;

  /// No description provided for @navKita.
  ///
  /// In en, this message translates to:
  /// **'Earnings'**
  String get navKita;

  /// No description provided for @navMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get navMore;

  /// No description provided for @onboardingTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up your store'**
  String get onboardingTitle;

  /// No description provided for @storeName.
  ///
  /// In en, this message translates to:
  /// **'Store name'**
  String get storeName;

  /// No description provided for @ownerName.
  ///
  /// In en, this message translates to:
  /// **'Owner name'**
  String get ownerName;

  /// No description provided for @address.
  ///
  /// In en, this message translates to:
  /// **'Address (optional)'**
  String get address;

  /// No description provided for @openingCash.
  ///
  /// In en, this message translates to:
  /// **'Cash in the drawer now'**
  String get openingCash;

  /// No description provided for @lowStockThreshold.
  ///
  /// In en, this message translates to:
  /// **'Warn me when a product\'s stock falls to'**
  String get lowStockThreshold;

  /// No description provided for @startUsingTindify.
  ///
  /// In en, this message translates to:
  /// **'Start using Tindify'**
  String get startUsingTindify;

  /// No description provided for @requiredField.
  ///
  /// In en, this message translates to:
  /// **'This field is required'**
  String get requiredField;

  /// No description provided for @invalidAmount.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid amount'**
  String get invalidAmount;

  /// No description provided for @invalidNumber.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid whole number'**
  String get invalidNumber;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @archive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get archive;

  /// No description provided for @archiveProduct.
  ///
  /// In en, this message translates to:
  /// **'Archive product'**
  String get archiveProduct;

  /// No description provided for @archiveCustomer.
  ///
  /// In en, this message translates to:
  /// **'Archive customer'**
  String get archiveCustomer;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @products.
  ///
  /// In en, this message translates to:
  /// **'Products'**
  String get products;

  /// No description provided for @categories.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get categories;

  /// No description provided for @addProduct.
  ///
  /// In en, this message translates to:
  /// **'Add product'**
  String get addProduct;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @editProduct.
  ///
  /// In en, this message translates to:
  /// **'Edit product'**
  String get editProduct;

  /// No description provided for @editCustomer.
  ///
  /// In en, this message translates to:
  /// **'Edit customer'**
  String get editCustomer;

  /// No description provided for @addCategory.
  ///
  /// In en, this message translates to:
  /// **'Add category'**
  String get addCategory;

  /// No description provided for @productName.
  ///
  /// In en, this message translates to:
  /// **'Product name'**
  String get productName;

  /// No description provided for @category.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get category;

  /// No description provided for @noCategory.
  ///
  /// In en, this message translates to:
  /// **'No category'**
  String get noCategory;

  /// No description provided for @sku.
  ///
  /// In en, this message translates to:
  /// **'SKU (optional)'**
  String get sku;

  /// No description provided for @baseUnit.
  ///
  /// In en, this message translates to:
  /// **'Base unit'**
  String get baseUnit;

  /// No description provided for @basePrice.
  ///
  /// In en, this message translates to:
  /// **'Selling price per {unit}'**
  String basePrice(String unit);

  /// No description provided for @barcode.
  ///
  /// In en, this message translates to:
  /// **'Barcode (optional)'**
  String get barcode;

  /// No description provided for @shareReceipt.
  ///
  /// In en, this message translates to:
  /// **'Share receipt'**
  String get shareReceipt;

  /// No description provided for @referenceCost.
  ///
  /// In en, this message translates to:
  /// **'Cost per {unit}'**
  String referenceCost(String unit);

  /// No description provided for @referenceCostQty.
  ///
  /// In en, this message translates to:
  /// **'Quantity this cost covers ({unit})'**
  String referenceCostQty(String unit);

  /// No description provided for @lowStockForProduct.
  ///
  /// In en, this message translates to:
  /// **'Warn me when stock falls to'**
  String get lowStockForProduct;

  /// No description provided for @openingStockQty.
  ///
  /// In en, this message translates to:
  /// **'Stock on hand ({unit})'**
  String openingStockQty(String unit);

  /// No description provided for @openingStockCost.
  ///
  /// In en, this message translates to:
  /// **'Total cost of stock on hand'**
  String get openingStockCost;

  /// No description provided for @extraUnit.
  ///
  /// In en, this message translates to:
  /// **'Also sold as (pack, box…)'**
  String get extraUnit;

  /// No description provided for @unitFactor.
  ///
  /// In en, this message translates to:
  /// **'Quantity in one pack ({unit})'**
  String unitFactor(String unit);

  /// No description provided for @unitPrice.
  ///
  /// In en, this message translates to:
  /// **'Price per unit'**
  String get unitPrice;

  /// No description provided for @allowsFraction.
  ///
  /// In en, this message translates to:
  /// **'Allows fraction'**
  String get allowsFraction;

  /// No description provided for @defaultSaleUnit.
  ///
  /// In en, this message translates to:
  /// **'Default sale unit'**
  String get defaultSaleUnit;

  /// No description provided for @noProducts.
  ///
  /// In en, this message translates to:
  /// **'No products yet'**
  String get noProducts;

  /// No description provided for @inventory.
  ///
  /// In en, this message translates to:
  /// **'Inventory'**
  String get inventory;

  /// No description provided for @suppliers.
  ///
  /// In en, this message translates to:
  /// **'Suppliers'**
  String get suppliers;

  /// No description provided for @units.
  ///
  /// In en, this message translates to:
  /// **'Units'**
  String get units;

  /// No description provided for @addUnit.
  ///
  /// In en, this message translates to:
  /// **'Add unit'**
  String get addUnit;

  /// No description provided for @unitSymbol.
  ///
  /// In en, this message translates to:
  /// **'Symbol'**
  String get unitSymbol;

  /// No description provided for @rebuildCaches.
  ///
  /// In en, this message translates to:
  /// **'Rebuild caches'**
  String get rebuildCaches;

  /// No description provided for @rebuildCachesHint.
  ///
  /// In en, this message translates to:
  /// **'Recalculate stock, inventory value and credit balances from their ledgers'**
  String get rebuildCachesHint;

  /// No description provided for @rebuildDone.
  ///
  /// In en, this message translates to:
  /// **'Caches rebuilt from ledgers'**
  String get rebuildDone;

  /// No description provided for @addSupplier.
  ///
  /// In en, this message translates to:
  /// **'Add supplier'**
  String get addSupplier;

  /// No description provided for @supplier.
  ///
  /// In en, this message translates to:
  /// **'Supplier'**
  String get supplier;

  /// No description provided for @restock.
  ///
  /// In en, this message translates to:
  /// **'Restock'**
  String get restock;

  /// No description provided for @adjustStock.
  ///
  /// In en, this message translates to:
  /// **'Adjust stock'**
  String get adjustStock;

  /// No description provided for @stockCount.
  ///
  /// In en, this message translates to:
  /// **'Stock count'**
  String get stockCount;

  /// No description provided for @reason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get reason;

  /// No description provided for @quantity.
  ///
  /// In en, this message translates to:
  /// **'Quantity'**
  String get quantity;

  /// No description provided for @totalCost.
  ///
  /// In en, this message translates to:
  /// **'Total cost'**
  String get totalCost;

  /// No description provided for @paymentMethod.
  ///
  /// In en, this message translates to:
  /// **'Payment method'**
  String get paymentMethod;

  /// No description provided for @supplierRef.
  ///
  /// In en, this message translates to:
  /// **'Supplier / reference (optional)'**
  String get supplierRef;

  /// No description provided for @movements.
  ///
  /// In en, this message translates to:
  /// **'Movements'**
  String get movements;

  /// No description provided for @lowStock.
  ///
  /// In en, this message translates to:
  /// **'Low stock'**
  String get lowStock;

  /// No description provided for @outOfStock.
  ///
  /// In en, this message translates to:
  /// **'Out of stock'**
  String get outOfStock;

  /// No description provided for @inStock.
  ///
  /// In en, this message translates to:
  /// **'In stock'**
  String get inStock;

  /// No description provided for @onHand.
  ///
  /// In en, this message translates to:
  /// **'On hand'**
  String get onHand;

  /// No description provided for @pos.
  ///
  /// In en, this message translates to:
  /// **'Sell'**
  String get pos;

  /// No description provided for @cart.
  ///
  /// In en, this message translates to:
  /// **'Cart'**
  String get cart;

  /// No description provided for @cartEmpty.
  ///
  /// In en, this message translates to:
  /// **'Cart is empty'**
  String get cartEmpty;

  /// No description provided for @clearCart.
  ///
  /// In en, this message translates to:
  /// **'Clear cart'**
  String get clearCart;

  /// No description provided for @orderDiscount.
  ///
  /// In en, this message translates to:
  /// **'Order discount'**
  String get orderDiscount;

  /// No description provided for @lineDiscount.
  ///
  /// In en, this message translates to:
  /// **'Line discount'**
  String get lineDiscount;

  /// No description provided for @total.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get total;

  /// No description provided for @subtotal.
  ///
  /// In en, this message translates to:
  /// **'Subtotal'**
  String get subtotal;

  /// No description provided for @checkout.
  ///
  /// In en, this message translates to:
  /// **'Checkout'**
  String get checkout;

  /// No description provided for @paymentTitle.
  ///
  /// In en, this message translates to:
  /// **'Payment'**
  String get paymentTitle;

  /// No description provided for @addPayment.
  ///
  /// In en, this message translates to:
  /// **'Add payment'**
  String get addPayment;

  /// No description provided for @cashTendered.
  ///
  /// In en, this message translates to:
  /// **'Cash tendered'**
  String get cashTendered;

  /// No description provided for @change.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get change;

  /// No description provided for @completeSale.
  ///
  /// In en, this message translates to:
  /// **'Complete sale'**
  String get completeSale;

  /// No description provided for @customer.
  ///
  /// In en, this message translates to:
  /// **'Customer'**
  String get customer;

  /// No description provided for @walkIn.
  ///
  /// In en, this message translates to:
  /// **'Walk-in'**
  String get walkIn;

  /// No description provided for @utang.
  ///
  /// In en, this message translates to:
  /// **'Credit'**
  String get utang;

  /// No description provided for @cash.
  ///
  /// In en, this message translates to:
  /// **'Cash'**
  String get cash;

  /// No description provided for @saleComplete.
  ///
  /// In en, this message translates to:
  /// **'Sale {receipt} saved'**
  String saleComplete(String receipt);

  /// No description provided for @insufficientStockConfirm.
  ///
  /// In en, this message translates to:
  /// **'Not enough stock. Sell anyway?'**
  String get insufficientStockConfirm;

  /// No description provided for @creditLimitConfirm.
  ///
  /// In en, this message translates to:
  /// **'This exceeds the customer\'s credit limit. Continue?'**
  String get creditLimitConfirm;

  /// No description provided for @pricesChanged.
  ///
  /// In en, this message translates to:
  /// **'Prices changed. Cart was updated.'**
  String get pricesChanged;

  /// No description provided for @sellAnyway.
  ///
  /// In en, this message translates to:
  /// **'Sell anyway'**
  String get sellAnyway;

  /// No description provided for @sales.
  ///
  /// In en, this message translates to:
  /// **'Sales'**
  String get sales;

  /// No description provided for @salesHistory.
  ///
  /// In en, this message translates to:
  /// **'Sales history'**
  String get salesHistory;

  /// No description provided for @receipt.
  ///
  /// In en, this message translates to:
  /// **'Receipt'**
  String get receipt;

  /// No description provided for @items.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get items;

  /// No description provided for @returnSale.
  ///
  /// In en, this message translates to:
  /// **'Return items'**
  String get returnSale;

  /// No description provided for @returnReason.
  ///
  /// In en, this message translates to:
  /// **'Reason for return'**
  String get returnReason;

  /// No description provided for @restockLine.
  ///
  /// In en, this message translates to:
  /// **'Restock'**
  String get restockLine;

  /// No description provided for @discardLine.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discardLine;

  /// No description provided for @refundMethod.
  ///
  /// In en, this message translates to:
  /// **'Refund method'**
  String get refundMethod;

  /// No description provided for @confirmReturn.
  ///
  /// In en, this message translates to:
  /// **'Confirm return'**
  String get confirmReturn;

  /// No description provided for @returnedQty.
  ///
  /// In en, this message translates to:
  /// **'Returned quantity'**
  String get returnedQty;

  /// No description provided for @customers.
  ///
  /// In en, this message translates to:
  /// **'Customers'**
  String get customers;

  /// No description provided for @addCustomer.
  ///
  /// In en, this message translates to:
  /// **'Add customer'**
  String get addCustomer;

  /// No description provided for @customerName.
  ///
  /// In en, this message translates to:
  /// **'Customer name'**
  String get customerName;

  /// No description provided for @contact.
  ///
  /// In en, this message translates to:
  /// **'Contact (optional)'**
  String get contact;

  /// No description provided for @creditLimit.
  ///
  /// In en, this message translates to:
  /// **'Credit limit'**
  String get creditLimit;

  /// No description provided for @openingBalance.
  ///
  /// In en, this message translates to:
  /// **'Balance they already owe'**
  String get openingBalance;

  /// No description provided for @balance.
  ///
  /// In en, this message translates to:
  /// **'Balance'**
  String get balance;

  /// No description provided for @noCustomers.
  ///
  /// In en, this message translates to:
  /// **'No customers yet'**
  String get noCustomers;

  /// No description provided for @ledger.
  ///
  /// In en, this message translates to:
  /// **'Ledger'**
  String get ledger;

  /// No description provided for @collectPayment.
  ///
  /// In en, this message translates to:
  /// **'Collect payment'**
  String get collectPayment;

  /// No description provided for @adjustment.
  ///
  /// In en, this message translates to:
  /// **'Adjustment'**
  String get adjustment;

  /// No description provided for @amount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get amount;

  /// No description provided for @note.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get note;

  /// No description provided for @charge.
  ///
  /// In en, this message translates to:
  /// **'Credit purchase'**
  String get charge;

  /// No description provided for @ledgerPayment.
  ///
  /// In en, this message translates to:
  /// **'Payment'**
  String get ledgerPayment;

  /// No description provided for @returnEntry.
  ///
  /// In en, this message translates to:
  /// **'Return'**
  String get returnEntry;

  /// No description provided for @openingBalanceEntry.
  ///
  /// In en, this message translates to:
  /// **'Opening balance'**
  String get openingBalanceEntry;

  /// No description provided for @expenses.
  ///
  /// In en, this message translates to:
  /// **'Expenses'**
  String get expenses;

  /// No description provided for @addExpense.
  ///
  /// In en, this message translates to:
  /// **'Add expense'**
  String get addExpense;

  /// No description provided for @description.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get description;

  /// No description provided for @voidExpense.
  ///
  /// In en, this message translates to:
  /// **'Void expense'**
  String get voidExpense;

  /// No description provided for @voidAction.
  ///
  /// In en, this message translates to:
  /// **'Void'**
  String get voidAction;

  /// No description provided for @voided.
  ///
  /// In en, this message translates to:
  /// **'Voided'**
  String get voided;

  /// No description provided for @noExpenses.
  ///
  /// In en, this message translates to:
  /// **'No expenses yet'**
  String get noExpenses;

  /// No description provided for @cashDrawer.
  ///
  /// In en, this message translates to:
  /// **'Cash drawer'**
  String get cashDrawer;

  /// No description provided for @openSession.
  ///
  /// In en, this message translates to:
  /// **'Open session'**
  String get openSession;

  /// No description provided for @noOpenSession.
  ///
  /// In en, this message translates to:
  /// **'No open cash session'**
  String get noOpenSession;

  /// No description provided for @expectedCash.
  ///
  /// In en, this message translates to:
  /// **'Expected cash'**
  String get expectedCash;

  /// No description provided for @openingCashLabel.
  ///
  /// In en, this message translates to:
  /// **'Opening cash'**
  String get openingCashLabel;

  /// No description provided for @cashIn.
  ///
  /// In en, this message translates to:
  /// **'Cash in'**
  String get cashIn;

  /// No description provided for @withdrawal.
  ///
  /// In en, this message translates to:
  /// **'Withdrawal'**
  String get withdrawal;

  /// No description provided for @closeDrawer.
  ///
  /// In en, this message translates to:
  /// **'Close drawer'**
  String get closeDrawer;

  /// No description provided for @countedCash.
  ///
  /// In en, this message translates to:
  /// **'Counted cash'**
  String get countedCash;

  /// No description provided for @discrepancy.
  ///
  /// In en, this message translates to:
  /// **'Discrepancy'**
  String get discrepancy;

  /// No description provided for @closeSession.
  ///
  /// In en, this message translates to:
  /// **'Close session'**
  String get closeSession;

  /// No description provided for @closedSessions.
  ///
  /// In en, this message translates to:
  /// **'Closed sessions'**
  String get closedSessions;

  /// No description provided for @autoOpened.
  ///
  /// In en, this message translates to:
  /// **'A new cash session was opened automatically'**
  String get autoOpened;

  /// No description provided for @reports.
  ///
  /// In en, this message translates to:
  /// **'Reports'**
  String get reports;

  /// No description provided for @dashboard.
  ///
  /// In en, this message translates to:
  /// **'Earnings'**
  String get dashboard;

  /// No description provided for @netSales.
  ///
  /// In en, this message translates to:
  /// **'Sales (net)'**
  String get netSales;

  /// No description provided for @grossSales.
  ///
  /// In en, this message translates to:
  /// **'Gross sales'**
  String get grossSales;

  /// No description provided for @discounts.
  ///
  /// In en, this message translates to:
  /// **'Discounts'**
  String get discounts;

  /// No description provided for @returns.
  ///
  /// In en, this message translates to:
  /// **'Returns'**
  String get returns;

  /// No description provided for @cogs.
  ///
  /// In en, this message translates to:
  /// **'Cost of items sold'**
  String get cogs;

  /// No description provided for @grossProfit.
  ///
  /// In en, this message translates to:
  /// **'Gross profit'**
  String get grossProfit;

  /// No description provided for @operatingExpenses.
  ///
  /// In en, this message translates to:
  /// **'Operating expenses'**
  String get operatingExpenses;

  /// No description provided for @inventoryLosses.
  ///
  /// In en, this message translates to:
  /// **'Inventory losses'**
  String get inventoryLosses;

  /// No description provided for @estimatedNetProfit.
  ///
  /// In en, this message translates to:
  /// **'Estimated net profit'**
  String get estimatedNetProfit;

  /// No description provided for @transactions.
  ///
  /// In en, this message translates to:
  /// **'Transactions'**
  String get transactions;

  /// No description provided for @cashCollected.
  ///
  /// In en, this message translates to:
  /// **'Cash collected'**
  String get cashCollected;

  /// No description provided for @receivables.
  ///
  /// In en, this message translates to:
  /// **'Owed to you (credit)'**
  String get receivables;

  /// No description provided for @inventoryValue.
  ///
  /// In en, this message translates to:
  /// **'Inventory value'**
  String get inventoryValue;

  /// No description provided for @bestSellers.
  ///
  /// In en, this message translates to:
  /// **'Best sellers'**
  String get bestSellers;

  /// No description provided for @day.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get day;

  /// No description provided for @week.
  ///
  /// In en, this message translates to:
  /// **'This week'**
  String get week;

  /// No description provided for @month.
  ///
  /// In en, this message translates to:
  /// **'This month'**
  String get month;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @allowNegativeStock.
  ///
  /// In en, this message translates to:
  /// **'Allow negative stock'**
  String get allowNegativeStock;

  /// No description provided for @allowNegativeStockHint.
  ///
  /// In en, this message translates to:
  /// **'Lets you sell beyond on-hand stock after confirmation'**
  String get allowNegativeStockHint;

  /// No description provided for @pin.
  ///
  /// In en, this message translates to:
  /// **'PIN'**
  String get pin;

  /// No description provided for @confirmPin.
  ///
  /// In en, this message translates to:
  /// **'Confirm PIN'**
  String get confirmPin;

  /// No description provided for @pinSetup.
  ///
  /// In en, this message translates to:
  /// **'Set PIN'**
  String get pinSetup;

  /// No description provided for @pinDisable.
  ///
  /// In en, this message translates to:
  /// **'Remove PIN'**
  String get pinDisable;

  /// No description provided for @pinHint.
  ///
  /// In en, this message translates to:
  /// **'4 to 6 digits. Required for destructive actions when enabled.'**
  String get pinHint;

  /// No description provided for @enterPin.
  ///
  /// In en, this message translates to:
  /// **'Enter PIN'**
  String get enterPin;

  /// No description provided for @incorrectPin.
  ///
  /// In en, this message translates to:
  /// **'Incorrect PIN'**
  String get incorrectPin;

  /// No description provided for @pinMismatch.
  ///
  /// In en, this message translates to:
  /// **'PINs do not match'**
  String get pinMismatch;

  /// No description provided for @pinEnabled.
  ///
  /// In en, this message translates to:
  /// **'PIN is enabled'**
  String get pinEnabled;

  /// No description provided for @pinDisabled.
  ///
  /// In en, this message translates to:
  /// **'PIN is disabled'**
  String get pinDisabled;

  /// No description provided for @unlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlock;

  /// No description provided for @restoreConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore this backup?'**
  String get restoreConfirmTitle;

  /// No description provided for @restoreConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Store: {store}\nCreated: {date}\n\nThe current data will be backed up first, then replaced. Restart the app after restore.'**
  String restoreConfirmMessage(String store, String date);

  /// No description provided for @restoreStaged.
  ///
  /// In en, this message translates to:
  /// **'Backup accepted. Restart the app to apply the restored data.'**
  String get restoreStaged;

  /// No description provided for @exportBackupDone.
  ///
  /// In en, this message translates to:
  /// **'Backup exported'**
  String get exportBackupDone;

  /// No description provided for @restoreInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid backup file'**
  String get restoreInvalid;

  /// No description provided for @backupPrivateWarning.
  ///
  /// In en, this message translates to:
  /// **'Backups contain customer names and credit balances in plain form. Keep the file private.'**
  String get backupPrivateWarning;

  /// No description provided for @backup.
  ///
  /// In en, this message translates to:
  /// **'Backup & restore'**
  String get backup;

  /// No description provided for @exportBackup.
  ///
  /// In en, this message translates to:
  /// **'Export backup'**
  String get exportBackup;

  /// No description provided for @exportCsv.
  ///
  /// In en, this message translates to:
  /// **'Export CSV'**
  String get exportCsv;

  /// No description provided for @exportCsvDone.
  ///
  /// In en, this message translates to:
  /// **'CSV exported'**
  String get exportCsvDone;

  /// No description provided for @restoreBackup.
  ///
  /// In en, this message translates to:
  /// **'Restore backup'**
  String get restoreBackup;

  /// No description provided for @backupNotImplemented.
  ///
  /// In en, this message translates to:
  /// **'Backup is not available in this build'**
  String get backupNotImplemented;

  /// No description provided for @noData.
  ///
  /// In en, this message translates to:
  /// **'No data yet'**
  String get noData;

  /// No description provided for @more.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get more;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navReports.
  ///
  /// In en, this message translates to:
  /// **'Reports'**
  String get navReports;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get loading;

  /// No description provided for @errorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get errorGeneric;

  /// No description provided for @skip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get skip;

  /// No description provided for @next.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get next;

  /// No description provided for @getStarted.
  ///
  /// In en, this message translates to:
  /// **'Get started'**
  String get getStarted;

  /// No description provided for @introTitle1.
  ///
  /// In en, this message translates to:
  /// **'Run your store with ease'**
  String get introTitle1;

  /// No description provided for @introBody1.
  ///
  /// In en, this message translates to:
  /// **'Handle sales, stock, credit and more, all in one app.'**
  String get introBody1;

  /// No description provided for @introTitle2.
  ///
  /// In en, this message translates to:
  /// **'Track sales and stock'**
  String get introTitle2;

  /// No description provided for @introBody2.
  ///
  /// In en, this message translates to:
  /// **'Know what\'s selling, what\'s low, and when to restock.'**
  String get introBody2;

  /// No description provided for @introTitle3.
  ///
  /// In en, this message translates to:
  /// **'Keep track of credit'**
  String get introTitle3;

  /// No description provided for @introBody3.
  ///
  /// In en, this message translates to:
  /// **'Record what customers buy on credit, take payments, and always know who owes what.'**
  String get introBody3;

  /// No description provided for @introPage.
  ///
  /// In en, this message translates to:
  /// **'Page {current} of {total}'**
  String introPage(int current, int total);

  /// No description provided for @setupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'A few details and you\'re ready to sell.'**
  String get setupSubtitle;

  /// No description provided for @featureSellFaster.
  ///
  /// In en, this message translates to:
  /// **'Sell faster'**
  String get featureSellFaster;

  /// No description provided for @featureTrackInventory.
  ///
  /// In en, this message translates to:
  /// **'Track inventory'**
  String get featureTrackInventory;

  /// No description provided for @featureManageUtang.
  ///
  /// In en, this message translates to:
  /// **'Manage credit'**
  String get featureManageUtang;

  /// No description provided for @quickAccess.
  ///
  /// In en, this message translates to:
  /// **'Quick access'**
  String get quickAccess;

  /// No description provided for @todaysSummary.
  ///
  /// In en, this message translates to:
  /// **'Summary'**
  String get todaysSummary;

  /// No description provided for @lowStockAlerts.
  ///
  /// In en, this message translates to:
  /// **'Stock alerts'**
  String get lowStockAlerts;

  /// No description provided for @utangTitle.
  ///
  /// In en, this message translates to:
  /// **'Credit'**
  String get utangTitle;

  /// No description provided for @utangSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Who owes you, and how much'**
  String get utangSubtitle;

  /// No description provided for @searchCustomer.
  ///
  /// In en, this message translates to:
  /// **'Search customer…'**
  String get searchCustomer;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All ({count})'**
  String filterAll(int count);

  /// No description provided for @filterWithBalance.
  ///
  /// In en, this message translates to:
  /// **'With balance ({count})'**
  String filterWithBalance(int count);

  /// No description provided for @filterSettled.
  ///
  /// In en, this message translates to:
  /// **'Settled ({count})'**
  String filterSettled(int count);

  /// No description provided for @limitLabel.
  ///
  /// In en, this message translates to:
  /// **'Limit: {amount}'**
  String limitLabel(String amount);

  /// No description provided for @noLimit.
  ///
  /// In en, this message translates to:
  /// **'No credit limit'**
  String get noLimit;

  /// No description provided for @settled.
  ///
  /// In en, this message translates to:
  /// **'Settled'**
  String get settled;

  /// No description provided for @outstanding.
  ///
  /// In en, this message translates to:
  /// **'Outstanding'**
  String get outstanding;

  /// No description provided for @noCustomersMatch.
  ///
  /// In en, this message translates to:
  /// **'No customers match your search'**
  String get noCustomersMatch;

  /// No description provided for @customerAccount.
  ///
  /// In en, this message translates to:
  /// **'Customer account'**
  String get customerAccount;

  /// No description provided for @totalPurchases.
  ///
  /// In en, this message translates to:
  /// **'Total purchases'**
  String get totalPurchases;

  /// No description provided for @totalPayments.
  ///
  /// In en, this message translates to:
  /// **'Total payments'**
  String get totalPayments;

  /// No description provided for @availableCredit.
  ///
  /// In en, this message translates to:
  /// **'Available credit'**
  String get availableCredit;

  /// No description provided for @recordPurchase.
  ///
  /// In en, this message translates to:
  /// **'Record purchase'**
  String get recordPurchase;

  /// No description provided for @recordPayment.
  ///
  /// In en, this message translates to:
  /// **'Record payment'**
  String get recordPayment;

  /// No description provided for @statement.
  ///
  /// In en, this message translates to:
  /// **'Statement'**
  String get statement;

  /// No description provided for @transactionHistory.
  ///
  /// In en, this message translates to:
  /// **'Transaction history'**
  String get transactionHistory;

  /// No description provided for @currentBalance.
  ///
  /// In en, this message translates to:
  /// **'Current balance'**
  String get currentBalance;

  /// No description provided for @filterPurchases.
  ///
  /// In en, this message translates to:
  /// **'Purchases'**
  String get filterPurchases;

  /// No description provided for @filterPayments.
  ///
  /// In en, this message translates to:
  /// **'Payments'**
  String get filterPayments;

  /// No description provided for @itemsSummary.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}} ({names})'**
  String itemsSummary(int count, String names);

  /// No description provided for @phoneNumber.
  ///
  /// In en, this message translates to:
  /// **'Phone number'**
  String get phoneNumber;

  /// No description provided for @fullName.
  ///
  /// In en, this message translates to:
  /// **'Full name'**
  String get fullName;

  /// No description provided for @notesOptional.
  ///
  /// In en, this message translates to:
  /// **'Notes (optional)'**
  String get notesOptional;

  /// No description provided for @recordCreditPurchase.
  ///
  /// In en, this message translates to:
  /// **'Record credit purchase'**
  String get recordCreditPurchase;

  /// No description provided for @addItems.
  ///
  /// In en, this message translates to:
  /// **'Add items'**
  String get addItems;

  /// No description provided for @searchProduct.
  ///
  /// In en, this message translates to:
  /// **'Search product…'**
  String get searchProduct;

  /// No description provided for @totalUtang.
  ///
  /// In en, this message translates to:
  /// **'Total on credit'**
  String get totalUtang;

  /// No description provided for @saveCreditPurchase.
  ///
  /// In en, this message translates to:
  /// **'Save credit purchase'**
  String get saveCreditPurchase;

  /// No description provided for @noItemsYet.
  ///
  /// In en, this message translates to:
  /// **'Search and tap a product to add it.'**
  String get noItemsYet;

  /// No description provided for @creditPurchaseSaved.
  ///
  /// In en, this message translates to:
  /// **'Credit purchase {receipt} saved'**
  String creditPurchaseSaved(String receipt);

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @increase.
  ///
  /// In en, this message translates to:
  /// **'Increase'**
  String get increase;

  /// No description provided for @decrease.
  ///
  /// In en, this message translates to:
  /// **'Decrease'**
  String get decrease;

  /// No description provided for @noCreditMethod.
  ///
  /// In en, this message translates to:
  /// **'The credit payment method is not available.'**
  String get noCreditMethod;

  /// No description provided for @paymentAmount.
  ///
  /// In en, this message translates to:
  /// **'Payment amount'**
  String get paymentAmount;

  /// No description provided for @payFullBalance.
  ///
  /// In en, this message translates to:
  /// **'Pay full balance'**
  String get payFullBalance;

  /// No description provided for @previousBalance.
  ///
  /// In en, this message translates to:
  /// **'Previous balance'**
  String get previousBalance;

  /// No description provided for @remainingBalance.
  ///
  /// In en, this message translates to:
  /// **'Remaining balance'**
  String get remainingBalance;

  /// No description provided for @savePayment.
  ///
  /// In en, this message translates to:
  /// **'Save payment'**
  String get savePayment;

  /// No description provided for @paymentSaved.
  ///
  /// In en, this message translates to:
  /// **'Payment saved'**
  String get paymentSaved;

  /// No description provided for @amountExceedsBalance.
  ///
  /// In en, this message translates to:
  /// **'Amount is more than the outstanding balance'**
  String get amountExceedsBalance;

  /// No description provided for @amountMustBePositive.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount greater than zero'**
  String get amountMustBePositive;

  /// No description provided for @noBalanceToCollect.
  ///
  /// In en, this message translates to:
  /// **'This customer has no outstanding balance.'**
  String get noBalanceToCollect;

  /// No description provided for @customerStatement.
  ///
  /// In en, this message translates to:
  /// **'Customer statement'**
  String get customerStatement;

  /// No description provided for @dateRange.
  ///
  /// In en, this message translates to:
  /// **'Date range'**
  String get dateRange;

  /// No description provided for @dateLabel.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get dateLabel;

  /// No description provided for @shareStatement.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get shareStatement;

  /// No description provided for @noTransactionsInRange.
  ///
  /// In en, this message translates to:
  /// **'No transactions in this period'**
  String get noTransactionsInRange;

  /// No description provided for @closingBalance.
  ///
  /// In en, this message translates to:
  /// **'Closing balance'**
  String get closingBalance;

  /// No description provided for @changeDue.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get changeDue;

  /// No description provided for @amountShort.
  ///
  /// In en, this message translates to:
  /// **'Amount short'**
  String get amountShort;

  /// No description provided for @tapToAddHint.
  ///
  /// In en, this message translates to:
  /// **'Tap to add one · long-press to enter quantity'**
  String get tapToAddHint;

  /// No description provided for @customerSaved.
  ///
  /// In en, this message translates to:
  /// **'Customer saved'**
  String get customerSaved;

  /// No description provided for @selectedMethod.
  ///
  /// In en, this message translates to:
  /// **'Selected'**
  String get selectedMethod;

  /// No description provided for @creditLimitLabel.
  ///
  /// In en, this message translates to:
  /// **'Credit limit'**
  String get creditLimitLabel;

  /// No description provided for @newBalance.
  ///
  /// In en, this message translates to:
  /// **'New balance'**
  String get newBalance;

  /// No description provided for @statementOpening.
  ///
  /// In en, this message translates to:
  /// **'Opening balance'**
  String get statementOpening;

  /// No description provided for @pricingSection.
  ///
  /// In en, this message translates to:
  /// **'Pricing and profit'**
  String get pricingSection;

  /// No description provided for @defaultProfitPercent.
  ///
  /// In en, this message translates to:
  /// **'Default profit percentage'**
  String get defaultProfitPercent;

  /// No description provided for @defaultProfitHint.
  ///
  /// In en, this message translates to:
  /// **'Used to suggest a selling price from each product\'s cost.'**
  String get defaultProfitHint;

  /// No description provided for @pricingExample.
  ///
  /// In en, this message translates to:
  /// **'Example'**
  String get pricingExample;

  /// No description provided for @purchaseCost.
  ///
  /// In en, this message translates to:
  /// **'Purchase cost'**
  String get purchaseCost;

  /// No description provided for @profitPercentage.
  ///
  /// In en, this message translates to:
  /// **'Profit percentage'**
  String get profitPercentage;

  /// No description provided for @estimatedProfit.
  ///
  /// In en, this message translates to:
  /// **'Estimated profit'**
  String get estimatedProfit;

  /// No description provided for @suggestedSellingPrice.
  ///
  /// In en, this message translates to:
  /// **'Suggested selling price'**
  String get suggestedSellingPrice;

  /// No description provided for @profitSaved.
  ///
  /// In en, this message translates to:
  /// **'Default profit percentage saved'**
  String get profitSaved;

  /// No description provided for @profitErrorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter a percentage'**
  String get profitErrorEmpty;

  /// No description provided for @profitErrorInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a number, like 3 or 2.5'**
  String get profitErrorInvalid;

  /// No description provided for @profitErrorNegative.
  ///
  /// In en, this message translates to:
  /// **'Percentage cannot be negative'**
  String get profitErrorNegative;

  /// No description provided for @profitErrorDecimals.
  ///
  /// In en, this message translates to:
  /// **'Use up to 2 decimal places'**
  String get profitErrorDecimals;

  /// No description provided for @profitErrorTooHigh.
  ///
  /// In en, this message translates to:
  /// **'Maximum is 1000%'**
  String get profitErrorTooHigh;

  /// No description provided for @productProfitPercent.
  ///
  /// In en, this message translates to:
  /// **'Profit % (this product)'**
  String get productProfitPercent;

  /// No description provided for @productProfitHint.
  ///
  /// In en, this message translates to:
  /// **'Blank uses the store default ({percent}%)'**
  String productProfitHint(String percent);

  /// No description provided for @useSuggestedPrice.
  ///
  /// In en, this message translates to:
  /// **'Use suggested'**
  String get useSuggestedPrice;

  /// No description provided for @suggestedPriceLine.
  ///
  /// In en, this message translates to:
  /// **'Suggested {price} · profit {profit} ({percent}%)'**
  String suggestedPriceLine(String price, String profit, String percent);

  /// No description provided for @suggestedPriceNeedsCost.
  ///
  /// In en, this message translates to:
  /// **'Enter the cost to get a suggested price'**
  String get suggestedPriceNeedsCost;

  /// No description provided for @exportPdf.
  ///
  /// In en, this message translates to:
  /// **'Export PDF'**
  String get exportPdf;

  /// No description provided for @date.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get date;

  /// No description provided for @required.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get required;

  /// No description provided for @selected.
  ///
  /// In en, this message translates to:
  /// **'Selected'**
  String get selected;

  /// No description provided for @availableAmount.
  ///
  /// In en, this message translates to:
  /// **'Available: {amount}'**
  String availableAmount(String amount);

  /// No description provided for @discount.
  ///
  /// In en, this message translates to:
  /// **'Discount'**
  String get discount;

  /// No description provided for @bannerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manage sales, stock, credit and more.'**
  String get bannerSubtitle;

  /// No description provided for @productsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manage products, prices, and stock'**
  String get productsSubtitle;

  /// No description provided for @noProductsMatch.
  ///
  /// In en, this message translates to:
  /// **'No products match'**
  String get noProductsMatch;

  /// No description provided for @currentOrder.
  ///
  /// In en, this message translates to:
  /// **'Current order'**
  String get currentOrder;

  /// No description provided for @orderEmpty.
  ///
  /// In en, this message translates to:
  /// **'No items yet. Tap a product to add it.'**
  String get orderEmpty;

  /// No description provided for @addDiscount.
  ///
  /// In en, this message translates to:
  /// **'Add discount'**
  String get addDiscount;

  /// No description provided for @discountAmount.
  ///
  /// In en, this message translates to:
  /// **'Discount: {amount}'**
  String discountAmount(String amount);

  /// No description provided for @showOrder.
  ///
  /// In en, this message translates to:
  /// **'Show order'**
  String get showOrder;

  /// No description provided for @hideOrder.
  ///
  /// In en, this message translates to:
  /// **'Hide order'**
  String get hideOrder;

  /// No description provided for @splitPayment.
  ///
  /// In en, this message translates to:
  /// **'Split payment'**
  String get splitPayment;

  /// No description provided for @singlePayment.
  ///
  /// In en, this message translates to:
  /// **'Single payment'**
  String get singlePayment;

  /// No description provided for @quickCash.
  ///
  /// In en, this message translates to:
  /// **'Quick cash amounts'**
  String get quickCash;

  /// No description provided for @scanBarcode.
  ///
  /// In en, this message translates to:
  /// **'Scan barcode'**
  String get scanBarcode;

  /// No description provided for @flashlight.
  ///
  /// In en, this message translates to:
  /// **'Flashlight'**
  String get flashlight;

  /// No description provided for @pointCameraAtBarcode.
  ///
  /// In en, this message translates to:
  /// **'Point the camera at a barcode'**
  String get pointCameraAtBarcode;

  /// No description provided for @cameraPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Camera access is off. Allow it in Settings to scan barcodes.'**
  String get cameraPermissionDenied;

  /// No description provided for @cameraUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Could not open the camera. Check permission or try the gallery.'**
  String get cameraUnavailable;

  /// No description provided for @noProductForBarcode.
  ///
  /// In en, this message translates to:
  /// **'No product with barcode {code}'**
  String noProductForBarcode(String code);

  /// No description provided for @discardChangesTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get discardChangesTitle;

  /// No description provided for @discardChangesMessage.
  ///
  /// In en, this message translates to:
  /// **'What you entered here will be lost.'**
  String get discardChangesMessage;

  /// No description provided for @discard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discard;

  /// No description provided for @keepEditing.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get keepEditing;

  /// No description provided for @moreDetails.
  ///
  /// In en, this message translates to:
  /// **'More details'**
  String get moreDetails;

  /// No description provided for @moreDetailsHint.
  ///
  /// In en, this message translates to:
  /// **'Category, SKU, unit, profit %, stock alert, packs'**
  String get moreDetailsHint;

  /// No description provided for @referenceCostQtyHint.
  ///
  /// In en, this message translates to:
  /// **'Bought as a pack? Enter the pack cost above and the number of pieces here.'**
  String get referenceCostQtyHint;

  /// No description provided for @openingStockCostHint.
  ///
  /// In en, this message translates to:
  /// **'Leave blank to use cost × stock'**
  String get openingStockCostHint;

  /// No description provided for @unitNone.
  ///
  /// In en, this message translates to:
  /// **'Not sold another way'**
  String get unitNone;

  /// No description provided for @extraUnitPick.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get extraUnitPick;

  /// No description provided for @fixFieldsAbove.
  ///
  /// In en, this message translates to:
  /// **'Check the highlighted fields'**
  String get fixFieldsAbove;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @cartCleared.
  ///
  /// In en, this message translates to:
  /// **'Order cleared'**
  String get cartCleared;

  /// No description provided for @gettingStartedTitle.
  ///
  /// In en, this message translates to:
  /// **'Get your store ready'**
  String get gettingStartedTitle;

  /// No description provided for @gettingStartedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Two steps to your first sale.'**
  String get gettingStartedSubtitle;

  /// No description provided for @stepAddProduct.
  ///
  /// In en, this message translates to:
  /// **'Add your first product'**
  String get stepAddProduct;

  /// No description provided for @stepAddProductHint.
  ///
  /// In en, this message translates to:
  /// **'Name, cost and price are enough to start selling.'**
  String get stepAddProductHint;

  /// No description provided for @stepFirstSale.
  ///
  /// In en, this message translates to:
  /// **'Make your first sale'**
  String get stepFirstSale;

  /// No description provided for @stepFirstSaleHint.
  ///
  /// In en, this message translates to:
  /// **'Open Sell, tap a product, then Checkout.'**
  String get stepFirstSaleHint;

  /// No description provided for @stepAddCustomer.
  ///
  /// In en, this message translates to:
  /// **'Add a customer who buys on credit'**
  String get stepAddCustomer;

  /// No description provided for @stepAddCustomerHint.
  ///
  /// In en, this message translates to:
  /// **'Optional. Track who owes you and how much.'**
  String get stepAddCustomerHint;

  /// No description provided for @stepDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get stepDone;

  /// No description provided for @noProductsToSell.
  ///
  /// In en, this message translates to:
  /// **'Add products first, then they show up here to sell.'**
  String get noProductsToSell;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get retry;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'Same as phone'**
  String get languageSystem;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageFilipino.
  ///
  /// In en, this message translates to:
  /// **'Filipino'**
  String get languageFilipino;

  /// No description provided for @seeFullReport.
  ///
  /// In en, this message translates to:
  /// **'See full report'**
  String get seeFullReport;

  /// No description provided for @salesCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 sale} other{{count} sales}}'**
  String salesCount(int count);

  /// No description provided for @grossProfitLine.
  ///
  /// In en, this message translates to:
  /// **'Gross profit {amount}'**
  String grossProfitLine(String amount);

  /// No description provided for @reportSales.
  ///
  /// In en, this message translates to:
  /// **'Sales'**
  String get reportSales;

  /// No description provided for @reportProfit.
  ///
  /// In en, this message translates to:
  /// **'Profit'**
  String get reportProfit;

  /// No description provided for @reportMoney.
  ///
  /// In en, this message translates to:
  /// **'Money and stock'**
  String get reportMoney;

  /// No description provided for @saleSavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Sale saved'**
  String get saleSavedTitle;

  /// No description provided for @receiptNumber.
  ///
  /// In en, this message translates to:
  /// **'Receipt {receipt}'**
  String receiptNumber(String receipt);

  /// No description provided for @giveChange.
  ///
  /// In en, this message translates to:
  /// **'Give change'**
  String get giveChange;

  /// No description provided for @newSale.
  ///
  /// In en, this message translates to:
  /// **'New sale'**
  String get newSale;

  /// No description provided for @viewReceipt.
  ///
  /// In en, this message translates to:
  /// **'View receipt'**
  String get viewReceipt;

  /// No description provided for @noChangeDue.
  ///
  /// In en, this message translates to:
  /// **'Exact amount, no change'**
  String get noChangeDue;

  /// No description provided for @product.
  ///
  /// In en, this message translates to:
  /// **'Product'**
  String get product;

  /// No description provided for @itemCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String itemCount(int count);

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @returnDisposition.
  ///
  /// In en, this message translates to:
  /// **'Returned item goes'**
  String get returnDisposition;

  /// No description provided for @scanReceipt.
  ///
  /// In en, this message translates to:
  /// **'Scan Supplier Receipt'**
  String get scanReceipt;

  /// No description provided for @receiptTipsTitle.
  ///
  /// In en, this message translates to:
  /// **'Tips for a clear receipt photo'**
  String get receiptTipsTitle;

  /// No description provided for @receiptTipFlat.
  ///
  /// In en, this message translates to:
  /// **'Place the receipt on a flat, dark surface.'**
  String get receiptTipFlat;

  /// No description provided for @receiptTipLight.
  ///
  /// In en, this message translates to:
  /// **'Use bright, even light and avoid shadows.'**
  String get receiptTipLight;

  /// No description provided for @receiptTipFrame.
  ///
  /// In en, this message translates to:
  /// **'Keep the whole receipt in the frame.'**
  String get receiptTipFrame;

  /// No description provided for @takeReceiptPhoto.
  ///
  /// In en, this message translates to:
  /// **'Take photo'**
  String get takeReceiptPhoto;

  /// No description provided for @chooseReceiptPhoto.
  ///
  /// In en, this message translates to:
  /// **'Choose from gallery'**
  String get chooseReceiptPhoto;

  /// No description provided for @unfinishedScans.
  ///
  /// In en, this message translates to:
  /// **'Unfinished scans'**
  String get unfinishedScans;

  /// No description provided for @discardScanConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard this scan?'**
  String get discardScanConfirmTitle;

  /// No description provided for @discardScanConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'The photo and draft data will be deleted.'**
  String get discardScanConfirmMessage;

  /// No description provided for @retake.
  ///
  /// In en, this message translates to:
  /// **'Retake'**
  String get retake;

  /// No description provided for @continueLabel.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueLabel;

  /// No description provided for @receiptPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Preview receipt'**
  String get receiptPreviewTitle;

  /// No description provided for @receiptImageMissing.
  ///
  /// In en, this message translates to:
  /// **'Receipt image is missing. Retake the photo.'**
  String get receiptImageMissing;

  /// No description provided for @receiptImageLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the receipt photo. Retake it.'**
  String get receiptImageLoadFailed;

  /// No description provided for @cropReceiptFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not edit the photo. Try again.'**
  String get cropReceiptFailed;

  /// No description provided for @receiptCaptureFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not capture the receipt. Try again.'**
  String get receiptCaptureFailed;

  /// No description provided for @receiptProcessingTitle.
  ///
  /// In en, this message translates to:
  /// **'Reading receipt'**
  String get receiptProcessingTitle;

  /// No description provided for @readingReceipt.
  ///
  /// In en, this message translates to:
  /// **'Reading receipt…'**
  String get readingReceipt;

  /// No description provided for @receiptUnreadableTitle.
  ///
  /// In en, this message translates to:
  /// **'Photo unreadable'**
  String get receiptUnreadableTitle;

  /// No description provided for @receiptUnreadableMessage.
  ///
  /// In en, this message translates to:
  /// **'Not enough text or amounts were found. Retake the receipt on a flat surface in good light.'**
  String get receiptUnreadableMessage;

  /// No description provided for @receiptOcrFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Could not read the receipt'**
  String get receiptOcrFailedTitle;

  /// No description provided for @receiptOcrFailedMessage.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong while reading the photo. Try again or retake it.'**
  String get receiptOcrFailedMessage;

  /// No description provided for @saveOcrDump.
  ///
  /// In en, this message translates to:
  /// **'Save OCR dump'**
  String get saveOcrDump;

  /// No description provided for @ocrDumpSaved.
  ///
  /// In en, this message translates to:
  /// **'OCR dump saved: {path}'**
  String ocrDumpSaved(String path);

  /// No description provided for @ocrDumpFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the OCR dump.'**
  String get ocrDumpFailed;

  /// No description provided for @cameraPermissionNeeded.
  ///
  /// In en, this message translates to:
  /// **'Camera permission is needed to photograph receipts.'**
  String get cameraPermissionNeeded;

  /// No description provided for @openSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get openSettings;

  /// No description provided for @receiptReviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Review receipt'**
  String get receiptReviewTitle;

  /// No description provided for @receiptSupplierName.
  ///
  /// In en, this message translates to:
  /// **'Supplier name'**
  String get receiptSupplierName;

  /// No description provided for @receiptNumberLabel.
  ///
  /// In en, this message translates to:
  /// **'Receipt or invoice no.'**
  String get receiptNumberLabel;

  /// No description provided for @receiptDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Receipt date'**
  String get receiptDateLabel;

  /// No description provided for @receiptDateInvalid.
  ///
  /// In en, this message translates to:
  /// **'Use the format YYYY-MM-DD'**
  String get receiptDateInvalid;

  /// No description provided for @receiptPhoto.
  ///
  /// In en, this message translates to:
  /// **'Receipt photo'**
  String get receiptPhoto;

  /// No description provided for @receiptTapToEnlarge.
  ///
  /// In en, this message translates to:
  /// **'Tap to enlarge'**
  String get receiptTapToEnlarge;

  /// No description provided for @receiptItemsTitle.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get receiptItemsTitle;

  /// No description provided for @receiptNoLines.
  ///
  /// In en, this message translates to:
  /// **'No item lines were found. Add them by hand or retake the photo.'**
  String get receiptNoLines;

  /// No description provided for @receiptAddLine.
  ///
  /// In en, this message translates to:
  /// **'Add line'**
  String get receiptAddLine;

  /// No description provided for @receiptTotalsTitle.
  ///
  /// In en, this message translates to:
  /// **'Totals'**
  String get receiptTotalsTitle;

  /// No description provided for @receiptPrintedSubtotal.
  ///
  /// In en, this message translates to:
  /// **'Printed subtotal'**
  String get receiptPrintedSubtotal;

  /// No description provided for @receiptPrintedDiscount.
  ///
  /// In en, this message translates to:
  /// **'Discount'**
  String get receiptPrintedDiscount;

  /// No description provided for @receiptPrintedTax.
  ///
  /// In en, this message translates to:
  /// **'VAT / tax'**
  String get receiptPrintedTax;

  /// No description provided for @receiptPrintedTotal.
  ///
  /// In en, this message translates to:
  /// **'Printed total'**
  String get receiptPrintedTotal;

  /// No description provided for @receiptComputedTotal.
  ///
  /// In en, this message translates to:
  /// **'Lines added up'**
  String get receiptComputedTotal;

  /// No description provided for @receiptPurchaseAmount.
  ///
  /// In en, this message translates to:
  /// **'Purchase amount'**
  String get receiptPurchaseAmount;

  /// No description provided for @receiptVatOnTop.
  ///
  /// In en, this message translates to:
  /// **'VAT was added on top of prices'**
  String get receiptVatOnTop;

  /// No description provided for @receiptVatOnTopHint.
  ///
  /// In en, this message translates to:
  /// **'Turn on only if the total is the item prices plus VAT. The VAT is then added to item costs.'**
  String get receiptVatOnTopHint;

  /// No description provided for @receiptReviewAndConfirm.
  ///
  /// In en, this message translates to:
  /// **'Review and confirm'**
  String get receiptReviewAndConfirm;

  /// No description provided for @receiptValueMissing.
  ///
  /// In en, this message translates to:
  /// **'Missing'**
  String get receiptValueMissing;

  /// No description provided for @receiptValueComputed.
  ///
  /// In en, this message translates to:
  /// **'Computed'**
  String get receiptValueComputed;

  /// No description provided for @receiptValueEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit {field}'**
  String receiptValueEdit(String field);

  /// No description provided for @receiptDraftUnreadable.
  ///
  /// In en, this message translates to:
  /// **'This scan\'s saved data could not be read. Discard it and scan again.'**
  String get receiptDraftUnreadable;

  /// No description provided for @receiptScanClosed.
  ///
  /// In en, this message translates to:
  /// **'This scan is already finished.'**
  String get receiptScanClosed;

  /// No description provided for @lineStatusMatched.
  ///
  /// In en, this message translates to:
  /// **'Matched'**
  String get lineStatusMatched;

  /// No description provided for @lineStatusNeedsReview.
  ///
  /// In en, this message translates to:
  /// **'Needs review'**
  String get lineStatusNeedsReview;

  /// No description provided for @lineStatusUnmatched.
  ///
  /// In en, this message translates to:
  /// **'Unmatched'**
  String get lineStatusUnmatched;

  /// No description provided for @lineStatusManual.
  ///
  /// In en, this message translates to:
  /// **'Manually corrected'**
  String get lineStatusManual;

  /// No description provided for @lineStatusSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get lineStatusSkipped;

  /// No description provided for @lineNoProduct.
  ///
  /// In en, this message translates to:
  /// **'No product yet'**
  String get lineNoProduct;

  /// No description provided for @lineNewProduct.
  ///
  /// In en, this message translates to:
  /// **'New product: {name}'**
  String lineNewProduct(String name);

  /// No description provided for @lineSuggestedProduct.
  ///
  /// In en, this message translates to:
  /// **'Suggested: {name}'**
  String lineSuggestedProduct(String name);

  /// No description provided for @lineStock.
  ///
  /// In en, this message translates to:
  /// **'{qty} × {pack} = {stock} stock units'**
  String lineStock(String qty, int pack, String stock);

  /// No description provided for @lineCostPerUnit.
  ///
  /// In en, this message translates to:
  /// **'{amount} per stock unit'**
  String lineCostPerUnit(String amount);

  /// No description provided for @lineNumber.
  ///
  /// In en, this message translates to:
  /// **'Line {number}'**
  String lineNumber(int number);

  /// No description provided for @lineEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit line'**
  String get lineEdit;

  /// No description provided for @lineChooseProduct.
  ///
  /// In en, this message translates to:
  /// **'Choose product'**
  String get lineChooseProduct;

  /// No description provided for @lineConfirmSuggestion.
  ///
  /// In en, this message translates to:
  /// **'Use suggested product'**
  String get lineConfirmSuggestion;

  /// No description provided for @lineCreateProduct.
  ///
  /// In en, this message translates to:
  /// **'Create product'**
  String get lineCreateProduct;

  /// No description provided for @lineSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip (not inventory)'**
  String get lineSkip;

  /// No description provided for @lineUnskip.
  ///
  /// In en, this message translates to:
  /// **'Count as inventory'**
  String get lineUnskip;

  /// No description provided for @lineRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove (OCR mistake)'**
  String get lineRemove;

  /// No description provided for @lineRemoved.
  ///
  /// In en, this message translates to:
  /// **'Line removed'**
  String get lineRemoved;

  /// No description provided for @lineReasonsTitle.
  ///
  /// In en, this message translates to:
  /// **'Why this line needs a look'**
  String get lineReasonsTitle;

  /// No description provided for @lineReasonsNone.
  ///
  /// In en, this message translates to:
  /// **'Nothing to check on this line.'**
  String get lineReasonsNone;

  /// No description provided for @reasonArithmeticMismatch.
  ///
  /// In en, this message translates to:
  /// **'Quantity × price does not equal the line total.'**
  String get reasonArithmeticMismatch;

  /// No description provided for @reasonDerivedValue.
  ///
  /// In en, this message translates to:
  /// **'A value was computed from the other numbers, not read from the receipt.'**
  String get reasonDerivedValue;

  /// No description provided for @reasonMissingQuantity.
  ///
  /// In en, this message translates to:
  /// **'The quantity could not be read.'**
  String get reasonMissingQuantity;

  /// No description provided for @reasonMissingUnitPrice.
  ///
  /// In en, this message translates to:
  /// **'The price per unit could not be read.'**
  String get reasonMissingUnitPrice;

  /// No description provided for @reasonMissingLineTotal.
  ///
  /// In en, this message translates to:
  /// **'The line total could not be read.'**
  String get reasonMissingLineTotal;

  /// No description provided for @reasonLowOcrConfidence.
  ///
  /// In en, this message translates to:
  /// **'The text was hard to read. Compare it with the photo.'**
  String get reasonLowOcrConfidence;

  /// No description provided for @reasonNormalizedDigits.
  ///
  /// In en, this message translates to:
  /// **'Letters that look like numbers were read as numbers (for example O as 0).'**
  String get reasonNormalizedDigits;

  /// No description provided for @reasonFuzzyMatch.
  ///
  /// In en, this message translates to:
  /// **'The product is a guess from a similar name. Confirm or change it.'**
  String get reasonFuzzyMatch;

  /// No description provided for @reasonMultipleCandidates.
  ///
  /// In en, this message translates to:
  /// **'Several products look alike. Pick the right one.'**
  String get reasonMultipleCandidates;

  /// No description provided for @reasonUnmatched.
  ///
  /// In en, this message translates to:
  /// **'No product matches this line. Choose or create one, or skip the line.'**
  String get reasonUnmatched;

  /// No description provided for @reasonZeroPrice.
  ///
  /// In en, this message translates to:
  /// **'The line total is zero (free goods).'**
  String get reasonZeroPrice;

  /// No description provided for @reasonAmbiguousDate.
  ///
  /// In en, this message translates to:
  /// **'The date can be read two ways. It was read month first.'**
  String get reasonAmbiguousDate;

  /// No description provided for @reasonFutureDate.
  ///
  /// In en, this message translates to:
  /// **'The receipt date is in the future.'**
  String get reasonFutureDate;

  /// No description provided for @reasonMissingDate.
  ///
  /// In en, this message translates to:
  /// **'The receipt date could not be read.'**
  String get reasonMissingDate;

  /// No description provided for @reasonTotalMismatch.
  ///
  /// In en, this message translates to:
  /// **'The lines do not add up to the printed total.'**
  String get reasonTotalMismatch;

  /// No description provided for @reasonPossibleDuplicate.
  ///
  /// In en, this message translates to:
  /// **'This receipt may already be saved.'**
  String get reasonPossibleDuplicate;

  /// No description provided for @reasonVatAddedOnTop.
  ///
  /// In en, this message translates to:
  /// **'VAT was added on top of the prices.'**
  String get reasonVatAddedOnTop;

  /// No description provided for @reasonAliasProductArchived.
  ///
  /// In en, this message translates to:
  /// **'This line used to match a product that is now archived.'**
  String get reasonAliasProductArchived;

  /// No description provided for @lineEditorAddTitle.
  ///
  /// In en, this message translates to:
  /// **'Add line'**
  String get lineEditorAddTitle;

  /// No description provided for @lineDescription.
  ///
  /// In en, this message translates to:
  /// **'Description on receipt'**
  String get lineDescription;

  /// No description provided for @linePackSize.
  ///
  /// In en, this message translates to:
  /// **'Pack size'**
  String get linePackSize;

  /// No description provided for @linePackSizeHint.
  ///
  /// In en, this message translates to:
  /// **'Stock units in one purchased unit, e.g. 72 for a case of 72.'**
  String get linePackSizeHint;

  /// No description provided for @linePackSizeFromAlias.
  ///
  /// In en, this message translates to:
  /// **'Remembered from your last purchase of this item.'**
  String get linePackSizeFromAlias;

  /// No description provided for @lineTotalLabel.
  ///
  /// In en, this message translates to:
  /// **'Line total'**
  String get lineTotalLabel;

  /// No description provided for @lineArithmetic.
  ///
  /// In en, this message translates to:
  /// **'{qty} × {price} = {result}'**
  String lineArithmetic(String qty, String price, String result);

  /// No description provided for @lineArithmeticOk.
  ///
  /// In en, this message translates to:
  /// **'Matches the line total.'**
  String get lineArithmeticOk;

  /// No description provided for @lineArithmeticMismatch.
  ///
  /// In en, this message translates to:
  /// **'The line total says {total}. Which value is right?'**
  String lineArithmeticMismatch(String total);

  /// No description provided for @lineUseComputedTotal.
  ///
  /// In en, this message translates to:
  /// **'Line total is {amount}'**
  String lineUseComputedTotal(String amount);

  /// No description provided for @lineUseComputedUnitPrice.
  ///
  /// In en, this message translates to:
  /// **'Price per unit is {amount}'**
  String lineUseComputedUnitPrice(String amount);

  /// No description provided for @lineWholeNumber.
  ///
  /// In en, this message translates to:
  /// **'Enter a whole number greater than 0'**
  String get lineWholeNumber;

  /// No description provided for @lineProductRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose a product, create one, or skip this line.'**
  String get lineProductRequired;

  /// No description provided for @productPickerSearch.
  ///
  /// In en, this message translates to:
  /// **'Search products'**
  String get productPickerSearch;

  /// No description provided for @productPickerSuggestions.
  ///
  /// In en, this message translates to:
  /// **'Suggestions'**
  String get productPickerSuggestions;

  /// No description provided for @productPickerPending.
  ///
  /// In en, this message translates to:
  /// **'New products on this receipt'**
  String get productPickerPending;

  /// No description provided for @productPickerAll.
  ///
  /// In en, this message translates to:
  /// **'All products'**
  String get productPickerAll;

  /// No description provided for @productPickerEmpty.
  ///
  /// In en, this message translates to:
  /// **'No products found.'**
  String get productPickerEmpty;

  /// No description provided for @productPickerCreate.
  ///
  /// In en, this message translates to:
  /// **'Create new product'**
  String get productPickerCreate;

  /// No description provided for @nearMatchesTitle.
  ///
  /// In en, this message translates to:
  /// **'Is it one of these?'**
  String get nearMatchesTitle;

  /// No description provided for @nearMatchesMessage.
  ///
  /// In en, this message translates to:
  /// **'These products look similar. Using one avoids a duplicate product.'**
  String get nearMatchesMessage;

  /// No description provided for @nearMatchesCreateAnyway.
  ///
  /// In en, this message translates to:
  /// **'Create new anyway'**
  String get nearMatchesCreateAnyway;

  /// No description provided for @confirmPurchaseTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm purchase'**
  String get confirmPurchaseTitle;

  /// No description provided for @confirmLines.
  ///
  /// In en, this message translates to:
  /// **'Lines'**
  String get confirmLines;

  /// No description provided for @confirmExistingProducts.
  ///
  /// In en, this message translates to:
  /// **'Existing products'**
  String get confirmExistingProducts;

  /// No description provided for @confirmNewProducts.
  ///
  /// In en, this message translates to:
  /// **'New products'**
  String get confirmNewProducts;

  /// No description provided for @confirmSkippedLines.
  ///
  /// In en, this message translates to:
  /// **'Skipped lines'**
  String get confirmSkippedLines;

  /// No description provided for @confirmWarningsTitle.
  ///
  /// In en, this message translates to:
  /// **'Check before confirming'**
  String get confirmWarningsTitle;

  /// No description provided for @confirmNoWarnings.
  ///
  /// In en, this message translates to:
  /// **'No warnings. The receipt adds up.'**
  String get confirmNoWarnings;

  /// No description provided for @confirmBlockingTitle.
  ///
  /// In en, this message translates to:
  /// **'Fix these first'**
  String get confirmBlockingTitle;

  /// No description provided for @confirmPurchaseAction.
  ///
  /// In en, this message translates to:
  /// **'Confirm Purchase and Update Inventory'**
  String get confirmPurchaseAction;

  /// No description provided for @confirmFailed.
  ///
  /// In en, this message translates to:
  /// **'The purchase was not saved and your inventory did not change. Try again.'**
  String get confirmFailed;

  /// No description provided for @warningArithmetic.
  ///
  /// In en, this message translates to:
  /// **'Line {line}: quantity × price is {computed}, but the line total is {printed}. The line total is used.'**
  String warningArithmetic(int line, String computed, String printed);

  /// No description provided for @warningZeroPrice.
  ///
  /// In en, this message translates to:
  /// **'Line {line} costs nothing (free goods).'**
  String warningZeroPrice(int line);

  /// No description provided for @warningSubtotal.
  ///
  /// In en, this message translates to:
  /// **'Lines add up to {computed}, but the printed subtotal is {printed}.'**
  String warningSubtotal(String computed, String printed);

  /// No description provided for @warningTotal.
  ///
  /// In en, this message translates to:
  /// **'The purchase comes to {computed}, but the printed total is {printed}.'**
  String warningTotal(String computed, String printed);

  /// No description provided for @warningVatOnTop.
  ///
  /// In en, this message translates to:
  /// **'VAT is added on top of the item prices and spread across their costs.'**
  String get warningVatOnTop;

  /// No description provided for @warningMissingDate.
  ///
  /// In en, this message translates to:
  /// **'The receipt has no date.'**
  String get warningMissingDate;

  /// No description provided for @warningFutureDate.
  ///
  /// In en, this message translates to:
  /// **'The receipt date is in the future.'**
  String get warningFutureDate;

  /// No description provided for @warningAmbiguousDate.
  ///
  /// In en, this message translates to:
  /// **'The date could be read two ways. Check it.'**
  String get warningAmbiguousDate;

  /// No description provided for @warningDuplicate.
  ///
  /// In en, this message translates to:
  /// **'This may be the same receipt as purchase {numbers}.'**
  String warningDuplicate(String numbers);

  /// No description provided for @blockNoItems.
  ///
  /// In en, this message translates to:
  /// **'Keep at least one item line that is not skipped.'**
  String get blockNoItems;

  /// No description provided for @blockNoProduct.
  ///
  /// In en, this message translates to:
  /// **'Line {line}: choose or confirm a product.'**
  String blockNoProduct(int line);

  /// No description provided for @blockQuantity.
  ///
  /// In en, this message translates to:
  /// **'Line {line}: enter a quantity greater than 0.'**
  String blockQuantity(int line);

  /// No description provided for @blockLineTotal.
  ///
  /// In en, this message translates to:
  /// **'Line {line}: enter the line total.'**
  String blockLineTotal(int line);

  /// No description provided for @blockPackSize.
  ///
  /// In en, this message translates to:
  /// **'Line {line}: pack size must be at least 1.'**
  String blockPackSize(int line);

  /// No description provided for @blockDiscount.
  ///
  /// In en, this message translates to:
  /// **'The discount is bigger than the item lines.'**
  String get blockDiscount;

  /// No description provided for @purchaseSavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Purchase saved'**
  String get purchaseSavedTitle;

  /// No description provided for @purchaseSavedNumber.
  ///
  /// In en, this message translates to:
  /// **'{number} · Inventory updated'**
  String purchaseSavedNumber(String number);

  /// No description provided for @purchaseAlreadySaved.
  ///
  /// In en, this message translates to:
  /// **'This receipt was already saved. Stock was not added again.'**
  String get purchaseAlreadySaved;

  /// No description provided for @purchaseSavedLines.
  ///
  /// In en, this message translates to:
  /// **'What was recorded'**
  String get purchaseSavedLines;

  /// No description provided for @receiptDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get receiptDone;

  /// No description provided for @confirmErrorProductMissing.
  ///
  /// In en, this message translates to:
  /// **'Line {line}: this product no longer exists. Choose another product.'**
  String confirmErrorProductMissing(int line);

  /// No description provided for @confirmErrorProductArchived.
  ///
  /// In en, this message translates to:
  /// **'Line {line}: {name} is archived. Choose another product.'**
  String confirmErrorProductArchived(int line, String name);

  /// No description provided for @confirmErrorUnit.
  ///
  /// In en, this message translates to:
  /// **'Line {line}: the unit is not one of {name}\'s units. Choose the product again.'**
  String confirmErrorUnit(int line, String name);

  /// No description provided for @confirmErrorNoBaseUnit.
  ///
  /// In en, this message translates to:
  /// **'{name} has no base unit. Fix the product in Products first.'**
  String confirmErrorNoBaseUnit(String name);

  /// No description provided for @confirmErrorNotRead.
  ///
  /// In en, this message translates to:
  /// **'This receipt has not been read yet. Go back and review the items.'**
  String get confirmErrorNotRead;

  /// No description provided for @lineEditorGone.
  ///
  /// In en, this message translates to:
  /// **'This line is no longer on the receipt. Go back to see the current lines.'**
  String get lineEditorGone;

  /// No description provided for @receiptFixToContinue.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Fix 1 item first} other{Fix {count} items first}}'**
  String receiptFixToContinue(int count);

  /// No description provided for @lineActions.
  ///
  /// In en, this message translates to:
  /// **'Actions for line {number}'**
  String lineActions(int number);

  /// No description provided for @receiptFilterAttention.
  ///
  /// In en, this message translates to:
  /// **'To check ({count})'**
  String receiptFilterAttention(int count);

  /// No description provided for @receiptFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All ({count})'**
  String receiptFilterAll(int count);

  /// No description provided for @receiptAllChecked.
  ///
  /// In en, this message translates to:
  /// **'Every line is checked. Tap All to see them.'**
  String get receiptAllChecked;

  /// No description provided for @receiptAcceptSuggestions.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Use 1 suggested product} other{Use {count} suggested products}}'**
  String receiptAcceptSuggestions(int count);

  /// No description provided for @receiptSuggestionsAccepted.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 suggestion used} other{{count} suggestions used}}'**
  String receiptSuggestionsAccepted(int count);

  /// No description provided for @confirmCheckingDuplicates.
  ///
  /// In en, this message translates to:
  /// **'Checking for duplicate receipts…'**
  String get confirmCheckingDuplicates;

  /// No description provided for @confirmSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get confirmSaving;

  /// No description provided for @receiptDraftNotRead.
  ///
  /// In en, this message translates to:
  /// **'Not read yet'**
  String get receiptDraftNotRead;

  /// No description provided for @receiptDraftNoSupplier.
  ///
  /// In en, this message translates to:
  /// **'Supplier not set'**
  String get receiptDraftNoSupplier;

  /// No description provided for @receiptDraftSummary.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item · {amount}} other{{count} items · {amount}}}'**
  String receiptDraftSummary(int count, String amount);

  /// No description provided for @receiptSupplierHint.
  ///
  /// In en, this message translates to:
  /// **'Type a supplier name'**
  String get receiptSupplierHint;

  /// No description provided for @receiptSupplierUseTyped.
  ///
  /// In en, this message translates to:
  /// **'Use “{name}”'**
  String receiptSupplierUseTyped(String name);

  /// No description provided for @receiptSupplierLeaveBlank.
  ///
  /// In en, this message translates to:
  /// **'Leave blank'**
  String get receiptSupplierLeaveBlank;

  /// No description provided for @receiptSupplierSavedList.
  ///
  /// In en, this message translates to:
  /// **'Saved suppliers'**
  String get receiptSupplierSavedList;

  /// No description provided for @receiptSupplierSavedBadge.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get receiptSupplierSavedBadge;

  /// No description provided for @purchaseSavedLineAdded.
  ///
  /// In en, this message translates to:
  /// **'Added {qty} to stock'**
  String purchaseSavedLineAdded(int qty);

  /// No description provided for @receiptMatchingProducts.
  ///
  /// In en, this message translates to:
  /// **'Matching products…'**
  String get receiptMatchingProducts;

  /// No description provided for @confirmStockUnits.
  ///
  /// In en, this message translates to:
  /// **'Stock units added'**
  String get confirmStockUnits;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'fil'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'fil':
      return AppLocalizationsFil();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
