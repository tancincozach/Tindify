import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tindify/app/localization/generated/app_localizations.dart';
import 'package:tindify/app/providers.dart';
import 'package:tindify/app/theme/app_theme.dart';
import 'package:tindify/app/theme/tindify_tokens.dart';
import 'package:tindify/core/database/app_database.dart';
import 'package:tindify/core/widgets/app_components.dart';
import 'package:tindify/features/receipt_scanning/data/receipt_draft_store.dart';
import 'package:tindify/features/receipt_scanning/data/receipt_image_store.dart';
import 'package:tindify/features/receipt_scanning/domain/ocr_result.dart';
import 'package:tindify/features/receipt_scanning/domain/parsed_receipt.dart';
import 'package:tindify/features/receipt_scanning/domain/product_match.dart';
import 'package:tindify/features/receipt_scanning/domain/receipt_draft_state.dart';
import 'package:tindify/features/receipt_scanning/domain/review_reason.dart';
import 'package:tindify/features/receipt_scanning/presentation/receipt_capture_screen.dart';
import 'package:tindify/features/receipt_scanning/presentation/receipt_confirm_screen.dart';
import 'package:tindify/features/receipt_scanning/presentation/receipt_line_editor_screen.dart';
import 'package:tindify/features/receipt_scanning/presentation/receipt_preview_screen.dart';
import 'package:tindify/features/receipt_scanning/presentation/receipt_processing_screen.dart';
import 'package:tindify/features/receipt_scanning/presentation/receipt_review_screen.dart';
import 'package:tindify/features/receipt_scanning/presentation/receipt_scan_routes.dart';

import '../helpers/test_helpers.dart';

/// Lets real async work (drift, isolates) run between frames.
Future<void> settleIo(WidgetTester tester, {int rounds = 30}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump(const Duration(milliseconds: 15));
  }
  await tester.pumpAndSettle();
}

Future<void> tapIo(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await settleIo(tester);
}

OcrResult readableOcr() {
  const text = 'TOTAL 123.45';
  const box = OcrRect(left: 0, top: 0, right: 100, bottom: 20);
  return const OcrResult(
    imageWidth: 400,
    imageHeight: 300,
    blocks: [
      OcrBlock(
        text: text,
        boundingBox: box,
        cornerPoints: [],
        lines: [
          OcrLine(
            text: text,
            boundingBox: box,
            cornerPoints: [],
            elements: [
              OcrElement(text: text, boundingBox: box, cornerPoints: []),
            ],
          ),
        ],
      ),
    ],
  );
}

void main() {
  late TestHarness h;
  late Directory root;
  late String cokeId;
  late String spriteId;

  setUp(() async {
    h = await TestHarness.create();
    await h.onboarded();
    root = await Directory.systemTemp.createTemp('tindify_review_images_');
    cokeId = await h.createSimpleProduct(name: 'Coke', openingQty: 0);
    spriteId = await h.createSimpleProduct(name: 'Sprite', openingQty: 0);
    TindifyColors.use(Brightness.light);
  });

  tearDown(() async {
    await h.db.close();
    await root.delete(recursive: true);
  });

  ReceiptDraftStore store() =>
      ReceiptDraftStore(h.db, h.ids, h.clock, ReceiptImageStore(root));

  DraftLine matched({String id = 'matched'}) => DraftLine(
    id: id,
    description: const ReceiptValue.read('COKE 1.5L'),
    quantity: const ReceiptValue.read(2),
    unitPriceCentavos: const ReceiptValue.read(7500),
    lineTotalCentavos: const ReceiptValue.read(15000),
    productId: cokeId,
    productName: 'Coke',
    matchMethod: MatchMethod.exactName,
    productConfirmed: true,
  );

  DraftLine suggested({String id = 'suggested'}) => DraftLine(
    id: id,
    description: const ReceiptValue.read('SPRTE 1L'),
    quantity: const ReceiptValue.read(1),
    unitPriceCentavos: const ReceiptValue.read(5000),
    lineTotalCentavos: const ReceiptValue.read(5000),
    productId: spriteId,
    productName: 'Sprite',
    matchMethod: MatchMethod.fuzzy,
    candidates: [
      MatchCandidate(productId: spriteId, productName: 'Sprite', score: 0.8),
    ],
    matchReasons: const {ReviewReason.fuzzyMatch},
  );

  DraftLine unmatched() => const DraftLine(
    id: 'unmatched',
    description: ReceiptValue.read('MYSTERY ITEM'),
    quantity: ReceiptValue.read(1),
    unitPriceCentavos: ReceiptValue.read(1000),
    lineTotalCentavos: ReceiptValue.read(1000),
  );

  DraftLine manual() => matched(id: 'manual').copyWith(
    description: const ReceiptValue.entered('COKE MISMO'),
    userEdited: true,
  );

  DraftLine skipped() => const DraftLine(
    id: 'bag',
    description: ReceiptValue.read('PLASTIC BAG'),
    quantity: ReceiptValue.read(1),
    lineTotalCentavos: ReceiptValue.read(200),
    skipped: true,
  );

  ReceiptDraftState receipt(List<DraftLine> lines, {int? total}) =>
      ReceiptDraftState(
        supplierName: const ReceiptValue.read('ACME TRADING'),
        receiptNumber: const ReceiptValue.read('OR-0001'),
        receiptDate: const ReceiptValue.read('2026-12-18'),
        totalCentavos: total == null
            ? const ReceiptValue.missing()
            : ReceiptValue.read(total),
        lines: lines,
      );

  Future<String> seed(WidgetTester tester, ReceiptDraftState state) async {
    return (await tester.runAsync(() async {
      final s = store();
      final id = await s.createDraft();
      await s.saveDraftState(id, state.toJsonString());
      return id;
    }))!;
  }

  Future<ReceiptDraftState> savedState(WidgetTester tester, String id) async {
    final draft = await tester.runAsync(() => store().getDraft(id));
    return ReceiptDraftStore.decodeState(draft)!;
  }

  Future<void> pumpApp(
    WidgetTester tester,
    String location, {
    List<Override> overrides = const [],
  }) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    });
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: ReceiptScanRoutes.home,
          builder: (_, _) => const Scaffold(body: Text('inventory')),
        ),
        GoRoute(
          path: ReceiptScanRoutes.capture,
          builder: (_, _) => const ReceiptCaptureScreen(),
        ),
        GoRoute(
          path: ReceiptScanRoutes.previewPattern,
          builder: (_, s) =>
              ReceiptPreviewScreen(draftId: s.pathParameters['draftId']!),
        ),
        GoRoute(
          path: ReceiptScanRoutes.processingPattern,
          builder: (_, s) =>
              ReceiptProcessingScreen(draftId: s.pathParameters['draftId']!),
        ),
        GoRoute(
          path: ReceiptScanRoutes.reviewPattern,
          builder: (_, s) =>
              ReceiptReviewScreen(draftId: s.pathParameters['draftId']!),
        ),
        GoRoute(
          path: ReceiptScanRoutes.linePattern,
          builder: (_, s) => ReceiptLineEditorScreen(
            draftId: s.pathParameters['draftId']!,
            lineId: s.pathParameters['lineId']!,
          ),
        ),
        GoRoute(
          path: ReceiptScanRoutes.confirmPattern,
          builder: (_, s) =>
              ReceiptConfirmScreen(draftId: s.pathParameters['draftId']!),
        ),
        GoRoute(
          path: ReceiptScanRoutes.purchasePattern,
          builder: (_, s) => ReceiptPurchaseSavedScreen(
            purchaseId: s.pathParameters['purchaseId']!,
            alreadySaved: s.uri.queryParameters['existing'] == '1',
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(h.db),
          clockProvider.overrideWithValue(h.clock),
          idGeneratorProvider.overrideWithValue(h.ids),
          receiptImageRootProvider.overrideWithValue(root),
          ...overrides,
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await settleIo(tester);
  }

  Finder lineMenu(String lineId) => find.descendant(
    of: find.byKey(ValueKey(lineId)),
    matching: find.byIcon(Icons.more_vert),
  );

  Future<void> menuAction(
    WidgetTester tester,
    String lineId,
    String label,
  ) async {
    await tapIo(tester, lineMenu(lineId));
    await tapIo(tester, find.text(label).last);
  }

  /// The input under a form label; required labels render as "Label *".
  Finder field(String label) => find.descendant(
    of: find
        .ancestor(
          of: find.byWidgetPredicate(
            (w) =>
                w is Text &&
                (w.data ?? w.textSpan?.toPlainText() ?? '').startsWith(label),
          ),
          matching: find.byType(FieldLabel),
        )
        .first,
    matching: find.byType(TextFormField),
  );

  testWidgets('review shows every chip state and explains a chip', (
    tester,
  ) async {
    final id = await seed(
      tester,
      receipt([matched(), suggested(), unmatched(), manual(), skipped()]),
    );
    await pumpApp(tester, ReceiptScanRoutes.review(id));
    // Opens on the lines that need a look; the chips are all under "All".
    await tapIo(tester, find.text('All (5)'));

    for (final label in [
      'Matched',
      'Needs review',
      'Unmatched',
      'Manually corrected',
      'Skipped',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }

    await tapIo(tester, find.text('Needs review'));
    expect(find.text('Why this line needs a look'), findsOneWidget);
    await tapIo(tester, find.text('Use suggested product'));

    expect(find.text('Needs review'), findsNothing);
    final state = await savedState(tester, id);
    expect(state.lineById('suggested')!.productConfirmed, isTrue);
  });

  testWidgets('skip, remove with undo, and resume from the draft id', (
    tester,
  ) async {
    final id = await seed(tester, receipt([matched(), unmatched()]));
    await pumpApp(tester, ReceiptScanRoutes.review(id));

    await menuAction(tester, 'unmatched', 'Skip (not inventory)');
    expect(find.text('Skipped'), findsOneWidget);
    expect(
      (await savedState(tester, id)).lineById('unmatched')!.skipped,
      isTrue,
    );

    await menuAction(tester, 'matched', 'Remove (OCR mistake)');
    expect(find.byKey(const ValueKey('matched')), findsNothing);
    await tapIo(tester, find.text('Undo'));
    expect(find.byKey(const ValueKey('matched')), findsOneWidget);

    // A fresh screen built from the id shows the saved edits.
    await pumpApp(tester, ReceiptScanRoutes.review(id));
    expect(find.text('Skipped'), findsOneWidget);
    expect(find.text('Matched'), findsOneWidget);
  });

  testWidgets('line editor validates and resolves an arithmetic mismatch', (
    tester,
  ) async {
    final id = await seed(tester, receipt([matched()]));
    await pumpApp(tester, ReceiptScanRoutes.review(id));
    await menuAction(tester, 'matched', 'Edit line');

    await tester.enterText(field('Quantity'), '0');
    await tapIo(tester, find.text('Save'));
    expect(find.text('Enter a whole number greater than 0'), findsOneWidget);

    await tester.enterText(field('Quantity'), '3');
    await settleIo(tester, rounds: 2);
    expect(
      find.text('The line total says ₱150.00. Which value is right?'),
      findsOneWidget,
    );
    await tapIo(tester, find.text('Line total is ₱225.00'));
    expect(find.textContaining('Matches the line total.'), findsOneWidget);
    await tapIo(tester, find.text('Save'));

    expect(find.text('Manually corrected'), findsOneWidget);
    final line = (await savedState(tester, id)).lineById('matched')!;
    expect(line.quantity.value, 3);
    expect(line.quantity.source, FieldSource.entered);
    expect(line.lineTotalCentavos.value, 22500);
    expect(line.unitPriceCentavos.source, FieldSource.read);
  });

  testWidgets('editing a line that was removed meanwhile says so', (
    tester,
  ) async {
    final id = await seed(tester, receipt([matched(), unmatched()]));
    await pumpApp(tester, ReceiptScanRoutes.line(id, 'matched'));
    await tester.enterText(field('Quantity'), '5');
    // Removed elsewhere while the editor is open.
    await tester.runAsync(
      () => store().updateState(id, (s) => s.removeLine('matched')),
    );
    await tapIo(tester, find.text('Save'));

    expect(
      find.text(
        'This line is no longer on the receipt. Go back to see the current '
        'lines.',
      ),
      findsOneWidget,
    );
    final lines = (await savedState(tester, id)).lines;
    expect(lines.map((l) => l.id), ['unmatched']);
  });

  testWidgets('a saved supplier and the supplier name stay consistent', (
    tester,
  ) async {
    final supplierId = (await tester.runAsync(
      () => h.inventory.createSupplier(name: 'Puregold Wholesale'),
    ))!;
    final id = await seed(tester, receipt([matched()]));
    await pumpApp(tester, ReceiptScanRoutes.review(id));

    // One supplier control: the sheet lists saved suppliers under the field.
    await tapIo(tester, find.text('Supplier name'));
    await tapIo(tester, find.text('Puregold Wholesale'));
    var state = await savedState(tester, id);
    expect(state.supplierId, supplierId);
    expect(state.supplierName.value, 'Puregold Wholesale');
    expect(find.text('Saved'), findsOneWidget);

    // Typing a different name drops the saved-supplier link.
    await tapIo(tester, find.text('Puregold Wholesale'));
    await tester.enterText(find.byType(TextField), 'Another Supplier');
    await tester.pump();
    await tapIo(tester, find.text('Use “Another Supplier”'));
    state = await savedState(tester, id);
    expect(state.supplierName.value, 'Another Supplier');
    expect(state.supplierId, isNull);
    expect(find.text('Saved'), findsNothing);

    // Typing a saved supplier's exact name links it again.
    await tapIo(tester, find.text('Another Supplier'));
    await tester.enterText(find.byType(TextField), 'puregold wholesale');
    await tester.pump();
    await tapIo(tester, find.text('Use “puregold wholesale”'));
    state = await savedState(tester, id);
    expect(state.supplierId, supplierId);
    expect(state.supplierName.value, 'Puregold Wholesale');
  });

  testWidgets('undo still restores a line after leaving the review screen', (
    tester,
  ) async {
    final id = await seed(tester, receipt([matched(), unmatched()]));
    await pumpApp(tester, ReceiptScanRoutes.review(id));
    await menuAction(tester, 'unmatched', 'Remove (OCR mistake)');
    // Leave the feature so the review screen is disposed; the snackbar is
    // shown by the app-wide messenger and survives.
    GoRouter.of(tester.element(find.byType(ReceiptReviewScreen)))
        .go(ReceiptScanRoutes.home);
    await settleIo(tester, rounds: 5);
    expect(find.byType(ReceiptReviewScreen), findsNothing);

    await tapIo(tester, find.text('Undo'));
    final lines = (await savedState(tester, id)).lines;
    expect(lines.map((l) => l.id), ['matched', 'unmatched']);
  });

  testWidgets('add a line, create its product, confirm once, then leave', (
    tester,
  ) async {
    final id = await seed(tester, receipt([matched()]));
    await pumpApp(tester, ReceiptScanRoutes.review(id));

    await tapIo(tester, find.text('Add line'));
    await tester.enterText(field('Description on receipt'), 'SAFEGUARD SOAP');
    await tester.enterText(field('Quantity'), '2');
    await tester.enterText(field('Price per unit'), '30');
    await tester.enterText(field('Line total'), '60');
    await settleIo(tester, rounds: 2);

    await tapIo(tester, find.text('Create product'));
    final dialog = find.byType(Dialog);
    expect(dialog, findsOneWidget);
    await tester.enterText(field('Selling price per piece'), '40');
    await tapIo(
      tester,
      find.descendant(of: dialog, matching: find.text('Save')),
    );
    expect(find.text('New product: SAFEGUARD SOAP'), findsOneWidget);
    await tapIo(tester, find.text('Save'));

    final lines = (await savedState(tester, id)).lines;
    expect(lines, hasLength(2));
    expect(lines.last.userAdded, isTrue);
    expect(lines.last.newProduct?.name, 'SAFEGUARD SOAP');

    await tapIo(tester, find.textContaining('Review and confirm'));
    expect(find.text('Confirm purchase'), findsOneWidget);
    final confirm = find.text('Confirm Purchase and Update Inventory');
    await tester.tap(confirm);
    await tester.tap(confirm, warnIfMissed: false);
    await settleIo(tester, rounds: 60);

    expect(find.text('Purchase saved'), findsOneWidget);
    final purchases = await tester.runAsync(
      () => h.db.select(h.db.stockPurchases).get(),
    );
    expect(purchases, hasLength(1));
    final soap = await tester.runAsync(
      () => (h.db.select(
        h.db.products,
      )..where((t) => t.name.equals('SAFEGUARD SOAP'))).getSingle(),
    );
    expect(soap!.onHandBaseQty, 2);

    await tapIo(tester, find.text('Done'));
    expect(find.text('inventory'), findsOneWidget);
  });

  testWidgets('confirm is disabled while blocked and lists warnings', (
    tester,
  ) async {
    final id = await seed(tester, receipt([unmatched()], total: 99900));
    await pumpApp(tester, ReceiptScanRoutes.confirm(id));

    expect(find.text('Fix these first'), findsOneWidget);
    expect(
      find.textContaining('Line 1: choose or confirm a product.'),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'The purchase comes to ₱10.00, but the printed total is ₱999.00.',
      ),
      findsOneWidget,
    );
    final button = tester.widget<PrimaryButton>(find.byType(PrimaryButton));
    expect(button.onPressed, isNull);
  });

  testWidgets('a failed confirmation can be retried', (tester) async {
    final id = await seed(tester, receipt([matched()], total: 15000));
    await tester.runAsync(() => h.catalog.archiveProduct(cokeId));
    await pumpApp(tester, ReceiptScanRoutes.confirm(id));
    expect(find.text('No warnings. The receipt adds up.'), findsOneWidget);

    await tapIo(tester, find.text('Confirm Purchase and Update Inventory'));
    expect(
      find.text(
        'The purchase was not saved and your inventory did not change. '
        'Try again.',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('Coke is archived. Choose another product.'),
      findsOneWidget,
    );
    expect(
      tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed,
      isNotNull,
    );

    await tester.runAsync(
      () => (h.db.update(h.db.products)..where((t) => t.id.equals(cokeId)))
          .write(const ProductsCompanion(archivedAt: Value(null))),
    );
    await tapIo(tester, find.text('Confirm Purchase and Update Inventory'));
    await settleIo(tester, rounds: 40);
    expect(find.text('Purchase saved'), findsOneWidget);
  });

  testWidgets('processing turns OCR into a reviewable draft', (tester) async {
    final id = (await tester.runAsync(() async {
      final s = store();
      final id = await s.createDraft();
      await s.saveOcrJson(id, readableOcr().toJsonString());
      return id;
    }))!;
    // The parser has its own tests; this checks the hand-off from OCR,
    // through product matching, to a saved review state.
    Future<ParsedReceipt> fakeParse(OcrResult ocr, DateTime today) async =>
        const ParsedReceipt(
          supplierName: ReceiptValue.read('ACME TRADING'),
          lines: [
            ParsedReceiptLine(
              description: 'COKE',
              quantity: ReceiptValue.read(2),
              unitPriceCentavos: ReceiptValue.read(7500),
              lineTotalCentavos: ReceiptValue.read(15000),
            ),
          ],
        );
    await pumpApp(
      tester,
      ReceiptScanRoutes.processing(id),
      overrides: [receiptParseRunnerProvider.overrideWithValue(fakeParse)],
    );

    // A readable receipt goes straight on to the review.
    expect(find.text('Review receipt'), findsOneWidget);
    expect(find.text('Matched'), findsOneWidget);
    final line = (await savedState(tester, id)).lines.single;
    expect(line.productId, cokeId);
    expect(line.productConfirmed, isTrue);
  });
  testWidgets('review lists what blocks saving and opens the line to fix', (
    tester,
  ) async {
    final id = await seed(tester, receipt([matched(), unmatched()]));
    await pumpApp(tester, ReceiptScanRoutes.review(id));

    expect(find.text('Fix these first'), findsOneWidget);
    expect(find.text('Fix 1 item first'), findsOneWidget);
    expect(find.text('Review and confirm'), findsNothing);

    // The bottom button leads to the list, not to a Confirm it cannot do.
    await tapIo(tester, find.text('Fix 1 item first'));
    expect(find.text('Confirm purchase'), findsNothing);

    await tapIo(tester, find.text('Line 2: choose or confirm a product.'));
    expect(find.text('Edit line'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(field('Description')).controller!.text,
      'MYSTERY ITEM',
    );
  });

  testWidgets('review opens on the lines to check and can show all', (
    tester,
  ) async {
    final id = await seed(tester, receipt([matched(), unmatched()]));
    await pumpApp(tester, ReceiptScanRoutes.review(id));

    expect(find.text('To check (1)'), findsOneWidget);
    expect(find.byKey(const ValueKey('unmatched')), findsOneWidget);
    expect(find.byKey(const ValueKey('matched')), findsNothing);
    // Line numbers stay those printed on the receipt.
    expect(find.text('Line 2'), findsOneWidget);

    await tapIo(tester, find.text('All (2)'));
    expect(find.byKey(const ValueKey('matched')), findsOneWidget);

    // Once nothing needs a look, every line is shown.
    await menuAction(tester, 'unmatched', 'Skip (not inventory)');
    await pumpApp(tester, ReceiptScanRoutes.review(id));
    expect(find.text('To check (0)'), findsNothing);
    expect(find.byKey(const ValueKey('matched')), findsOneWidget);
    expect(find.text('Review and confirm'), findsOneWidget);
  });

  testWidgets('suggested products can be accepted together and undone', (
    tester,
  ) async {
    final id = await seed(
      tester,
      receipt([suggested(), suggested(id: 'suggested2'), unmatched()]),
    );
    await pumpApp(tester, ReceiptScanRoutes.review(id));

    await tapIo(tester, find.text('Use 2 suggested products'));
    var state = await savedState(tester, id);
    expect(state.lineById('suggested')!.productConfirmed, isTrue);
    expect(state.lineById('suggested2')!.productConfirmed, isTrue);
    expect(state.lineById('unmatched')!.hasProduct, isFalse);
    expect(find.text('2 suggestions used'), findsOneWidget);

    await tapIo(tester, find.text('Undo'));
    state = await savedState(tester, id);
    expect(state.lineById('suggested')!.productConfirmed, isFalse);
    expect(state.lineById('suggested2')!.productConfirmed, isFalse);
  });

  testWidgets('line editor can use the suggested product', (tester) async {
    final id = await seed(tester, receipt([suggested()]));
    await pumpApp(tester, ReceiptScanRoutes.review(id));
    await tapIo(tester, find.text('SPRTE 1L'));

    expect(find.text('Suggested: Sprite'), findsOneWidget);
    await tapIo(tester, find.text('Use suggested product'));
    await tapIo(tester, find.text('Save'));
    final line = (await savedState(tester, id)).lineById('suggested')!;
    expect(line.productId, spriteId);
    expect(line.productConfirmed, isTrue);
  });

  testWidgets('totals mismatch is shown next to the totals', (tester) async {
    final id = await seed(tester, receipt([matched()], total: 99900));
    await pumpApp(tester, ReceiptScanRoutes.review(id));
    expect(
      find.text(
        'The purchase comes to ₱150.00, but the printed total is ₱999.00.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('confirm blockers open the line to fix', (tester) async {
    final id = await seed(tester, receipt([unmatched()]));
    await pumpApp(tester, ReceiptScanRoutes.confirm(id));
    await tapIo(tester, find.text('Line 1: choose or confirm a product.'));
    expect(find.text('Edit line'), findsOneWidget);
  });
}
