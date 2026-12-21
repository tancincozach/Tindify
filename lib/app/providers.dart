import 'dart:io';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../core/database/app_database.dart';
import '../core/ids/id_generator.dart';
import '../core/time/clock.dart';
import '../features/backup/data/backup_service.dart';
import '../features/backup/data/csv_export_service.dart';
import '../features/cash/data/cash_service.dart';
import '../features/customers/data/customers_service.dart';
import '../features/expenses/data/expenses_service.dart';
import '../features/inventory/data/inventory_service.dart';
import '../features/onboarding/data/onboarding_service.dart';
import '../features/pos/data/sales_service.dart';
import '../features/products/data/catalog_service.dart';
import '../features/purchases/data/purchase_confirm_service.dart';
import '../features/receipt_scanning/data/receipt_camera_permission.dart';
import '../features/receipt_scanning/data/receipt_capture_services.dart';
import '../features/receipt_scanning/data/receipt_draft_store.dart';
import '../features/receipt_scanning/data/receipt_image_store.dart';
import '../features/receipt_scanning/data/receipt_ocr_dump_service.dart';
import '../features/receipt_scanning/data/receipt_ocr_service.dart';
import '../features/receipt_scanning/data/product_matching_service.dart';
import '../features/receipt_scanning/data/receipt_purchase_importer.dart';
import '../features/receipt_scanning/domain/ocr_result.dart';
import '../features/receipt_scanning/domain/parsed_receipt.dart';
import '../features/receipt_scanning/domain/receipt_parser_service.dart';
import '../features/reports/data/reports_service.dart';
import '../features/sales/data/sales_return_service.dart';
import '../features/settings/data/pricing_settings_service.dart';
import '../features/settings/data/security_service.dart';

final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('databaseProvider must be overridden'),
);

final databaseFileProvider = Provider<String>(
  (ref) => throw UnimplementedError('databaseFileProvider must be overridden'),
);

final secretStoreProvider = Provider<SecretStore>(
  (ref) => const FlutterSecureSecretStore(),
);

final securityServiceProvider = Provider<SecurityService>(
  (ref) => SecurityService(
    ref.watch(databaseProvider),
    ref.watch(idGeneratorProvider),
    ref.watch(clockProvider),
    ref.watch(secretStoreProvider),
  ),
);

final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(
    ref.watch(databaseProvider),
    ref.watch(databaseFileProvider),
    appVersion: '1.0.0',
    receiptImageRoot: ref.watch(receiptImageRootProvider),
  ),
);

final csvExportServiceProvider = Provider<CsvExportService>(
  (ref) => CsvExportService(ref.watch(databaseProvider)),
);

final clockProvider = Provider<Clock>((ref) => const SystemClock());

final idGeneratorProvider = Provider<IdGenerator>(
  (ref) => const UuidV7Generator(),
);

final cashServiceProvider = Provider<CashService>(
  (ref) => CashService(
    ref.watch(databaseProvider),
    ref.watch(idGeneratorProvider),
    ref.watch(clockProvider),
  ),
);

final onboardingServiceProvider = Provider<OnboardingService>(
  (ref) => OnboardingService(
    ref.watch(databaseProvider),
    ref.watch(idGeneratorProvider),
    ref.watch(clockProvider),
  ),
);

final catalogServiceProvider = Provider<CatalogService>(
  (ref) => CatalogService(
    ref.watch(databaseProvider),
    ref.watch(idGeneratorProvider),
    ref.watch(clockProvider),
  ),
);

final inventoryServiceProvider = Provider<InventoryService>(
  (ref) => InventoryService(
    ref.watch(databaseProvider),
    ref.watch(idGeneratorProvider),
    ref.watch(clockProvider),
    ref.watch(cashServiceProvider),
  ),
);

final salesServiceProvider = Provider<SalesService>(
  (ref) => SalesService(
    ref.watch(databaseProvider),
    ref.watch(idGeneratorProvider),
    ref.watch(clockProvider),
    ref.watch(cashServiceProvider),
  ),
);

final salesReturnServiceProvider = Provider<SalesReturnService>(
  (ref) => SalesReturnService(
    ref.watch(databaseProvider),
    ref.watch(idGeneratorProvider),
    ref.watch(clockProvider),
    ref.watch(cashServiceProvider),
  ),
);

final customersServiceProvider = Provider<CustomersService>(
  (ref) => CustomersService(
    ref.watch(databaseProvider),
    ref.watch(idGeneratorProvider),
    ref.watch(clockProvider),
    ref.watch(cashServiceProvider),
  ),
);

final expensesServiceProvider = Provider<ExpensesService>(
  (ref) => ExpensesService(
    ref.watch(databaseProvider),
    ref.watch(idGeneratorProvider),
    ref.watch(clockProvider),
    ref.watch(cashServiceProvider),
  ),
);

final reportsServiceProvider = Provider<ReportsService>(
  (ref) => ReportsService(ref.watch(databaseProvider)),
);

final storeProvider = StreamProvider<Store?>(
  (ref) => ref.watch(databaseProvider).watchStore(),
);

final pricingSettingsServiceProvider = Provider<PricingSettingsService>(
  (ref) => PricingSettingsService(
    ref.watch(databaseProvider),
    ref.watch(idGeneratorProvider),
    ref.watch(clockProvider),
  ),
);

/// Store-wide default profit percentage in basis points (300 = 3%).
final defaultProfitBpProvider = StreamProvider<int>(
  (ref) => ref.watch(pricingSettingsServiceProvider).watchDefaultProfitBp(),
);

final purchaseConfirmServiceProvider = Provider<PurchaseConfirmService>(
  (ref) => PurchaseConfirmService(
    ref.watch(databaseProvider),
    ref.watch(idGeneratorProvider),
    ref.watch(clockProvider),
    ref.watch(catalogServiceProvider),
  ),
);

final receiptImageRootProvider = Provider<Directory>(
  (ref) =>
      throw UnimplementedError('receiptImageRootProvider must be overridden'),
);

final receiptImageStoreProvider = Provider<ReceiptImageStore>(
  (ref) => ReceiptImageStore(ref.watch(receiptImageRootProvider)),
);

final receiptImagePickerProvider = Provider<ReceiptImagePicker>(
  (ref) => ImagePickerReceiptPicker(),
);

final receiptCameraPermissionProvider = Provider<ReceiptCameraPermission>(
  (ref) => const PlatformReceiptCameraPermission(),
);

final receiptImageCropperProvider = Provider<ReceiptImageCropper>(
  (ref) => const ImageCropperReceiptCropper(),
);

final receiptOcrServiceProvider = Provider<ReceiptOcrService>(
  (ref) => const MlKitReceiptOcrService(),
);

final receiptDraftStoreProvider = Provider<ReceiptDraftStore>(
  (ref) => ReceiptDraftStore(
    ref.watch(databaseProvider),
    ref.watch(idGeneratorProvider),
    ref.watch(clockProvider),
    ref.watch(receiptImageStoreProvider),
  ),
);

final receiptOcrDumpServiceProvider = Provider<ReceiptOcrDumpService>(
  (ref) => ReceiptOcrDumpService(getExternalStorageDirectory),
);

final productMatchingServiceProvider = Provider<ProductMatchingService>(
  (ref) => ProductMatchingService(ref.watch(databaseProvider)),
);

final receiptPurchaseImporterProvider = Provider<ReceiptPurchaseImporter>(
  (ref) => ReceiptPurchaseImporter(
    ref.watch(databaseProvider),
    ref.watch(receiptDraftStoreProvider),
    ref.watch(receiptImageStoreProvider),
    ref.watch(purchaseConfirmServiceProvider),
  ),
);

/// Parses OCR output into a receipt. Runs the pure-Dart parser in a
/// background isolate so large receipts never block the UI thread.
typedef ReceiptParseRunner = Future<ParsedReceipt> Function(
  OcrResult ocr,
  DateTime today,
);

final receiptParseRunnerProvider = Provider<ReceiptParseRunner>(
  (ref) =>
      (ocr, today) => compute(_parseReceiptInBackground, (ocr, today)),
);

ParsedReceipt _parseReceiptInBackground((OcrResult, DateTime) input) =>
    const ReceiptParserService().parse(input.$1, today: input.$2);
