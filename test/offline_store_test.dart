import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:school_management_system/core/offline/offline_store.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('offline_store_test');
    Hive.init(tempDir.path);
    await OfflineStore.initForTest();
  });

  tearDown(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('cache round-trips rows', () async {
    await OfflineStore.saveRows('k', [
      {'id': 1, 'name': 'Ali'},
      {'id': 2, 'name': 'Fatima'},
    ]);
    final rows = OfflineStore.readRows('k');
    expect(rows, hasLength(2));
    expect(rows!.first['name'], 'Ali');
    expect(OfflineStore.readRows('missing'), isNull);
  });

  test('outbox keeps order and removes synced ops', () async {
    await OfflineStore.enqueue(
        OfflineStore.insertOp('students', {'full_name': 'Ali'}));
    await OfflineStore.enqueue(OfflineStore.upsertOp(
        'attendance', [
      {'student_id': 1, 'status': 'present'}
    ], 'student_id,attendance_date'));

    expect(OfflineStore.pendingCount, 2);
    final ops = OfflineStore.pendingOps();
    expect(ops.first['table'], 'students');
    expect(ops.last['table'], 'attendance');

    await OfflineStore.removeOp(ops.first['_key'] as Object);
    expect(OfflineStore.pendingCount, 1);
    expect(OfflineStore.pendingForTable('attendance'), hasLength(1));
    expect(OfflineStore.pendingForTable('students'), isEmpty);
  });
}
