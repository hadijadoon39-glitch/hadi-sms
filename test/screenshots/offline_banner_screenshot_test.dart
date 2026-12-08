// Golden screenshot of the offline banner (light + dark) with two
// pending outbox operations. Run with:
//   flutter test test/screenshots/offline_banner_screenshot_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:school_management_system/core/offline/connectivity_service.dart';
import 'package:school_management_system/core/offline/offline_banner.dart';
import 'package:school_management_system/core/offline/offline_store.dart';
import 'package:school_management_system/core/theme/app_theme.dart';

Future<void> _loadTestFonts() async {
  final fontsDir =
      '${Platform.environment['HOME']}/flutter-3.41.9/bin/cache/artifacts/material_fonts';
  Future<void> load(String family, String file) async {
    final bytes = await File('$fontsDir/$file').readAsBytes();
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }

  await load('Roboto', 'Roboto-Regular.ttf');
  await load('Roboto', 'Roboto-Medium.ttf');
  await load('Roboto', 'Roboto-Bold.ttf');
  await load('Inter', 'Roboto-Regular.ttf');
  await load('Inter', 'Roboto-Medium.ttf');
  await load('Inter', 'Roboto-Bold.ttf');
  await load('MaterialIcons', 'MaterialIcons-Regular.otf');
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
    await _loadTestFonts();
    tempDir = await Directory.systemTemp.createTemp('offline_banner_test');
    Hive.init(tempDir.path);
    await OfflineStore.initForTest();
    await OfflineStore.enqueue(OfflineStore.upsertOp('attendance', [
      {'student_id': 1, 'status': 'present'}
    ], 'student_id,attendance_date'));
    await OfflineStore.enqueue(
        OfflineStore.insertOp('students', {'full_name': 'Ali'}));
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  Future<void> pumpBanner(WidgetTester tester, {bool dark = false}) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectivityProvider.overrideWith((ref) => Stream.value(false)),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light.copyWith(
            textTheme: AppTheme.light.textTheme.apply(fontFamily: 'Inter'),
          ),
          darkTheme: AppTheme.dark.copyWith(
            textTheme: AppTheme.dark.textTheme.apply(fontFamily: 'Inter'),
          ),
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          home: const Scaffold(
            body: Column(
              children: [
                OfflineBanner(),
                Expanded(child: Center(child: Text('Attendance'))),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('offline banner light', (tester) async {
    await pumpBanner(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../screenshots/offline_banner.png'),
    );
  });

  testWidgets('offline banner dark', (tester) async {
    await pumpBanner(tester, dark: true);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../screenshots/offline_banner_dark.png'),
    );
  });
}
