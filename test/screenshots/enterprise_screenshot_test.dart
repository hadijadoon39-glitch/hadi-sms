// Screenshot (golden) tests for the enterprise upgrade: one PNG per screen,
// saved to <project>/screenshots/. Run with:
//   flutter test test/screenshots/enterprise_screenshot_test.dart --update-goldens
// No emulator/device needed — screens are pumped directly in demo mode.
// Phone surface: 390x844 @ 3.0x = 1170x2532 physical.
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
import 'package:school_management_system/features/auth/presentation/screens/login_screen.dart';
import 'package:school_management_system/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:school_management_system/features/student/presentation/screens/student_dashboard_screen.dart';
import 'package:school_management_system/features/super_admin/presentation/screens/super_admin_dashboard_screen.dart';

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

  Future<void> pumpScreen(
    WidgetTester tester,
    Widget screen, {
    bool dark = false,
  }) async {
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
          darkTheme: AppTheme.dark.copyWith(
            textTheme: AppTheme.dark.textTheme.apply(fontFamily: 'Inter'),
          ),
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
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

  Future<void> golden(WidgetTester tester, String name) async {
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../screenshots/$name.png'),
    );
  }

  testWidgets('login with demo mode button', (tester) async {
    DemoMode.enabled = false;
    await pumpScreen(tester, const LoginScreen());
    await golden(tester, 'login');
  });

  testWidgets('super admin dashboard', (tester) async {
    DemoMode.enabled = true;
    DemoMode.role = 'super_admin';
    DemoMode.userName = 'Super Admin';
    await pumpScreen(tester, const SuperAdminDashboardScreen());
    await golden(tester, 'super_admin_dashboard');
  });

  testWidgets('school admin dashboard (demo data)', (tester) async {
    DemoMode.enabled = true;
    DemoMode.role = 'school_admin';
    DemoMode.userName = 'Demo Admin';
    await pumpScreen(tester, const DashboardScreen());
    await golden(tester, 'school_admin_dashboard');
  });

  testWidgets('student dashboard', (tester) async {
    DemoMode.enabled = true;
    DemoMode.role = 'student';
    DemoMode.userName = 'Demo Student';
    await pumpScreen(tester, const StudentDashboardScreen());
    await golden(tester, 'student_dashboard');
  });

  testWidgets('super admin dashboard (dark)', (tester) async {
    DemoMode.enabled = true;
    DemoMode.role = 'super_admin';
    DemoMode.userName = 'Super Admin';
    await pumpScreen(tester, const SuperAdminDashboardScreen(), dark: true);
    await golden(tester, 'super_admin_dashboard_dark');
  });
}
