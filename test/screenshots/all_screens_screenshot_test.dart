// Screenshot (golden) tests for EVERY in-scope screen, light + dark.
// Saves one PNG per screen/mode to <project>/screenshots/. Run with:
//   flutter test test/screenshots/all_screens_screenshot_test.dart --update-goldens
// No emulator/device needed — screens are pumped directly in demo mode.
// Phone surface: 390x844 @ 3.0x = 1170x2532 physical.
//
// NOTE: Bank Accounts and Bank Fee Receipt screens are intentionally NOT
// included here (out of scope for this polish pass).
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

import 'package:school_management_system/features/academic/presentation/screens/academic_screen.dart';
import 'package:school_management_system/features/accounting/presentation/screens/accounting_screen.dart';
import 'package:school_management_system/features/assignment/presentation/screens/assignment_screen.dart';
import 'package:school_management_system/features/attendance/presentation/screens/attendance_screen.dart';
import 'package:school_management_system/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:school_management_system/features/auth/presentation/screens/login_screen.dart';
import 'package:school_management_system/features/auth/presentation/screens/reset_password_screen.dart';
import 'package:school_management_system/features/auth/presentation/screens/school_registration_screen.dart';
import 'package:school_management_system/features/auth/presentation/screens/signup_screen.dart';
import 'package:school_management_system/features/class/presentation/screens/class_screen.dart';
import 'package:school_management_system/features/classroom/presentation/screens/classroom_screen.dart';
import 'package:school_management_system/features/communication/presentation/screens/communication_center_screen.dart';
import 'package:school_management_system/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:school_management_system/features/event/presentation/screens/event_screen.dart';
import 'package:school_management_system/features/examination/presentation/screens/examination_screen.dart';
import 'package:school_management_system/features/fee/presentation/screens/fee_screen.dart';
import 'package:school_management_system/features/finance/presentation/screens/finance_screen.dart';
import 'package:school_management_system/features/homework/presentation/screens/homework_screen.dart';
import 'package:school_management_system/features/hostel/presentation/screens/hostel_screen.dart';
import 'package:school_management_system/features/inventory/presentation/screens/inventory_screen.dart';
import 'package:school_management_system/features/leave_management/presentation/screens/leave_management_screen.dart';
import 'package:school_management_system/features/library/presentation/screens/library_screen.dart';
import 'package:school_management_system/features/notification/presentation/screens/notification_screen.dart';
import 'package:school_management_system/features/parent/presentation/screens/parent_dashboard_screen.dart';
import 'package:school_management_system/features/parent/presentation/screens/parent_screen.dart';
import 'package:school_management_system/features/payroll/presentation/screens/payroll_screen.dart';
import 'package:school_management_system/features/profile/presentation/screens/profile_screen.dart';
import 'package:school_management_system/features/reports/presentation/screens/reports_screen.dart';
import 'package:school_management_system/features/result/presentation/screens/class_result_entry_screen.dart';
import 'package:school_management_system/features/result/presentation/screens/grader_screen.dart';
import 'package:school_management_system/features/result/presentation/screens/result_card_screen.dart';
import 'package:school_management_system/features/result/presentation/screens/result_screen.dart';
import 'package:school_management_system/features/settings/presentation/screens/settings_hub_screen.dart';
import 'package:school_management_system/features/settings/presentation/screens/settings_screen.dart';
import 'package:school_management_system/features/settings/presentation/screens/system_settings_screen.dart';
import 'package:school_management_system/features/splash/presentation/screens/session_router_screen.dart';
import 'package:school_management_system/features/splash/presentation/screens/splash_screen.dart';
import 'package:school_management_system/features/staff/presentation/screens/staff_dashboard_screen.dart';
import 'package:school_management_system/features/staff/presentation/screens/staff_screen.dart';
import 'package:school_management_system/features/student/presentation/screens/student_dashboard_screen.dart';
import 'package:school_management_system/features/student/presentation/screens/student_detail_screen.dart';
import 'package:school_management_system/features/subscription/presentation/screens/subscription_screen.dart';
import 'package:school_management_system/features/super_admin/presentation/screens/schools_screen.dart';
import 'package:school_management_system/features/super_admin/presentation/screens/super_admin_dashboard_screen.dart';
import 'package:school_management_system/features/teacher/presentation/screens/teacher_dashboard_screen.dart';
import 'package:school_management_system/features/teacher/presentation/screens/teacher_screen.dart';
import 'package:school_management_system/features/transport/presentation/screens/transport_screen.dart';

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

  void shot(String name, Widget screen,
      {String role = 'school_admin', String userName = 'Demo Admin'}) {
    for (final dark in [false, true]) {
      testWidgets('$name ${dark ? 'dark' : 'light'}', (tester) async {
        DemoMode.enabled = true;
        DemoMode.role = role;
        DemoMode.userName = userName;
        await pumpScreen(tester, screen, dark: dark);
        await golden(tester, dark ? '${name}_dark' : name);
      });
    }
  }

  // Auth (demo mode off so the real forms show)
  for (final dark in [false, true]) {
    testWidgets('login ${dark ? 'dark' : 'light'}', (tester) async {
      DemoMode.enabled = false;
      await pumpScreen(tester, const LoginScreen(), dark: dark);
      await golden(tester, dark ? 'login_dark' : 'login');
    });
  }
  for (final role in ['teacher', 'parent', 'staff']) {
    for (final dark in [false, true]) {
      testWidgets('login_$role ${dark ? 'dark' : 'light'}', (tester) async {
        DemoMode.enabled = false;
        await pumpScreen(tester, LoginScreen(expectedRole: role), dark: dark);
        await golden(tester, dark ? 'login_${role}_dark' : 'login_$role');
      });
    }
  }
  shot('session_router', const SessionRouterScreen());
  shot('forgot_password', const ForgotPasswordScreen());
  shot('reset_password', const ResetPasswordScreen());
  shot('register_school', const SchoolRegistrationScreen());
  shot('signup', const SignUpScreen());
  shot('splash', const SplashScreen());

  // Dashboards
  shot('school_admin_dashboard', const DashboardScreen());
  shot('super_admin_dashboard', const SuperAdminDashboardScreen(),
      role: 'super_admin', userName: 'Super Admin');
  shot('schools', const SchoolsScreen(),
      role: 'super_admin', userName: 'Super Admin');
  shot('student_dashboard', const StudentDashboardScreen(),
      role: 'student', userName: 'Demo Student');
  shot('teacher_dashboard', const TeacherDashboardScreen(),
      role: 'teacher', userName: 'Demo Teacher');
  shot('parent_dashboard', const ParentDashboardScreen(),
      role: 'parent', userName: 'Demo Parent');
  shot('staff_dashboard', const StaffDashboardScreen(),
      role: 'staff', userName: 'Demo Staff');
  shot('subscription', const SubscriptionScreen());

  // Modules
  shot('academic', const AcademicScreen());
  shot('classes', const ClassesScreen());
  shot('teachers', const TeacherScreen());
  shot('attendance', const AttendanceScreen());
  shot('attendance_teacher', const AttendanceScreen(initialTab: 1));
  shot(
      'student_detail',
      const StudentDetailScreen(student: {
        'id': 1,
        'school_id': 1,
        'full_name': 'Ali Hassan',
        'roll_number': '101',
        'class_name': 'Grade 5',
        'section_name': 'B',
        'gender': 'Male',
        'is_active': true,
      }));
  shot('finance', const FinanceScreen());
  shot('communication', const CommunicationCenterScreen());
  // Communication Center, Team Chat tab (tap after load)
  for (final dark in [false, true]) {
    testWidgets('communication_chat ${dark ? 'dark' : 'light'}',
        (tester) async {
      DemoMode.enabled = true;
      DemoMode.role = 'school_admin';
      DemoMode.userName = 'Demo Admin';
      await pumpScreen(tester, const CommunicationCenterScreen(), dark: dark);
      await tester.tap(find.text('Team Chat'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await golden(tester, dark ? 'communication_chat_dark' : 'communication_chat');
    });
  }
  shot('accounting', const AccountingScreen());
  shot('assignments', const AssignmentsScreen());
  shot('classrooms', const ClassroomsScreen());
  shot('events', const EventsScreen());
  shot('examinations', const ExaminationsScreen());
  shot('fees', const FeesScreen());
  shot('homework', const HomeworkScreen());
  shot('hostel', const HostelScreen());
  shot('inventory', const InventoryScreen());
  shot('library', const LibraryScreen());
  shot('notifications', const NotificationsScreen());
  shot('parents', const ParentsScreen());
  shot('payroll', const PayrollScreen());
  shot('leave_management', const LeaveManagementScreen());
  shot('profile', const ProfileScreen());
  shot('reports', const ReportsScreen());
  shot('results', const ResultsScreen());
  shot('grader', const GraderScreen());
  shot('result_card', const ResultCardScreen());
  shot('class_result_entry', const ClassResultEntryScreen());
  // Class Result Entry with exam + class selected (entry grid)
  for (final dark in [false, true]) {
    testWidgets('class_result_entry_grid ${dark ? 'dark' : 'light'}',
        (tester) async {
      DemoMode.enabled = true;
      DemoMode.role = 'school_admin';
      DemoMode.userName = 'Demo Admin';
      await pumpScreen(tester, const ClassResultEntryScreen(), dark: dark);
      await tester.tap(find.byType(DropdownButtonFormField<int>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('First Term 2026').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<int>).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grade 5 B').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump();
      await golden(tester,
          dark ? 'class_result_entry_grid_dark' : 'class_result_entry_grid');
    });
  }
  // Result Card with exam + student selected (view), then Edit mode
  for (final dark in [false, true]) {
    Future<void> openCard(WidgetTester tester) async {
      DemoMode.enabled = true;
      DemoMode.role = 'school_admin';
      DemoMode.userName = 'Demo Admin';
      await pumpScreen(tester, const ResultCardScreen(), dark: dark);
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('First Term 2026').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ali Hassan').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump();
    }

    testWidgets('result_card_view ${dark ? 'dark' : 'light'}',
        (tester) async {
      await openCard(tester);
      await golden(tester, dark ? 'result_card_view_dark' : 'result_card_view');
    });
    testWidgets('result_card_edit ${dark ? 'dark' : 'light'}',
        (tester) async {
      await openCard(tester);
      await tester.ensureVisible(find.byIcon(Icons.edit));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.edit));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.drag(find.byType(ListView).first, const Offset(0, 1200));
      await tester.pump();
      await golden(tester, dark ? 'result_card_edit_dark' : 'result_card_edit');
    });
  }
  shot('settings_hub', const SettingsHubScreen());
  shot('settings', const SettingsScreen());
  shot('system_settings', const SystemSettingsScreen());
  shot('staff', const StaffScreen());
  shot('transport', const TransportScreen());
}
