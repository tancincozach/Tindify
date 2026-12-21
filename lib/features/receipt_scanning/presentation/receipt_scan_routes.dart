import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Route paths of the receipt scanning flow. Every screen takes the draft
/// (scan session) id and loads its data from SQLite; nothing is passed
/// through GoRouter `extra`.
abstract final class ReceiptScanRoutes {
  static const capture = '/receipt-scan';

  /// Where the feature is opened from; used when the flow was opened
  /// directly and there is nothing to go back to.
  static const home = '/inventory';
  static const previewPattern = '/receipt-scan/preview/:draftId';
  static const processingPattern = '/receipt-scan/processing/:draftId';
  static const reviewPattern = '/receipt-scan/review/:draftId';
  static const linePattern = '/receipt-scan/review/:draftId/line/:lineId';
  static const confirmPattern = '/receipt-scan/confirm/:draftId';
  static const purchasePattern = '/receipt-scan/purchase/:purchaseId';

  /// Line id used by the line editor to add a new line.
  static const newLineId = 'new';

  static String preview(String draftId) => '/receipt-scan/preview/$draftId';
  static String processing(String draftId) =>
      '/receipt-scan/processing/$draftId';
  static String review(String draftId) => '/receipt-scan/review/$draftId';
  static String line(String draftId, String lineId) =>
      '/receipt-scan/review/$draftId/line/$lineId';
  static String confirm(String draftId) => '/receipt-scan/confirm/$draftId';
  static String purchase(String purchaseId, {bool alreadySaved = false}) =>
      '/receipt-scan/purchase/$purchaseId${alreadySaved ? '?existing=1' : ''}';
}

/// Pops the scan flow back to the capture screen, keeping the screens
/// beneath it (e.g. Inventory). When the capture screen is not in the stack
/// (the flow was opened directly), navigates to it instead.
void popToReceiptCapture(BuildContext context) {
  final router = GoRouter.of(context);
  var found = false;
  Navigator.of(context).popUntil((route) {
    if (route.settings.name == ReceiptScanRoutes.capture) {
      found = true;
      return true;
    }
    return route.isFirst;
  });
  if (!found) router.go(ReceiptScanRoutes.capture);
}

/// Replaces the whole scan flow (everything above the capture screen, and the
/// capture screen itself) with [location], so Back from it leaves the
/// feature. Used after a purchase is saved so it can never be resubmitted.
void replaceReceiptFlowWith(BuildContext context, String location) {
  final router = GoRouter.of(context);
  var found = false;
  Navigator.of(context).popUntil((route) {
    if (route.settings.name == ReceiptScanRoutes.capture) {
      found = true;
      return true;
    }
    return route.isFirst;
  });
  if (found) {
    router.pushReplacement(location);
  } else {
    router.go(location);
  }
}

/// Leaves the scan feature: back to where it was opened from, or to the
/// inventory screen when there is nothing to go back to.
void leaveReceiptFlow(BuildContext context) {
  final navigator = Navigator.of(context);
  if (navigator.canPop()) {
    navigator.pop();
  } else {
    GoRouter.of(context).go(ReceiptScanRoutes.home);
  }
}
