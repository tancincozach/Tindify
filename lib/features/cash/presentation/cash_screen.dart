import 'package:drift/drift.dart' show OrderingTerm;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/generated/app_localizations.dart';
import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/money/money.dart';
import '../../../core/time/manila_time.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/pin_gate.dart';
import '../../../core/widgets/app_components.dart';
import '../../../core/widgets/ui_helpers.dart';

class CashScreen extends ConsumerWidget {
  const CashScreen({super.key});

  Future<void> _promptAmount(
    BuildContext context,
    WidgetRef ref, {
    required String title,
    required bool requireNote,
    required bool signed,
    required Future<void> Function(int amount, String note) action,
    bool requirePin = false,
  }) async {
    final l = AppLocalizations.of(context);
    final amount = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => ControllersGuard(
        controllers: [amount, note],
        child: AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amount,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: signed ? '${l.amount} (+/-)' : l.amount,
                  prefixIcon: const PesoPrefix(),
                  prefixIconConstraints: PesoPrefix.constraints,
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: note,
                decoration: InputDecoration(labelText: l.note),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l.save),
            ),
          ],
        ),
      ),
    );
    if (ok == true && context.mounted) {
      if (requirePin && !await requirePinIfEnabled(context, ref)) {
        disposeControllersLater([amount, note]);
        return;
      }
      try {
        final parsed = parsePeso(amount.text);
        await action(parsed.centavos, note.text);
      } on AppException catch (e) {
        if (context.mounted) showErrorSnack(context, e);
      } on FormatException {
        if (context.mounted) {
          showErrorSnack(context, ValidationException(l.invalidAmount));
        }
      }
    }
    disposeControllersLater([amount, note]);
  }

  Future<void> _closeDrawer(
    BuildContext context,
    WidgetRef ref,
    int expected,
  ) async {
    final l = AppLocalizations.of(context);
    final counted = TextEditingController(
      text: Money(expected < 0 ? 0 : expected).formatPlain(),
    );
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => ControllersGuard(
        controllers: [counted, note],
        child: AlertDialog(
          title: Text(l.closeDrawer),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${l.expectedCash}: ${Money(expected).format()}'),
              const SizedBox(height: 8),
              TextField(
                controller: counted,
                decoration: InputDecoration(
                  labelText: l.countedCash,
                  prefixIcon: const PesoPrefix(),
                  prefixIconConstraints: PesoPrefix.constraints,
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: note,
                decoration: InputDecoration(labelText: l.note),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l.closeSession),
            ),
          ],
        ),
      ),
    );
    if (ok == true && context.mounted) {
      try {
        await ref
            .read(cashServiceProvider)
            .closeSession(
              countedCashCentavos: parsePeso(counted.text).centavos,
              note: note.text.trim().isEmpty ? null : note.text.trim(),
            );
      } on AppException catch (e) {
        if (context.mounted) showErrorSnack(context, e);
      } on FormatException {
        if (context.mounted) {
          showErrorSnack(context, ValidationException(l.invalidAmount));
        }
      }
    }
    disposeControllersLater([counted, note]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final db = ref.watch(databaseProvider);
    final cash = ref.read(cashServiceProvider);
    return Scaffold(
      appBar: BrandAppBar(title: Text(l.cashDrawer)),
      body: StreamBuilder<CashSession?>(
        stream: cash.watchOpenSession(),
        builder: (context, sessionSnap) {
          final session = sessionSnap.data;
          if (session == null) {
            return ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Center(child: Text(l.noOpenSession)),
                ),
                const _ClosedSessionsList(),
              ],
            );
          }
          return StreamBuilder<List<CashMovement>>(
            stream:
                (db.select(db.cashMovements)
                      ..where((t) => t.cashSessionId.equals(session.id))
                      ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)]))
                    .watch(),
            builder: (context, movSnap) {
              final movements = movSnap.data ?? [];
              final expected =
                  session.openingCashCentavos +
                  movements.fold<int>(0, (a, m) => a + m.amountCentavos);
              return ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.openSession,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(l.openingCashLabel),
                              MoneyText(session.openingCashCentavos),
                            ],
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(l.expectedCash),
                              MoneyText(
                                expected,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonal(
                        onPressed: () => _promptAmount(
                          context,
                          ref,
                          title: l.cashIn,
                          requireNote: false,
                          signed: false,
                          action: (a, n) => cash.cashIn(
                            a,
                            note: n.trim().isEmpty ? null : n.trim(),
                          ),
                        ),
                        child: Text(l.cashIn),
                      ),
                      FilledButton.tonal(
                        onPressed: () => _promptAmount(
                          context,
                          ref,
                          title: l.withdrawal,
                          requireNote: true,
                          signed: false,
                          action: (a, n) => cash.withdraw(a, n),
                        ),
                        child: Text(l.withdrawal),
                      ),
                      FilledButton.tonal(
                        onPressed: () => _promptAmount(
                          context,
                          ref,
                          title: l.adjustment,
                          requireNote: true,
                          signed: true,
                          requirePin: true,
                          action: (a, n) => cash.adjust(a, n),
                        ),
                        child: Text(l.adjustment),
                      ),
                      FilledButton(
                        onPressed: () => _closeDrawer(context, ref, expected),
                        child: Text(l.closeDrawer),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l.movements,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (movements.isEmpty) Text(l.noData),
                  for (final m in movements)
                    ListTile(
                      dense: true,
                      title: Text(m.type),
                      subtitle: Text(
                        '${formatManilaDateTime(m.occurredAt)}${m.note == null ? '' : ' · ${m.note}'}',
                      ),
                      trailing: MoneyText(m.amountCentavos),
                    ),
                  const SizedBox(height: 12),
                  const _ClosedSessionsList(),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _ClosedSessionsList extends ConsumerWidget {
  const _ClosedSessionsList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final db = ref.watch(databaseProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.closedSessions, style: Theme.of(context).textTheme.titleMedium),
        StreamBuilder<List<CashSession>>(
          stream:
              (db.select(db.cashSessions)
                    ..where((t) => t.closedAt.isNotNull())
                    ..orderBy([(t) => OrderingTerm.desc(t.closedAt)])
                    ..limit(20))
                  .watch(),
          builder: (context, snapshot) {
            final sessions = snapshot.data ?? [];
            if (sessions.isEmpty) return Text(l.noData);
            return Column(
              children: [
                for (final s in sessions)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${formatManilaDateTime(s.openedAt)} → ${s.closedAt == null ? '' : formatManilaDateTime(s.closedAt!)}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(l.expectedCash),
                              MoneyText(s.expectedCashCentavos ?? 0),
                            ],
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(l.countedCash),
                              MoneyText(s.countedCashCentavos ?? 0),
                            ],
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(l.discrepancy),
                              MoneyText(
                                s.discrepancyCentavos ?? 0,
                                style: TextStyle(
                                  color: (s.discrepancyCentavos ?? 0) == 0
                                      ? null
                                      : Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ],
                          ),
                          if (s.closeNote != null && s.closeNote!.isNotEmpty)
                            Text(s.closeNote!),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
