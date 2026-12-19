import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/core/database/app_database.dart';
import 'package:tindify/core/errors/app_exception.dart';

import '../helpers/test_helpers.dart';

void main() {
  test('onboarding writes store and first cash session atomically', () async {
    final h = await TestHarness.create();
    final storeId = await h.onboarding.completeOnboarding(
      name: '  Aling Nena Store ',
      ownerName: 'Nena',
      address: 'Manila',
      openingCashCentavos: 50000,
      defaultLowStockBaseQty: 5,
    );
    final store = await h.db.currentStore();
    expect(store!.id, storeId);
    expect(store.name, 'Aling Nena Store');
    expect(store.currencyCode, 'PHP');
    expect(store.timezone, 'Asia/Manila');
    final sessions = await h.db.select(h.db.cashSessions).get();
    expect(sessions.length, 1);
    expect(sessions.single.openingCashCentavos, 50000);
    await h.db.close();
  });

  test('onboarding validation rejects bad input without writing', () async {
    final h = await TestHarness.create();
    await expectLater(
      h.onboarding.completeOnboarding(
        name: ' ',
        ownerName: 'Nena',
        openingCashCentavos: 0,
        defaultLowStockBaseQty: 0,
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(await h.db.currentStore(), isNull);
    expect(await h.db.select(h.db.cashSessions).get(), isEmpty);
    await h.db.close();
  });

  test('onboarding cannot run twice', () async {
    final h = await TestHarness.create();
    await h.onboarded();
    await expectLater(
      h.onboarding.completeOnboarding(
        name: 'Second',
        ownerName: 'X',
        openingCashCentavos: 0,
        defaultLowStockBaseQty: 1,
      ),
      throwsA(isA<ConflictException>()),
    );
    expect((await h.db.select(h.db.cashSessions).get()).length, 1);
    await h.db.close();
  });

  test('onboarding data survives closing and reopening the database', () async {
    final dir = await Directory.systemTemp.createTemp('tindify_test_');
    final file = File('${dir.path}/store.sqlite');
    final db1 = AppDatabase(NativeDatabase(file), debugChecks: true);
    final h1 = await TestHarness.create(db: db1);
    await h1.onboarded();
    await db1.close();

    final db2 = AppDatabase(NativeDatabase(file), debugChecks: true);
    final store = await db2.currentStore();
    expect(store, isNotNull);
    expect(store!.name, 'Sample Store');
    expect(
      (await db2.select(db2.cashSessions).get()).single.openingCashCentavos,
      50000,
    );
    await db2.close();
    await dir.delete(recursive: true);
  });
}
