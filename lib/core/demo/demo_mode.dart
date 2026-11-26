import 'package:shared_preferences/shared_preferences.dart';

/// Demo mode lets the app run fully offline (no Supabase backend yet).
/// Login screen offers "Demo Mode" with a role picker; all modules then
/// read/write the in-memory [DemoStore] instead of Supabase.
class DemoMode {
  DemoMode._();

  static bool enabled = false;
  static String role = 'school_admin';
  static String userName = 'Demo Admin';

  static const int schoolId = 1;
  static const String schoolName = 'HADI Demo School';

  static const roles = <String, String>{
    'super_admin': 'Super Admin',
    'school_admin': 'School Admin',
    'teacher': 'Teacher',
    'parent': 'Parent',
    'student': 'Student',
    'staff': 'Staff',
  };

  static const _names = <String, String>{
    'super_admin': 'Platform Owner',
    'school_admin': 'Demo Principal',
    'teacher': 'Demo Teacher',
    'parent': 'Demo Parent',
    'student': 'Demo Student',
    'staff': 'Demo Staff',
  };

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    enabled = prefs.getBool('demo_enabled') ?? false;
    role = prefs.getString('demo_role') ?? 'school_admin';
    userName = _names[role] ?? 'Demo User';
  }

  static Future<void> start(String demoRole) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('demo_enabled', true);
    await prefs.setString('demo_role', demoRole);
    enabled = true;
    role = demoRole;
    userName = _names[demoRole] ?? 'Demo User';
  }

  static Future<void> stop() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('demo_enabled', false);
    enabled = false;
  }

  static String get homeRoute => switch (role) {
        'super_admin' => '/super-admin',
        'teacher' => '/teacher-dashboard',
        'parent' => '/parent-dashboard',
        'student' => '/student-dashboard',
        'staff' => '/staff-dashboard',
        _ => '/dashboard',
      };
}

/// In-memory demo database. Rows are plain maps like Supabase returns,
/// so existing screens and RecordModuleScreen work unchanged.
class DemoStore {
  DemoStore._();

  static int _nextId = 1000;

  static final Map<String, List<Map<String, dynamic>>> _tables = {
    'schools': [
      {'id': 1, 'school_name': 'HADI Demo School', 'city': 'Islamabad', 'phone': '051-1234567', 'email': 'info@hadidemo.edu.pk', 'status': 'active', 'plan': 'Premium', 'created_at': '2026-01-05'},
      {'id': 2, 'school_name': 'Green Valley Public School', 'city': 'Lahore', 'phone': '042-7654321', 'email': 'admin@greenvalley.edu.pk', 'status': 'active', 'plan': 'Standard', 'created_at': '2026-02-11'},
      {'id': 3, 'school_name': 'Bright Future Academy', 'city': 'Karachi', 'phone': '021-9988776', 'email': 'office@brightfuture.edu.pk', 'status': 'trial', 'plan': 'Basic', 'created_at': '2026-03-02'},
    ],
    'classes': [
      {'id': 1, 'school_id': 1, 'name': 'Grade 1', 'section_name': 'A'},
      {'id': 2, 'school_id': 1, 'name': 'Grade 2', 'section_name': 'A'},
      {'id': 3, 'school_id': 1, 'name': 'Grade 5', 'section_name': 'B'},
      {'id': 4, 'school_id': 1, 'name': 'Grade 8', 'section_name': 'A'},
      {'id': 5, 'school_id': 1, 'name': 'Grade 10', 'section_name': 'A'},
    ],
    'academic_sessions': [
      {'id': 1, 'school_id': 1, 'name': '2026-2027', 'start_date': '2026-04-01', 'end_date': '2027-03-31', 'is_current': true},
      {'id': 2, 'school_id': 1, 'name': '2025-2026', 'start_date': '2025-04-01', 'end_date': '2026-03-31', 'is_current': false},
    ],
    'students': [
      {'id': 1, 'school_id': 1, 'full_name': 'Ali Hassan', 'roll_number': '101', 'class_name': 'Grade 5', 'section_name': 'B', 'gender': 'Male', 'is_active': true},
      {'id': 2, 'school_id': 1, 'full_name': 'Fatima Noor', 'roll_number': '102', 'class_name': 'Grade 5', 'section_name': 'B', 'gender': 'Female', 'is_active': true},
      {'id': 3, 'school_id': 1, 'full_name': 'Ahmed Raza', 'roll_number': '103', 'class_name': 'Grade 8', 'section_name': 'A', 'gender': 'Male', 'is_active': true},
      {'id': 4, 'school_id': 1, 'full_name': 'Ayesha Khan', 'roll_number': '104', 'class_name': 'Grade 8', 'section_name': 'A', 'gender': 'Female', 'is_active': true},
      {'id': 5, 'school_id': 1, 'full_name': 'Bilal Ahmed', 'roll_number': '105', 'class_name': 'Grade 10', 'section_name': 'A', 'gender': 'Male', 'is_active': true},
      {'id': 6, 'school_id': 1, 'full_name': 'Zainab Tariq', 'roll_number': '106', 'class_name': 'Grade 10', 'section_name': 'A', 'gender': 'Female', 'is_active': true},
    ],
    'profiles': [
      {'id': 'demo-teacher-1', 'school_id': 1, 'full_name': 'Miss Sarah Ahmed', 'email': 'sarah@hadidemo.edu.pk', 'role': 'teacher', 'subject': 'Mathematics', 'assigned_class': 'Grade 5', 'assigned_section': 'B', 'is_active': true},
      {'id': 'demo-teacher-2', 'school_id': 1, 'full_name': 'Mr. Usman Ali', 'email': 'usman@hadidemo.edu.pk', 'role': 'teacher', 'subject': 'English', 'assigned_class': 'Grade 8', 'assigned_section': 'A', 'is_active': true},
      {'id': 'demo-teacher-3', 'school_id': 1, 'full_name': 'Miss Hira Shahid', 'email': 'hira@hadidemo.edu.pk', 'role': 'teacher', 'subject': 'Science', 'assigned_class': 'Grade 10', 'assigned_section': 'A', 'is_active': true},
      {'id': 'demo-staff-1', 'school_id': 1, 'full_name': 'Mr. Kamran Iqbal', 'email': 'kamran@hadidemo.edu.pk', 'role': 'staff', 'is_active': true},
      {'id': 'demo-parent-1', 'school_id': 1, 'full_name': 'Mr. Hassan Raza', 'email': 'hassan@example.com', 'role': 'parent', 'is_active': true},
    ],
    'attendance': [
      {'id': 1, 'school_id': 1, 'student_id': 1, 'status': 'present', 'attendance_date': _today()},
      {'id': 2, 'school_id': 1, 'student_id': 2, 'status': 'present', 'attendance_date': _today()},
      {'id': 3, 'school_id': 1, 'student_id': 3, 'status': 'late', 'attendance_date': _today()},
      {'id': 4, 'school_id': 1, 'student_id': 4, 'status': 'present', 'attendance_date': _today()},
      {'id': 5, 'school_id': 1, 'student_id': 5, 'status': 'absent', 'attendance_date': _today()},
      {'id': 6, 'school_id': 1, 'student_id': 6, 'status': 'present', 'attendance_date': _today()},
    ],
    'staff_attendance': _seedStaffAttendance(),
    'fee_payments': [
      {'id': 1, 'school_id': 1, 'student_id': 1, 'amount': 15000, 'payment_date': _today(), 'status': 'paid'},
      {'id': 2, 'school_id': 1, 'student_id': 2, 'amount': 15000, 'payment_date': _today(), 'status': 'paid'},
      {'id': 3, 'school_id': 1, 'student_id': 3, 'amount': 18000, 'payment_date': _today(), 'status': 'paid'},
    ],
    'bank_accounts': [
      {'id': 1, 'school_id': 1, 'bank_name': 'Meezan Bank', 'account_title': 'HADI Demo School', 'account_number': '01234567890123', 'iban': 'PK36MEZN0001234567890123', 'branch': 'Main Branch', 'is_default': true},
      {'id': 2, 'school_id': 1, 'bank_name': 'HBL', 'account_title': 'HADI Demo School', 'account_number': '98765432109876', 'iban': '', 'branch': 'City Branch', 'is_default': false},
    ],
    'fee_categories': [
      {'id': 1, 'school_id': 1, 'name': 'Tuition Fee', 'amount': 15000, 'description': 'Monthly tuition', 'is_active': true},
      {'id': 2, 'school_id': 1, 'name': 'Admission Fee', 'amount': 5000, 'description': 'One-time admission', 'is_active': true},
      {'id': 3, 'school_id': 1, 'name': 'Transport Fee', 'amount': 3000, 'description': 'Monthly transport', 'is_active': true},
    ],
    'student_fees': [
      {'id': 1, 'school_id': 1, 'student_id': 4, 'fee_category_id': 1, 'amount': 18000, 'due_date': '2026-11-10', 'status': 'pending', 'fee_month': '2026-11'},
      {'id': 2, 'school_id': 1, 'student_id': 5, 'fee_category_id': 1, 'amount': 22000, 'due_date': '2026-11-10', 'status': 'pending', 'fee_month': '2026-11'},
      {'id': 3, 'school_id': 1, 'student_id': 6, 'fee_category_id': 1, 'amount': 22000, 'due_date': '2026-11-10', 'status': 'paid', 'fee_month': '2026-11'},
    ],
    'activity_logs': [
      {'id': 1, 'school_id': 1, 'action': 'create', 'title': 'New student admitted', 'description': 'Ali Hassan joined Grade 5-B', 'entity_type': 'student', 'created_at': DateTime.now().toIso8601String()},
      {'id': 2, 'school_id': 1, 'action': 'payment', 'title': 'Fee received', 'description': 'PKR 15,000 collected', 'entity_type': 'fee', 'created_at': DateTime.now().toIso8601String()},
      {'id': 3, 'school_id': 1, 'action': 'update', 'title': 'Attendance marked', 'description': 'Grade 8-A attendance completed', 'entity_type': 'attendance', 'created_at': DateTime.now().toIso8601String()},
    ],
    'events': [
      {'id': 1, 'school_id': 1, 'title': 'Annual Sports Day', 'description': 'Annual sports gala for all classes.', 'event_date': '2026-12-05', 'start_time': '09:00', 'end_time': '13:00', 'location': 'School Ground', 'status': 'upcoming'},
      {'id': 2, 'school_id': 1, 'title': 'Parent-Teacher Meeting', 'description': 'Monthly parent-teacher meeting.', 'event_date': '2026-11-28', 'start_time': '10:00', 'end_time': '12:00', 'location': 'Main Hall', 'status': 'upcoming'},
      {'id': 3, 'school_id': 1, 'title': 'Science Exhibition', 'description': 'Student science projects exhibition.', 'event_date': '2026-11-15', 'start_time': '09:00', 'end_time': '14:00', 'location': 'Science Block', 'status': 'completed'},
    ],
    'notifications': [
      {'id': 1, 'school_id': 1, 'title': 'Mid Term Exams Schedule', 'description': 'Mid term exams start from 10 December.', 'message': 'Mid term exams start from 10 December.', 'category': 'exam', 'type': 'general', 'is_active': true, 'is_read': false, 'starts_at': DateTime.now().toIso8601String(), 'expires_at': null, 'created_at': DateTime.now().toIso8601String(), 'updated_at': DateTime.now().toIso8601String()},
      {'id': 2, 'school_id': 1, 'title': 'Fee Reminder', 'description': 'November fee last date is 15 November.', 'message': 'November fee last date is 15 November.', 'category': 'fee', 'type': 'general', 'is_active': true, 'is_read': false, 'starts_at': DateTime.now().toIso8601String(), 'expires_at': null, 'created_at': DateTime.now().toIso8601String(), 'updated_at': DateTime.now().toIso8601String()},
      {'id': 3, 'school_id': 1, 'title': 'Sports Day', 'description': 'Annual Sports Day on 5 December.', 'message': 'Annual Sports Day on 5 December.', 'category': 'event', 'type': 'general', 'is_active': true, 'is_read': true, 'starts_at': DateTime.now().toIso8601String(), 'expires_at': null, 'created_at': DateTime.now().toIso8601String(), 'updated_at': DateTime.now().toIso8601String()},
    ],
    'hostel_rooms': [
      {'id': 1, 'school_id': 1, 'hostel_name': 'Boys Hostel', 'room_number': '101', 'capacity': 4, 'occupied': 4, 'warden_name': 'Mr. Ahmad', 'status': 'active', 'notes': ''},
      {'id': 2, 'school_id': 1, 'hostel_name': 'Boys Hostel', 'room_number': '102', 'capacity': 4, 'occupied': 3, 'warden_name': 'Mr. Ahmad', 'status': 'active', 'notes': ''},
      {'id': 3, 'school_id': 1, 'hostel_name': 'Girls Hostel', 'room_number': '201', 'capacity': 6, 'occupied': 5, 'warden_name': 'Mrs. Fatima', 'status': 'active', 'notes': ''},
    ],
    'inventory_items': [
      {'id': 1, 'school_id': 1, 'name': 'Whiteboard Markers', 'category': 'Stationery', 'quantity': 120, 'unit': 'pcs', 'reorder_level': 20, 'notes': ''},
      {'id': 2, 'school_id': 1, 'name': 'A4 Paper Reams', 'category': 'Stationery', 'quantity': 15, 'unit': 'reams', 'reorder_level': 10, 'notes': ''},
      {'id': 3, 'school_id': 1, 'name': 'Student Desks', 'category': 'Furniture', 'quantity': 45, 'unit': 'pcs', 'reorder_level': 5, 'notes': ''},
    ],
    'payroll_records': [
      {'id': 1, 'school_id': 1, 'employee_name': 'Ustad Muhammad Ali', 'employee_role': 'Teacher', 'pay_period': 'November 2026', 'basic_salary': 45000, 'allowances': 5000, 'deductions': 0, 'status': 'paid', 'paid_at': '2026-11-01', 'notes': ''},
      {'id': 2, 'school_id': 1, 'employee_name': 'Miss Ayesha Khan', 'employee_role': 'Teacher', 'pay_period': 'November 2026', 'basic_salary': 42000, 'allowances': 4000, 'deductions': 1000, 'status': 'paid', 'paid_at': '2026-11-01', 'notes': ''},
      {'id': 3, 'school_id': 1, 'employee_name': 'Mr. Bilal Hussain', 'employee_role': 'Accountant', 'pay_period': 'November 2026', 'basic_salary': 38000, 'allowances': 3000, 'deductions': 0, 'status': 'pending', 'paid_at': null, 'notes': ''},
    ],
    'leave_requests': [
      {'id': 1, 'school_id': 1, 'user_id': 'demo-teacher-1', 'leave_type': 'Casual', 'start_date': '2026-11-24', 'end_date': '2026-11-25', 'reason': 'Family function', 'status': 'pending', 'approved_by': null, 'approved_at': null, 'created_at': DateTime.now().toIso8601String(), 'profiles': {'full_name': 'Miss Ayesha Khan', 'role': 'teacher'}},
      {'id': 2, 'school_id': 1, 'user_id': 'demo-teacher-2', 'leave_type': 'Sick', 'start_date': '2026-11-18', 'end_date': '2026-11-19', 'reason': 'Fever', 'status': 'approved', 'approved_by': 'demo-admin', 'approved_at': '2026-11-17', 'created_at': DateTime.now().toIso8601String(), 'profiles': {'full_name': 'Ustad Muhammad Ali', 'role': 'teacher'}},
    ],
    'transport_vehicles': [
      {'id': 1, 'school_id': 1, 'vehicle_number': 'LEA-1234', 'route_name': 'Route 1 - Gulberg', 'driver_name': 'Muhammad Aslam', 'driver_phone': '0300-1234567', 'capacity': 30, 'status': 'active', 'notes': ''},
      {'id': 2, 'school_id': 1, 'vehicle_number': 'LEA-5678', 'route_name': 'Route 2 - Model Town', 'driver_name': 'Shahid Mehmood', 'driver_phone': '0321-7654321', 'capacity': 25, 'status': 'active', 'notes': ''},
      {'id': 3, 'school_id': 1, 'vehicle_number': 'LEA-9012', 'route_name': 'Route 3 - DHA', 'driver_name': 'Imran Khan', 'driver_phone': '0333-1122334', 'capacity': 40, 'status': 'maintenance', 'notes': 'Brake service due'},
    ],
    'accounting_entries': [
      {'id': 1, 'school_id': 1, 'description': 'Monthly fee collection', 'entry_type': 'income', 'category': 'Fees', 'amount': 48000, 'entry_date': _today(), 'payment_method': 'bank', 'reference_no': 'RCPT-001', 'notes': ''},
      {'id': 2, 'school_id': 1, 'description': 'Electricity bill', 'entry_type': 'expense', 'category': 'Utilities', 'amount': 12500, 'entry_date': _today(), 'payment_method': 'bank', 'reference_no': 'BILL-221', 'notes': ''},
      {'id': 3, 'school_id': 1, 'description': 'Stationery purchase', 'entry_type': 'expense', 'category': 'Supplies', 'amount': 8200, 'entry_date': _today(), 'payment_method': 'cash', 'reference_no': 'INV-88', 'notes': ''},
    ],
    'books': [
      {'id': 1, 'school_id': 1, 'title': 'Mathematics Grade 5', 'author': 'Punjab Textbook Board', 'isbn': '978-969-001', 'quantity': 40, 'available_quantity': 32, 'class_id': 3, 'classes': {'id': 3, 'name': 'Grade 5', 'section_name': 'B'}},
      {'id': 2, 'school_id': 1, 'title': 'English Grammar in Use', 'author': 'Raymond Murphy', 'isbn': '978-110-002', 'quantity': 25, 'available_quantity': 20, 'class_id': 4, 'classes': {'id': 4, 'name': 'Grade 8', 'section_name': 'A'}},
      {'id': 3, 'school_id': 1, 'title': 'Science Explorer', 'author': 'Oxford Press', 'isbn': '978-019-003', 'quantity': 30, 'available_quantity': 28, 'class_id': 5, 'classes': {'id': 5, 'name': 'Grade 10', 'section_name': 'A'}},
    ],
    'notices': [
      {'id': 1, 'school_id': 1, 'title': 'Parent-Teacher Meeting', 'body': 'PTM will be held on Saturday at 10 AM.', 'created_at': DateTime.now().toIso8601String()},
      {'id': 2, 'school_id': 1, 'title': 'Sports Day', 'body': 'Annual sports day next Friday. All students must participate.', 'created_at': DateTime.now().toIso8601String()},
    ],
    'exams': [
      {'id': 1, 'school_id': 1, 'title': 'Mid Term 2026', 'description': 'Mid term examinations for all classes', 'exam_date': '2026-12-10', 'status': 'upcoming', 'exam_classes': []},
      {'id': 2, 'school_id': 1, 'title': 'First Term 2026', 'description': 'First term examinations', 'exam_date': '2026-09-15', 'status': 'completed', 'exam_classes': []},
    ],
    'exam_subjects': [
      {'id': 1, 'school_id': 1, 'exam_id': 2, 'subject_id': 1, 'total_marks': 100, 'passing_marks': 40},
      {'id': 2, 'school_id': 1, 'exam_id': 2, 'subject_id': 2, 'total_marks': 100, 'passing_marks': 40},
      {'id': 3, 'school_id': 1, 'exam_id': 2, 'subject_id': 3, 'total_marks': 100, 'passing_marks': 40},
      {'id': 4, 'school_id': 1, 'exam_id': 2, 'subject_id': 4, 'total_marks': 100, 'passing_marks': 40},
      {'id': 5, 'school_id': 1, 'exam_id': 2, 'subject_id': 5, 'total_marks': 100, 'passing_marks': 40},
    ],
    'exam_results': [
      {'id': 1, 'school_id': 1, 'student_id': 1, 'exam_id': 2, 'exam_subject_id': 1, 'obtained_marks': 92, 'total_marks': 100, 'grade': 'A+', 'remarks': 'Excellent'},
      {'id': 2, 'school_id': 1, 'student_id': 2, 'exam_id': 2, 'exam_subject_id': 1, 'obtained_marks': 88, 'total_marks': 100, 'grade': 'A', 'remarks': 'Very good'},
      {'id': 3, 'school_id': 1, 'student_id': 3, 'exam_id': 2, 'exam_subject_id': 2, 'obtained_marks': 76, 'total_marks': 100, 'grade': 'B', 'remarks': 'Good effort'},
      {'id': 4, 'school_id': 1, 'student_id': 1, 'exam_id': 2, 'exam_subject_id': 2, 'obtained_marks': 85, 'total_marks': 100, 'grade': 'A', 'remarks': 'Very good'},
      {'id': 5, 'school_id': 1, 'student_id': 1, 'exam_id': 2, 'exam_subject_id': 3, 'obtained_marks': 90, 'total_marks': 100, 'grade': 'A+', 'remarks': 'Excellent'},
      {'id': 6, 'school_id': 1, 'student_id': 1, 'exam_id': 2, 'exam_subject_id': 4, 'obtained_marks': 88, 'total_marks': 100, 'grade': 'A', 'remarks': 'Very good'},
      {'id': 7, 'school_id': 1, 'student_id': 1, 'exam_id': 2, 'exam_subject_id': 5, 'obtained_marks': 95, 'total_marks': 100, 'grade': 'A+', 'remarks': 'Excellent'},
    ],
    'assignments': [
      {'id': 1, 'school_id': 1, 'title': 'Math Worksheet - Fractions', 'description': 'Complete exercise 4.2, questions 1-10.', 'subject': 'Mathematics', 'assigned_class': 'Grade 5', 'assigned_section': 'B', 'assigned_date': _today(), 'start_date': _today(), 'due_date': _today(), 'status': 'active', 'work_type': 'homework', 'audience': 'class', 'created_at': DateTime.now().toIso8601String()},
      {'id': 2, 'school_id': 1, 'title': 'English Essay - My School', 'description': 'Write a 200-word essay about your school.', 'subject': 'English', 'assigned_class': 'Grade 8', 'assigned_section': 'A', 'assigned_date': _today(), 'start_date': _today(), 'due_date': _today(), 'status': 'active', 'work_type': 'assignment', 'audience': 'class', 'created_at': DateTime.now().toIso8601String()},
      {'id': 3, 'school_id': 1, 'title': 'Science Project - Water Cycle', 'description': 'Prepare a chart of the water cycle.', 'subject': 'Science', 'assigned_class': 'Grade 10', 'assigned_section': 'A', 'assigned_date': _today(), 'start_date': _today(), 'due_date': _today(), 'status': 'active', 'work_type': 'assignment', 'audience': 'class', 'created_at': DateTime.now().toIso8601String()},
    ],
    'homework_completions': [
      {'id': 1, 'school_id': 1, 'assignment_id': 1, 'student_id': 1, 'status': 'done'},
    ],
    'subjects': [
      {'id': 1, 'school_id': 1, 'name': 'Urdu', 'code': 'URD'},
      {'id': 2, 'school_id': 1, 'name': 'English', 'code': 'ENG'},
      {'id': 3, 'school_id': 1, 'name': 'Math', 'code': 'MATH'},
      {'id': 4, 'school_id': 1, 'name': 'Science', 'code': 'SCI'},
      {'id': 5, 'school_id': 1, 'name': 'Social Studies', 'code': 'SST'},
    ],
  };

  static String _today() => _day(0);

  static String _day(int offset) {
    final d = DateTime.now().add(Duration(days: offset));
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  static List<Map<String, dynamic>> _seedStaffAttendance() {
    final plan = <String, List<String>>{
      'demo-teacher-1': ['present', 'present', 'absent', 'present', 'present', 'present', 'present', 'present', 'present', 'present'],
      'demo-teacher-2': ['present', 'absent', 'present', 'present', 'absent', 'present', 'present', 'present', 'present', 'present'],
      'demo-teacher-3': ['present', 'present', 'present', 'present', 'present', 'present', 'present', 'present', 'present', 'present'],
    };
    final rows = <Map<String, dynamic>>[];
    var id = 1;
    plan.forEach((staffId, statuses) {
      for (var i = 0; i < statuses.length; i++) {
        rows.add({
          'id': id++,
          'school_id': 1,
          'staff_id': staffId,
          'status': statuses[i],
          'attendance_date': _day(-i),
        });
      }
    });
    return rows;
  }

  static List<Map<String, dynamic>> rows(String table) =>
      List<Map<String, dynamic>>.from(_tables[table] ?? const []);

  static void insert(String table, Map<String, dynamic> row) {
    final list = _tables.putIfAbsent(table, () => []);
    list.insert(0, {...row, 'id': row['id'] ?? _nextId++});
  }

  static void update(String table, Object id, Map<String, dynamic> values) {
    final list = _tables[table];
    if (list == null) return;
    final i = list.indexWhere((r) => r['id'].toString() == id.toString());
    if (i >= 0) list[i] = {...list[i], ...values};
  }

  static void delete(String table, Object id) {
    _tables[table]?.removeWhere((r) => r['id'].toString() == id.toString());
  }
}
