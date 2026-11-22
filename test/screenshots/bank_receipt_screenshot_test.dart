import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:school_management_system/core/demo/demo_mode.dart';
import 'package:school_management_system/core/network/supabase_client.dart';
import 'package:school_management_system/core/theme/app_theme.dart';
import 'package:school_management_system/features/fee/presentation/screens/bank_receipt_screen.dart';
import 'package:school_management_system/features/settings/presentation/screens/bank_accounts_screen.dart';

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
  await load('Roboto', 'Roboto-Italic.ttf');
  await load('Inter', 'Roboto-Regular.ttf');
  await load('Inter', 'Roboto-Medium.ttf');
  await load('Inter', 'Roboto-Bold.ttf');
  await load('Inter', 'Roboto-Italic.ttf');
  await load('MaterialIcons', 'MaterialIcons-Regular.otf');
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
    await _loadTestFonts();
    await Supabase.initialize(
      url: SupabaseConfig.supabaseUrl,
      publishableKey: SupabaseConfig.supabasePublishableKey,
    );
  });

  Future<void> pumpScreen(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light.copyWith(
            textTheme: AppTheme.light.textTheme.apply(fontFamily: 'Inter'),
          ),
          home: screen,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await tester.pump();
  }

  testWidgets('bank accounts screen', (tester) async {
    DemoMode.enabled = true;
    DemoMode.role = 'school_admin';
    DemoMode.userName = 'Demo Admin';
    await pumpScreen(tester, const BankAccountsScreen());
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../screenshots/bank_accounts.png'),
    );
  });

  testWidgets('bank fee receipt screen', (tester) async {
    DemoMode.enabled = true;
    DemoMode.role = 'school_admin';
    DemoMode.userName = 'Demo Admin';
    await pumpScreen(
      tester,
      const BankReceiptScreen(
        fee: {'id': 1, 'student_id': 4, 'fee_month': '2026-11', 'due_date': '2026-11-10', 'amount': 18000, 'status': 'pending'},
        studentName: 'Ayesha Khan',
        studentClass: 'Grade 8 A',
        schoolName: 'HADI Demo School',
        balance: 18000,
      ),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../screenshots/bank_fee_receipt.png'),
    );
  });
}
