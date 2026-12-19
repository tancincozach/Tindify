import '../../../app/localization/generated/app_localizations.dart';

/// Localized label for a customer ledger entry type.
String ledgerTypeLabel(AppLocalizations l, String type) => switch (type) {
  'OPENING_BALANCE' => l.openingBalanceEntry,
  'CHARGE' => l.charge,
  'PAYMENT' => l.ledgerPayment,
  'RETURN' => l.returnEntry,
  _ => l.adjustment,
};
