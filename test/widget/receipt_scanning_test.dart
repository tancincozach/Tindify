import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:tindify/app/localization/generated/app_localizations.dart';
import 'package:tindify/app/providers.dart';
import 'package:tindify/app/theme/app_theme.dart';
import 'package:tindify/app/theme/tindify_tokens.dart';
import 'package:tindify/core/database/app_database.dart';
import 'package:tindify/features/receipt_scanning/data/receipt_camera_permission.dart';
import 'package:tindify/features/receipt_scanning/data/receipt_capture_services.dart';
import 'package:tindify/features/receipt_scanning/data/receipt_draft_store.dart';
import 'package:tindify/features/receipt_scanning/data/receipt_image_store.dart';
import 'package:tindify/features/receipt_scanning/data/receipt_ocr_dump_service.dart';
import 'package:tindify/features/receipt_scanning/data/receipt_ocr_service.dart';
import 'package:tindify/features/receipt_scanning/domain/ocr_result.dart';
import 'package:tindify/features/receipt_scanning/presentation/receipt_capture_screen.dart';
import 'package:tindify/features/receipt_scanning/presentation/receipt_preview_screen.dart';
import 'package:tindify/features/receipt_scanning/domain/receipt_parser_service.dart';
import 'package:tindify/features/receipt_scanning/presentation/receipt_processing_screen.dart';
import 'package:tindify/features/receipt_scanning/presentation/receipt_review_screen.dart';

import '../helpers/test_helpers.dart';

class FakePicker implements ReceiptImagePicker {
  String? cameraPath;
  String? galleryPath;
  String? lostPath;
  Object? pickError;
  ReceiptImageSource? lastSource;
  int pickCalls = 0;
  int retrieveCalls = 0;
  Future<void> Function()? beforeReturn;

  @override
  Future<String?> pickReceiptImage(ReceiptImageSource source) async {
    lastSource = source;
    pickCalls++;
    await beforeReturn?.call();
    if (pickError != null) throw pickError!;
    return source == ReceiptImageSource.camera ? cameraPath : galleryPath;
  }

  @override
  Future<String?> retrieveLostImage() async {
    retrieveCalls++;
    return lostPath;
  }
}

class FakeCropper implements ReceiptImageCropper {
  String? resultPath;
  bool returnNull = false;
  Object? cropError;
  String? lastSource;

  @override
  Future<String?> cropAndRotate(String sourcePath) async {
    lastSource = sourcePath;
    if (cropError != null) throw cropError!;
    if (returnNull) return null;
    return resultPath ?? sourcePath;
  }
}

class FakeCameraPermission implements ReceiptCameraPermission {
  bool granted = false;
  bool requestResult = false;
  int hasCalls = 0;
  int requestCalls = 0;
  int settingsCalls = 0;

  @override
  Future<bool> hasPermission() async {
    hasCalls++;
    return granted;
  }

  @override
  Future<bool> requestPermission() async {
    requestCalls++;
    if (requestResult) granted = true;
    return requestResult;
  }

  @override
  Future<void> openAppSettings() async {
    settingsCalls++;
  }
}

class FakeOcr implements ReceiptOcrService {
  FakeOcr(this.handler);
  Future<OcrResult> Function(String path) handler;
  final List<String> paths = [];

  @override
  Future<OcrResult> recognize(String imagePath) {
    paths.add(imagePath);
    return handler(imagePath);
  }
}

OcrResult readableResult({String text = 'TOTAL 123.45'}) => OcrResult(
  imageWidth: 400,
  imageHeight: 300,
  blocks: [
    OcrBlock(
      text: text,
      boundingBox: const OcrRect(left: 0, top: 0, right: 100, bottom: 20),
      cornerPoints: const [],
      lines: [
        OcrLine(
          text: text,
          boundingBox: const OcrRect(left: 0, top: 0, right: 100, bottom: 20),
          cornerPoints: const [],
          elements: [
            OcrElement(
              text: text,
              boundingBox: const OcrRect(
                left: 0,
                top: 0,
                right: 100,
                bottom: 20,
              ),
              cornerPoints: const [],
            ),
          ],
        ),
      ],
    ),
  ],
);

Future<void> _waitForIo(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.pumpAndSettle();
}

Future<void> _tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await _waitForIo(tester);
}

void main() {
  late TestHarness h;
  late Directory root;
  late Directory dumpRoot;
  late Directory sourceDir;
  late File sampleImage;
  late FakePicker picker;
  late FakeCropper cropper;
  late FakeOcr ocr;
  late FakeCameraPermission permission;

  setUp(() async {
    h = await TestHarness.create();
    // Open the database/seeds before any draft inserts.
    await h.db.select(h.db.units).get();
    root = await Directory.systemTemp.createTemp('tindify_receipt_images_');
    dumpRoot = await Directory.systemTemp.createTemp('tindify_dump_root_');
    sourceDir = await Directory.systemTemp.createTemp('tindify_source_');
    sampleImage = File(p.join(sourceDir.path, 'receipt.jpg'));
    await sampleImage.writeAsBytes(
      img.encodeJpg(img.Image(width: 4, height: 4)),
    );
    picker = FakePicker()..cameraPath = sampleImage.path;
    picker.galleryPath = sampleImage.path;
    cropper = FakeCropper();
    ocr = FakeOcr((_) async => readableResult());
    permission = FakeCameraPermission()..granted = true;
    TindifyColors.use(Brightness.light);
  });

  tearDown(() async {
    await h.db.close();
    await root.delete(recursive: true);
    await dumpRoot.delete(recursive: true);
    await sourceDir.delete(recursive: true);
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    String initialLocation = '/receipt-scan',
    bool settle = true,
    bool overrideOcr = true,
  }) async {
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 1));
    });
    final router = GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: '/inventory',
          builder: (_, _) => const Scaffold(body: Text('inventory')),
        ),
        GoRoute(
          path: '/receipt-scan',
          builder: (_, _) => const ReceiptCaptureScreen(),
        ),
        GoRoute(
          path: '/receipt-scan/preview/:draftId',
          builder: (context, state) =>
              ReceiptPreviewScreen(draftId: state.pathParameters['draftId']!),
        ),
        GoRoute(
          path: '/receipt-scan/processing/:draftId',
          builder: (context, state) => ReceiptProcessingScreen(
            draftId: state.pathParameters['draftId']!,
          ),
        ),
        GoRoute(
          path: '/receipt-scan/review/:draftId',
          builder: (context, state) =>
              ReceiptReviewScreen(draftId: state.pathParameters['draftId']!),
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
          receiptImagePickerProvider.overrideWithValue(picker),
          receiptCameraPermissionProvider.overrideWithValue(permission),
          receiptImageCropperProvider.overrideWithValue(cropper),
          if (overrideOcr) receiptOcrServiceProvider.overrideWithValue(ocr),
          // Parsed in-process: the background isolate is not under test.
          receiptParseRunnerProvider.overrideWithValue(
            (ocr, today) async =>
                const ReceiptParserService().parse(ocr, today: today),
          ),
          receiptOcrDumpServiceProvider.overrideWithValue(
            ReceiptOcrDumpService(() async => dumpRoot),
          ),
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
    if (settle) {
      await tester.pump();
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump();
    }
  }

  ReceiptDraftStore storeFor() =>
      ReceiptDraftStore(h.db, h.ids, h.clock, ReceiptImageStore(root));

  Future<ReceiptDraft> draftWithImage() async {
    final store = storeFor();
    final id = await store.createDraft();
    final imageStore = ReceiptImageStore(root);
    final rel = await imageStore.saveWorkingImage(
      draftId: id,
      sourcePath: sampleImage.path,
    );
    await store.setImagePath(id, rel);
    return (await store.getDraft(id))!;
  }

  testWidgets('tips screen captures, crops, previews and processes OCR', (
    tester,
  ) async {
    var draftExistedBeforeCamera = false;
    picker.beforeReturn = () async {
      final drafts = await h.db.select(h.db.receiptDrafts).get();
      draftExistedBeforeCamera = drafts.isNotEmpty;
    };
    await pumpApp(tester);
    expect(find.text('Scan Supplier Receipt'), findsOneWidget);
    expect(find.text('Tips for a clear receipt photo'), findsOneWidget);
    expect(find.text('Take photo'), findsOneWidget);
    expect(find.text('Choose from gallery'), findsOneWidget);

    await _tapAndSettle(tester, find.text('Take photo'));
    expect(draftExistedBeforeCamera, isTrue);
    expect(picker.lastSource, ReceiptImageSource.camera);
    expect(cropper.lastSource, isNotNull);
    expect(find.text('Preview receipt'), findsOneWidget);

    final drafts = await h.db.select(h.db.receiptDrafts).get();
    expect(drafts.length, 1);
    expect(drafts.single.status, 'draft');
    expect(drafts.single.imagePath, endsWith('working.jpg'));
    final working = File(
      ReceiptImageStore(root).absolutePath(drafts.single.imagePath!),
    );
    expect(working.existsSync(), isTrue);

    // A readable receipt goes straight from reading to the review.
    await _tapAndSettle(tester, find.text('Continue'));
    expect(find.text('Review receipt'), findsOneWidget);
    expect(ocr.paths, [working.path]);
    final processed = await (h.db.select(
      h.db.receiptDrafts,
    )..where((t) => t.id.equals(drafts.single.id))).getSingle();
    expect(processed.rawOcrJson, contains('TOTAL 123.45'));

    // Debug builds can save the raw OCR as a parser fixture from the review.
    await _tapAndSettle(tester, find.byTooltip('Save OCR dump'));
    final dumps = Directory(p.join(dumpRoot.path, 'ocr_dumps'))
        .listSync()
        .whereType<File>()
        .toList();
    expect(dumps.length, 1);
    expect(dumps.single.readAsStringSync(), contains('TOTAL 123.45'));
    expect(find.textContaining('OCR dump saved'), findsOneWidget);
  });

  testWidgets('retake from preview reopens the same photo source', (
    tester,
  ) async {
    await pumpApp(tester);
    await _tapAndSettle(tester, find.text('Choose from gallery'));
    expect(picker.lastSource, ReceiptImageSource.gallery);
    expect(picker.pickCalls, 1);
    expect(find.text('Preview receipt'), findsOneWidget);
    // The owner backs out of the reopened gallery without picking.
    picker.galleryPath = null;
    await _tapAndSettle(tester, find.text('Retake'));
    expect(picker.pickCalls, 2);
    expect(picker.lastSource, ReceiptImageSource.gallery);
    expect(find.text('Scan Supplier Receipt'), findsOneWidget);
    // The retaken scan and the cancelled one are both gone.
    final drafts = await h.db.select(h.db.receiptDrafts).get();
    expect(drafts.map((d) => d.status), everyElement('abandoned'));
    expect(Directory(p.join(root.path, drafts.first.id)).existsSync(), isFalse);
  });

  testWidgets('unfinished scan can be resumed and retaken', (tester) async {
    final draft = (await tester.runAsync(draftWithImage))!;
    await pumpApp(tester);
    expect(find.text('Unfinished scans'), findsOneWidget);
    // Unread scans are named by their stage; the whole row resumes.
    await _tapAndSettle(tester, find.text('Not read yet'));
    expect(find.text('Preview receipt'), findsOneWidget);
    picker.cameraPath = null;
    await _tapAndSettle(tester, find.text('Retake'));
    expect(picker.lastSource, ReceiptImageSource.camera);
    expect(find.text('Scan Supplier Receipt'), findsOneWidget);
    expect(
      (await tester.runAsync(() => storeFor().getDraft(draft.id)))!.status,
      'abandoned',
    );
  });

  testWidgets('unfinished scan can be discarded', (tester) async {
    final draft = (await tester.runAsync(draftWithImage))!;
    await pumpApp(tester);
    await _tapAndSettle(tester, find.byTooltip('Discard'));
    expect(find.text('Discard this scan?'), findsOneWidget);
    await _tapAndSettle(tester, find.text('OK'));
    expect(find.text('Unfinished scans'), findsNothing);
    expect(
      (await tester.runAsync(() => storeFor().getDraft(draft.id)))!.status,
      'abandoned',
    );
    expect(Directory(p.join(root.path, draft.id)).existsSync(), isFalse);
  });

  testWidgets('lost capture data is recovered into an existing draft', (
    tester,
  ) async {
    final store = storeFor();
    final pendingId = await store.createDraft();
    picker.lostPath = sampleImage.path;
    await pumpApp(tester);
    expect(picker.retrieveCalls, 1);
    expect(find.text('Preview receipt'), findsOneWidget);
    final drafts = await h.db.select(h.db.receiptDrafts).get();
    expect(drafts.length, 1);
    expect(drafts.single.id, pendingId);
    expect(drafts.single.imagePath, isNotNull);
    expect(ReceiptImageStore(root).exists(drafts.single.imagePath), isTrue);
  });

  testWidgets('opening the feature cleans up after a killed app', (
    tester,
  ) async {
    // A draft created before the camera opened, with nothing recovered.
    final store = storeFor();
    final emptyId = (await tester.runAsync(store.createDraft))!;
    final kept = (await tester.runAsync(draftWithImage))!;
    // A closed draft's working folder left behind by a crash.
    final closedId = (await tester.runAsync(store.createDraft))!;
    await tester.runAsync(() => store.abandonDraft(closedId));
    final leftover = Directory(p.join(root.path, closedId));
    await tester.runAsync(() => leftover.create(recursive: true));

    await pumpApp(tester);

    final empty = await tester.runAsync(() => store.getDraft(emptyId));
    final still = await tester.runAsync(() => store.getDraft(kept.id));
    expect(empty!.status, 'abandoned');
    expect(still!.status, 'draft');
    expect(ReceiptImageStore(root).exists(kept.imagePath), isTrue);
    expect(leftover.existsSync(), isFalse);
  });

  testWidgets('capture cancellation and picker error are handled', (
    tester,
  ) async {
    picker.pickError = Exception('camera denied');
    await pumpApp(tester);
    await _tapAndSettle(tester, find.text('Take photo'));
    expect(
      find.text(
        'Could not open the camera. Check permission or try the gallery.',
      ),
      findsOneWidget,
    );
    var drafts = await h.db.select(h.db.receiptDrafts).get();
    expect(drafts.single.status, 'abandoned');

    picker.pickError = null;
    picker.cameraPath = null;
    await _tapAndSettle(tester, find.text('Take photo'));
    drafts = await h.db.select(h.db.receiptDrafts).get();
    expect(drafts.length, 2);
    expect(drafts.every((d) => d.status == 'abandoned'), isTrue);
  });

  testWidgets('camera permission denial offers retry and settings route', (
    tester,
  ) async {
    permission
      ..granted = false
      ..requestResult = false;
    await pumpApp(tester);
    await _tapAndSettle(tester, find.text('Take photo'));
    expect(
      find.text('Camera permission is needed to photograph receipts.'),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Open settings'), findsOneWidget);
    expect(permission.requestCalls, 1);
    expect(await h.db.select(h.db.receiptDrafts).get(), isEmpty);

    await _tapAndSettle(tester, find.text('Open settings'));
    expect(permission.settingsCalls, 1);

    permission.requestResult = true;
    await _tapAndSettle(tester, find.text('Try again'));
    expect(permission.requestCalls, 2);
    expect(find.text('Preview receipt'), findsOneWidget);
    expect((await h.db.select(h.db.receiptDrafts).get()).length, 1);
  });

  testWidgets('processing shows progress, then opens the review', (
    tester,
  ) async {
    final draft = (await tester.runAsync(draftWithImage))!;
    final completer = Completer<OcrResult>();
    ocr.handler = (_) => completer.future;
    await pumpApp(
      tester,
      initialLocation: '/receipt-scan/processing/${draft.id}',
      settle: false,
    );
    expect(find.text('Reading receipt…'), findsOneWidget);
    completer.complete(readableResult());
    await _waitForIo(tester);
    expect(find.text('Review receipt'), findsOneWidget);
  });

  testWidgets('processing failure can be retried', (tester) async {
    final draft = (await tester.runAsync(draftWithImage))!;
    var calls = 0;
    ocr.handler = (_) async {
      calls++;
      if (calls == 1) throw Exception('OCR failed');
      return readableResult();
    };
    await pumpApp(
      tester,
      initialLocation: '/receipt-scan/processing/${draft.id}',
    );
    expect(find.text('Could not read the receipt'), findsOneWidget);
    ocr.handler = (_) async => readableResult();
    await _tapAndSettle(tester, find.text('Try again'));
    expect(find.text('Review receipt'), findsOneWidget);
  });

  testWidgets('unreadable OCR offers retake and deletes working images', (
    tester,
  ) async {
    final draft = (await tester.runAsync(draftWithImage))!;
    ocr.handler = (_) async => readableResult(text: 'SHORT');
    await pumpApp(
      tester,
      initialLocation: '/receipt-scan/processing/${draft.id}',
    );
    expect(find.text('Photo unreadable'), findsOneWidget);
    expect(
      find.textContaining('Not enough text or amounts were found'),
      findsOneWidget,
    );
    await _tapAndSettle(tester, find.text('Retake'));
    expect(find.text('Scan Supplier Receipt'), findsOneWidget);
    expect((await storeFor().getDraft(draft.id))!.status, 'abandoned');
    expect(Directory(p.join(root.path, draft.id)).existsSync(), isFalse);
  });

  testWidgets('processing missing image failure is handled with retry', (
    tester,
  ) async {
    final store = storeFor();
    final draftId = await store.createDraft();
    await pumpApp(tester, initialLocation: '/receipt-scan/processing/$draftId');
    expect(find.text('Could not read the receipt'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Retake'), findsOneWidget);
  });
}
