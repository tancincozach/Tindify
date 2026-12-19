import 'package:material_ui/material_ui.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/ui_helpers.dart';
import '../data/pos_queries.dart';
import '../data/sales_service.dart';
import '../domain/cart_math.dart';

/// One cart line, shared by the POS and the Record Credit Purchase screen.
class CartEntry {
  CartEntry({required this.unit, required this.baseQty});

  final SellableUnitView unit;
  int baseQty;
  int lineDiscountCentavos = 0;

  int get grossCentavos =>
      roundHalfAwayFromZero(unit.priceCentavos * baseQty, unit.factor);

  String get quantityLabel => formatQuantity(baseQty, unit.factor);

  CartLineInput toLineInput() => CartLineInput(
    productUnitId: unit.productUnitId,
    unitFactor: unit.factor,
    unitPriceCentavos: unit.priceCentavos,
    baseQty: baseQty,
    lineDiscountCentavos: lineDiscountCentavos,
    allowsFraction: unit.allowsFraction,
  );

  CheckoutLineRequest toCheckoutLine() => CheckoutLineRequest(
    productUnitId: unit.productUnitId,
    baseQty: baseQty,
    lineDiscountCentavos: lineDiscountCentavos,
  );
}

/// Prices a cart with the domain calculator; `null` when it is empty or a
/// line is invalid. The service recomputes authoritatively at checkout.
CartPricing? priceEntries(List<CartEntry> entries, {int orderDiscount = 0}) {
  if (entries.isEmpty) return null;
  try {
    return priceCart(
      lines: [for (final e in entries) e.toLineInput()],
      orderDiscountCentavos: orderDiscount,
    );
  } on ArgumentError {
    return null;
  }
}

/// Adds one sale unit of [unit] to [entries] (or merges into an existing line).
void addOneUnit(List<CartEntry> entries, SellableUnitView unit) {
  addBaseQty(entries, unit, unit.factor);
}

void addBaseQty(List<CartEntry> entries, SellableUnitView unit, int baseQty) {
  final index = entries.indexWhere(
    (e) => e.unit.productUnitId == unit.productUnitId,
  );
  if (index >= 0) {
    entries[index].baseQty += baseQty;
  } else {
    entries.add(CartEntry(unit: unit, baseQty: baseQty));
  }
}

/// Steps a line by one sale unit; removes it when it reaches zero.
void stepEntry(List<CartEntry> entries, int index, int direction) {
  final entry = entries[index];
  entry.baseQty += direction * entry.unit.factor;
  if (entry.baseQty <= 0) entries.removeAt(index);
}

/// Asks for a quantity in the unit's own terms (decimals for weight/volume).
Future<int?> promptQuantity(BuildContext context, SellableUnitView unit) async {
  final l = AppLocalizations.of(context);
  final controller = TextEditingController(text: '1');
  final input = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('${unit.productName} (${unit.unitName})'),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(labelText: l.quantity),
        keyboardType: TextInputType.numberWithOptions(
          decimal: unit.allowsFraction,
        ),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.cancel)),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, controller.text),
          child: Text(l.add),
        ),
      ],
    ),
  );
  disposeControllersLater([controller]);
  if (input == null) return null;
  final baseQty = parseQuantityToBaseQty(
    input,
    unitFactor: unit.factor,
    allowsFraction: unit.allowsFraction,
  );
  if (baseQty == null || baseQty <= 0) {
    if (context.mounted) {
      showErrorSnack(context, ValidationException(l.invalidNumber));
    }
    return null;
  }
  return baseQty;
}

/// Runs a checkout through [SalesService], asking the owner to confirm and
/// retrying when the service raises a confirmable business rule (overselling
/// with negative stock enabled, or exceeding a credit limit). All writes stay
/// inside the service's single transaction.
///
/// Returns the result, or `null` when cancelled or failed (errors are shown).
/// [onConflict] runs when prices changed, so the caller can drop its pending
/// sale id.
Future<CheckoutResult?> runCheckout({
  required BuildContext context,
  required SalesService service,
  required CheckoutRequest Function({
    required bool confirmOversell,
    required bool overrideCreditLimit,
  })
  buildRequest,
  VoidCallback? onConflict,
}) async {
  final l = AppLocalizations.of(context);
  var confirmOversell = false;
  var overrideCredit = false;
  while (true) {
    try {
      return await service.checkout(
        buildRequest(
          confirmOversell: confirmOversell,
          overrideCreditLimit: overrideCredit,
        ),
      );
    } on ConflictException catch (e) {
      onConflict?.call();
      if (context.mounted) showErrorSnack(context, e);
      return null;
    } on BusinessRuleException catch (e) {
      if (!context.mounted) return null;
      if (!e.requiresConfirmation) {
        showErrorSnack(context, e);
        return null;
      }
      final isCredit = e.invariant == 'credit-limit';
      final ok = await showConfirmDialog(
        context,
        title: isCredit ? l.creditLimitLabel : l.sellAnyway,
        message: isCredit ? l.creditLimitConfirm : e.message,
      );
      if (!ok || !context.mounted) return null;
      if (isCredit) {
        overrideCredit = true;
      } else {
        confirmOversell = true;
      }
    } on AppException catch (e) {
      if (context.mounted) showErrorSnack(context, e);
      return null;
    }
  }
}
