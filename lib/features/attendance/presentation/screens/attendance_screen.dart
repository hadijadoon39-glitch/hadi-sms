import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/demo/demo_mode.dart';
import '../../../../core/network/supabase_client.dart';
import '../../../../core/offline/connectivity_service.dart';
import '../../../../core/offline/offline_store.dart';
import '../../../../core/offline/sync_service.dart';
import '../../../../core/widgets/main_wrapper.dart';
import '../../../student/presentation/screens/student_detail_screen.dart';

/// Attendance register with two tabs:
/// - Students: pick a class + date, mark each student Present/Absent, save.
/// - Teacher: month calendar of a teacher's own attendance + summary cards.
///
/// Only the School Admin (principal), Super Admin and Teachers can mark
/// attendance; Teachers only see their own assigned class and their own
/// record. All other roles get a read-only view (parents see only their
/// children). Once attendance is saved for a class + date it is LOCKED for
/// the teacher and everyone else — only the School Admin / Super Admin can
/// still edit and re-save it.
class AttendanceScreen extends StatefulWidget {
  final int initialTab;

  const AttendanceScreen({super.key, this.initialTab = 0});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen>
    with SingleTickerProviderStateMixin {
  final SupabaseClient _client = SupabaseConfig.client;
  late final TabController _tabs;

  bool _loading = true;
  String? _error;

  int? _schoolId;
  String _role = '';
  Map<String, dynamic>? _myProfile;

  // Students tab
  List<Map<String, dynamic>> _classes = [];
  int _classIndex = 0;
  DateTime _date = DateTime.now();
  List<Map<String, dynamic>> _students = [];
  Map<String, String> _statuses = {};
  Map<String, double?> _attPct = {};
  Map<String, double?> _hwPct = {};
  bool _locked = false;
  bool _loadingStudents = false;
  bool _savingStudents = false;

  // Teacher tab
  List<Map<String, dynamic>> _teachers = [];
  int _teacherIndex = 0;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _selectedDay = DateTime.now();
  Map<String, String> _marks = {};
  Set<String> _eventDays = {};
  int _eventCount = 0;
  bool _loadingTeacher = false;
  bool _savingTeacher = false;

  static const _monthNames = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  bool get _isAdmin => _role == 'principal' || _role == 'school_admin';
  bool get _isSuperAdmin => _role == 'super_admin';
  bool get _isTeacher => _role == 'teacher';
  bool get _isParent => _role == 'parent';
  bool get _canMark => _isAdmin || _isSuperAdmin || _isTeacher;
  bool get _canEditStudents =>
      _canMark && (!_locked || _isAdmin || _isSuperAdmin);

  Map<String, dynamic>? get _selectedClass =>
      _classes.isEmpty ? null : _classes[_classIndex.clamp(0, _classes.length - 1)];

  Map<String, dynamic>? get _selectedTeacher => _teachers.isEmpty
      ? null
      : _teachers[_teacherIndex.clamp(0, _teachers.length - 1)];

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _classLabel(Map<String, dynamic> c) {
    final name = c['name']?.toString().trim() ?? '';
    final section = c['section_name']?.toString().trim() ?? '';
    return section.isEmpty ? name : '$name $section';
  }

  String _classKey(String name, String section) =>
      '${name.trim().toLowerCase()}|${section.trim().toLowerCase()}';

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this, initialIndex: widget.initialTab);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  // ============================================================
  // LOAD
  // ============================================================

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      if (DemoMode.enabled) {
        _schoolId = DemoMode.schoolId;
        _role = DemoMode.role;
        _myProfile = DemoStore.rows('profiles')
            .where((p) => p['role'] == 'teacher')
            .firstOrNull;
        _classes = DemoStore.rows('classes');
        _teachers = DemoStore.rows('profiles')
            .where((p) => p['role'] == 'teacher')
            .toList();
      } else {
        final user = _client.auth.currentUser;
        if (user == null) throw Exception('Please login again.');
        try {
          final profile = await _client
              .from('profiles')
              .select('id, full_name, role, school_id, assigned_class, assigned_section')
              .eq('id', user.id)
              .maybeSingle();
          if (profile == null) throw Exception('Profile not found.');
          _myProfile = Map<String, dynamic>.from(profile);
          _role = profile['role']?.toString().trim().toLowerCase() ?? '';
          final sid = profile['school_id'];
          _schoolId = sid is int ? sid : int.tryParse(sid?.toString() ?? '');
          if (_schoolId == null) {
            throw Exception('Your account is not linked to a school.');
          }
          final classRows = await _client
              .from('classes')
              .select('id, school_id, name, section_name')
              .eq('school_id', _schoolId!)
              .order('name')
              .order('section_name');
          _classes = List<Map<String, dynamic>>.from(classRows);
          final teacherRows = await _client
              .from('profiles')
              .select('id, full_name, assigned_class, assigned_section')
              .eq('school_id', _schoolId!)
              .eq('role', 'teacher')
              .eq('is_active', true)
              .order('full_name');
          _teachers = List<Map<String, dynamic>>.from(teacherRows);
          await OfflineStore.saveMap('att:profile:${user.id}', _myProfile!);
          await OfflineStore.saveRows('att:classes:$_schoolId', _classes);
          await OfflineStore.saveRows('att:teachers:$_schoolId', _teachers);
        } catch (e) {
          // Offline: fall back to the last cached profile/classes/teachers.
          final cachedProfile = OfflineStore.readMap('att:profile:${user.id}');
          if (cachedProfile == null) rethrow;
          _myProfile = cachedProfile;
          _role = cachedProfile['role']?.toString().trim().toLowerCase() ?? '';
          final sid = cachedProfile['school_id'];
          _schoolId = sid is int ? sid : int.tryParse(sid?.toString() ?? '');
          if (_schoolId == null) rethrow;
          _classes = OfflineStore.readRows('att:classes:$_schoolId') ?? [];
          _teachers = OfflineStore.readRows('att:teachers:$_schoolId') ?? [];
        }
      }

      _applyRoleRestrictions();
      _pickDefaultClass(await _studentClassCounts());
      _teacherIndex = 0;

      if (!mounted) return;
      setState(() => _loading = false);
      await _loadStudents();
      await _loadTeacherMonth();
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '${e.message}\n\nCode: ${e.code ?? 'unknown'}';
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  void _applyRoleRestrictions() {
    if (!_isTeacher) return;
    final myClass = _myProfile?['assigned_class']?.toString().trim() ?? '';
    final mySection = _myProfile?['assigned_section']?.toString().trim() ?? '';
    if (myClass.isNotEmpty) {
      final mine = _classes.where((c) =>
          (c['name']?.toString().trim().toLowerCase() ?? '') == myClass.toLowerCase() &&
          (mySection.isEmpty ||
              (c['section_name']?.toString().trim().toLowerCase() ?? '') ==
                  mySection.toLowerCase())).toList();
      _classes = mine.isNotEmpty
          ? mine
          : [
              {'name': myClass, 'section_name': mySection}
            ];
    } else {
      _classes = [];
    }
    if (_myProfile != null) _teachers = [_myProfile!];
  }

  Future<Map<String, int>> _studentClassCounts() async {
    final counts = <String, int>{};
    try {
      final rows = DemoMode.enabled
          ? DemoStore.rows('students')
          : List<Map<String, dynamic>>.from(await _client
              .from('students')
              .select('class_name, section_name')
              .eq('school_id', _schoolId!)
              .eq('is_active', true));
      for (final s in rows) {
        final key = _classKey(s['class_name']?.toString() ?? '',
            s['section_name']?.toString() ?? '');
        counts[key] = (counts[key] ?? 0) + 1;
      }
    } catch (e) {
      debugPrint('Student counts error: $e');
    }
    return counts;
  }

  void _pickDefaultClass(Map<String, int> counts) {
    _classIndex = 0;
    if (_isTeacher || _classes.length <= 1) return;
    // Default to the first class that actually has students.
    for (var i = 0; i < _classes.length; i++) {
      final key = _classKey(_classes[i]['name']?.toString() ?? '',
          _classes[i]['section_name']?.toString() ?? '');
      if ((counts[key] ?? 0) > 0) {
        _classIndex = i;
        return;
      }
    }
  }

  Future<void> _loadStudents() async {
    final cls = _selectedClass;
    if (cls == null && !_isParent) {
      if (mounted) setState(() => _students = []);
      return;
    }
    setState(() => _loadingStudents = true);
    final className = cls?['name']?.toString().trim() ?? '';
    final section = cls?['section_name']?.toString().trim() ?? '';

    try {
      List<Map<String, dynamic>> students;
      final statuses = <String, String>{};
      if (DemoMode.enabled) {
        students = _isParent
            ? DemoStore.rows('students').take(2).toList()
            : DemoStore.rows('students')
                .where((s) =>
                    (s['class_name']?.toString().toLowerCase() ?? '') ==
                        className.toLowerCase() &&
                    (section.isEmpty ||
                        (s['section_name']?.toString().toLowerCase() ?? '') ==
                            section.toLowerCase()))
                .toList();
        for (final row in DemoStore.rows('attendance')) {
          if (row['attendance_date'] == _dateKey(_date)) {
            statuses[row['student_id'].toString()] =
                row['status']?.toString().toLowerCase() ?? '';
          }
        }
      } else {
        final studentsKey =
            'att:students:$_schoolId:${_isParent ? 'parent' : _classKey(className, section)}';
        final statusesKey = 'att:statuses:$_schoolId:${_dateKey(_date)}';
        try {
          // For parents, RLS returns only their own children.
          var query = _client
              .from('students')
              .select('id, admission_number, roll_number, full_name, class_name, section_name')
              .eq('school_id', _schoolId!)
              .eq('is_active', true);
          if (!_isParent) query = query.ilike('class_name', className);
          final rows = _isParent
              ? await query
              : section.isEmpty
                  ? await query.isFilter('section_name', null)
                  : await query.ilike('section_name', section);
          students = List<Map<String, dynamic>>.from(rows);
          await OfflineStore.saveRows(studentsKey, students);
          final ids = students.map((s) => s['id'].toString()).toList();
          if (ids.isNotEmpty) {
            final att = await _client
                .from('attendance')
                .select('student_id, status')
                .eq('school_id', _schoolId!)
                .eq('attendance_date', _dateKey(_date))
                .inFilter('student_id', ids);
            final attRows = <Map<String, dynamic>>[];
            for (final row in att as List) {
              final st = row['status']?.toString().toLowerCase() ?? '';
              if (st.isNotEmpty) {
                statuses[row['student_id'].toString()] = st;
                attRows.add({'student_id': row['student_id'], 'status': st});
              }
            }
            await OfflineStore.saveRows(statusesKey, attRows);
          }
        } catch (e) {
          // Offline: serve the last cached students and statuses.
          final cachedStudents = OfflineStore.readRows(studentsKey);
          if (cachedStudents == null) rethrow;
          students = cachedStudents;
          for (final row in OfflineStore.readRows(statusesKey) ?? const []) {
            final st = row['status']?.toString().toLowerCase() ?? '';
            if (st.isNotEmpty) statuses[row['student_id'].toString()] = st;
          }
        }
      }
      // Include attendance saved offline but not yet synced.
      for (final op in OfflineStore.pendingForTable('attendance')) {
        final payload = op['payload'];
        if (payload is List) {
          for (final row in payload) {
            if (row is Map && row['attendance_date'] == _dateKey(_date)) {
              final st = row['status']?.toString().toLowerCase() ?? '';
              if (st.isNotEmpty) statuses[row['student_id'].toString()] = st;
            }
          }
        }
      }
      students.sort((a, b) => (a['full_name']?.toString() ?? '')
          .toLowerCase()
          .compareTo((b['full_name']?.toString() ?? '').toLowerCase()));
      // Lock: any saved row for this class + date means it was already saved.
      final anySaved = students.any(
          (s) => (statuses[s['id'].toString()] ?? '').isNotEmpty);
      final pcts = await _loadPercentages(students);
      if (!mounted) return;
      setState(() {
        _students = students;
        _statuses = statuses;
        _attPct = pcts.$1;
        _hwPct = pcts.$2;
        _locked = anySaved;
        _loadingStudents = false;
      });
    } catch (e) {
      debugPrint('Load students error: $e');
      if (mounted) setState(() => _loadingStudents = false);
    }
  }

  /// Attendance % = (present + late) / all marked days, overall to date.
  /// Homework % = homework marked done / homework assigned to the student's
  /// class. Both computed live from the tables on every load.
  Future<(Map<String, double?>, Map<String, double?>)> _loadPercentages(
      List<Map<String, dynamic>> students) async {
    final attPct = <String, double?>{};
    final hwPct = <String, double?>{};
    if (students.isEmpty) return (attPct, hwPct);
    final ids = students.map((s) => s['id'].toString()).toList();
    try {
      final history = DemoMode.enabled
          ? DemoStore.rows('attendance')
              .where((r) => ids.contains(r['student_id'].toString()))
              .toList()
          : List<Map<String, dynamic>>.from(await _client
              .from('attendance')
              .select('student_id, status')
              .eq('school_id', _schoolId!)
              .inFilter('student_id', ids));
      final total = <String, int>{};
      final attended = <String, int>{};
      for (final row in history) {
        final id = row['student_id'].toString();
        total[id] = (total[id] ?? 0) + 1;
        final st = row['status']?.toString().toLowerCase() ?? '';
        if (st == 'present' || st == 'late') {
          attended[id] = (attended[id] ?? 0) + 1;
        }
      }
      for (final id in ids) {
        final t = total[id] ?? 0;
        attPct[id] = t == 0 ? null : (attended[id] ?? 0) / t * 100;
      }
    } catch (e) {
      debugPrint('Attendance % error: $e');
    }
    try {
      final assignments = DemoMode.enabled
          ? DemoStore.rows('assignments')
              .where((a) => a['work_type']?.toString() == 'homework')
              .toList()
          : List<Map<String, dynamic>>.from(await _client
              .from('assignments')
              .select('id, assigned_class, assigned_section')
              .eq('school_id', _schoolId!)
              .eq('work_type', 'homework'));
      List<Map<String, dynamic>> completions;
      try {
        completions = DemoMode.enabled
            ? DemoStore.rows('homework_completions')
            : List<Map<String, dynamic>>.from(await _client
                .from('homework_completions')
                .select('assignment_id, student_id, status')
                .eq('school_id', _schoolId!)
                .inFilter('student_id', ids));
      } catch (e) {
        // Table may not exist until migration 017 is applied.
        debugPrint('homework_completions read: $e');
        completions = [];
      }
      for (final s in students) {
        final id = s['id'].toString();
        final sClass = s['class_name']?.toString().trim().toLowerCase() ?? '';
        final sSection =
            s['section_name']?.toString().trim().toLowerCase() ?? '';
        final assigned = assignments.where((a) {
          final aClass =
              a['assigned_class']?.toString().trim().toLowerCase() ?? '';
          final aSection =
              a['assigned_section']?.toString().trim().toLowerCase() ?? '';
          return aClass == sClass && (aSection.isEmpty || aSection == sSection);
        }).toList();
        if (assigned.isEmpty) {
          hwPct[id] = null;
          continue;
        }
        final assignedIds = assigned.map((a) => a['id'].toString()).toSet();
        final done = completions
            .where((c) =>
                c['student_id'].toString() == id &&
                c['status']?.toString().toLowerCase() == 'done' &&
                assignedIds.contains(c['assignment_id'].toString()))
            .length;
        hwPct[id] = done / assigned.length * 100;
      }
    } catch (e) {
      debugPrint('Homework % error: $e');
    }
    return (attPct, hwPct);
  }

  Future<void> _loadTeacherMonth() async {
    final teacher = _selectedTeacher;
    if (teacher == null) return;
    setState(() => _loadingTeacher = true);
    final teacherId = teacher['id'].toString();
    final start = DateTime(_month.year, _month.month, 1);
    final end = DateTime(_month.year, _month.month + 1, 1);
    final marks = <String, String>{};
    final eventDays = <String>{};
    var eventCount = 0;

    try {
      if (DemoMode.enabled) {
        for (final row in DemoStore.rows('staff_attendance')) {
          if (row['staff_id'].toString() != teacherId) continue;
          final d = row['attendance_date']?.toString() ?? '';
          if (d.compareTo(_dateKey(start)) >= 0 && d.compareTo(_dateKey(end)) < 0) {
            marks[d] = row['status']?.toString().toLowerCase() ?? '';
          }
        }
        for (final row in DemoStore.rows('events')) {
          final d = row['event_date']?.toString() ?? '';
          if (d.compareTo(_dateKey(start)) >= 0 && d.compareTo(_dateKey(end)) < 0) {
            eventDays.add(d);
            eventCount++;
          }
        }
      } else {
        final marksKey =
            'att:staff:$_schoolId:$teacherId:${_month.year}-${_month.month.toString().padLeft(2, '0')}';
        try {
          final rows = await _client
              .from('staff_attendance')
              .select('attendance_date, status')
              .eq('school_id', _schoolId!)
              .eq('staff_id', teacher['id'])
              .gte('attendance_date', _dateKey(start))
              .lt('attendance_date', _dateKey(end));
          final markRows = <Map<String, dynamic>>[];
          for (final row in rows as List) {
            final st = row['status']?.toString().toLowerCase() ?? '';
            marks[row['attendance_date'].toString()] = st;
            markRows.add({
              'attendance_date': row['attendance_date'],
              'status': st,
            });
          }
          await OfflineStore.saveRows(marksKey, markRows);
        } catch (e) {
          // Table may not exist until migration 016 is applied; offline
          // reads fall back to the cached marks.
          debugPrint('staff_attendance read: $e');
          for (final row in OfflineStore.readRows(marksKey) ?? const []) {
            marks[row['attendance_date'].toString()] =
                row['status']?.toString().toLowerCase() ?? '';
          }
        }
        // Include teacher attendance saved offline but not yet synced.
        for (final op in OfflineStore.pendingForTable('staff_attendance')) {
          final payload = op['payload'];
          if (payload is Map &&
              payload['staff_id'].toString() == teacherId) {
            final d = payload['attendance_date']?.toString() ?? '';
            if (d.compareTo(_dateKey(start)) >= 0 &&
                d.compareTo(_dateKey(end)) < 0) {
              marks[d] = payload['status']?.toString().toLowerCase() ?? '';
            }
          }
        }
        try {
          final rows = await _client
              .from('events')
              .select('event_date')
              .eq('school_id', _schoolId!)
              .gte('event_date', _dateKey(start))
              .lt('event_date', _dateKey(end));
          for (final row in rows as List) {
            eventDays.add(row['event_date'].toString());
            eventCount++;
          }
        } catch (e) {
          debugPrint('events read: $e');
        }
      }
    } catch (e) {
      debugPrint('Load teacher month error: $e');
    }

    if (!mounted) return;
    setState(() {
      _marks = marks;
      _eventDays = eventDays;
      _eventCount = eventCount;
      _loadingTeacher = false;
    });
  }

  // ============================================================
  // SAVE
  // ============================================================

  Future<void> _saveStudents() async {
    if (_savingStudents || _students.isEmpty || !_canEditStudents) return;
    // A saved register is final (locked), so every student must be marked.
    if (_students.any((s) => (_statuses[s['id'].toString()] ?? '').isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Please mark attendance for all students before saving. Once saved, it cannot be changed.'),
        ),
      );
      return;
    }
    final marked = _students;
    setState(() => _savingStudents = true);
    try {
      if (DemoMode.enabled) {
        for (final s in marked) {
          final id = s['id'].toString();
          final existing = DemoStore.rows('attendance').where((r) =>
              r['student_id'].toString() == id &&
              r['attendance_date'] == _dateKey(_date));
          if (existing.isNotEmpty) {
            DemoStore.update('attendance', existing.first['id'],
                {'status': _statuses[id]});
          } else {
            DemoStore.insert('attendance', {
              'school_id': _schoolId,
              'student_id': s['id'],
              'attendance_date': _dateKey(_date),
              'status': _statuses[id],
            });
          }
        }
      } else {
        final userId = _client.auth.currentUser?.id;
        if (userId == null) throw Exception('No authenticated user found.');
        final rows = [
          for (final s in marked)
            {
              'school_id': _schoolId,
              'student_id': s['id'],
              'attendance_date': _dateKey(_date),
              'status': _statuses[s['id'].toString()],
              'marked_by': userId,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            }
        ];
        var queuedOffline = false;
        if (await ConnectivityService.isOnline()) {
          try {
            await _client
                .from('attendance')
                .upsert(rows, onConflict: 'student_id,attendance_date');
          } catch (e) {
            if (!SyncService.isNetworkError(e)) rethrow;
            queuedOffline = true;
          }
        } else {
          queuedOffline = true;
        }
        if (queuedOffline) {
          await OfflineStore.enqueue(OfflineStore.upsertOp(
              'attendance', rows, 'student_id,attendance_date'));
          if (!mounted) return;
          setState(() => _locked = true);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                  'Attendance saved offline — will sync when connection returns.'),
              backgroundColor: AppColors.warning,
            ),
          );
          return;
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Attendance saved and locked.'),
          backgroundColor: AppColors.success,
        ),
      );
      await _loadStudents();
    } on PostgrestException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${e.message}\nCode: ${e.code ?? 'unknown'}'),
          backgroundColor: AppColors.error,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _savingStudents = false);
    }
  }

  Future<void> _markTeacher(String status) async {
    final teacher = _selectedTeacher;
    if (teacher == null || _savingTeacher || !_canMark) return;
    if (_selectedDay.isAfter(DateTime.now())) return;
    final dayLocked = _marks.containsKey(_dateKey(_selectedDay));
    if (dayLocked && !_isAdmin && !_isSuperAdmin) return;
    setState(() => _savingTeacher = true);
    try {
      if (DemoMode.enabled) {
        final existing = DemoStore.rows('staff_attendance').where((r) =>
            r['staff_id'].toString() == teacher['id'].toString() &&
            r['attendance_date'] == _dateKey(_selectedDay));
        if (existing.isNotEmpty) {
          DemoStore.update(
              'staff_attendance', existing.first['id'], {'status': status});
        } else {
          DemoStore.insert('staff_attendance', {
            'school_id': _schoolId,
            'staff_id': teacher['id'],
            'attendance_date': _dateKey(_selectedDay),
            'status': status,
          });
        }
      } else {
        final userId = _client.auth.currentUser?.id;
        if (userId == null) throw Exception('No authenticated user found.');
        final row = {
          'school_id': _schoolId,
          'staff_id': teacher['id'],
          'attendance_date': _dateKey(_selectedDay),
          'status': status,
          'marked_by': userId,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        };
        var queuedOffline = false;
        if (await ConnectivityService.isOnline()) {
          try {
            await _client
                .from('staff_attendance')
                .upsert(row, onConflict: 'staff_id,attendance_date');
          } catch (e) {
            if (!SyncService.isNetworkError(e)) rethrow;
            queuedOffline = true;
          }
        } else {
          queuedOffline = true;
        }
        if (queuedOffline) {
          await OfflineStore.enqueue(OfflineStore.upsertOp(
              'staff_attendance', row, 'staff_id,attendance_date'));
          if (!mounted) return;
          setState(() => _marks[_dateKey(_selectedDay)] = status);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                  'Teacher attendance saved offline — will sync when connection returns.'),
              backgroundColor: AppColors.warning,
            ),
          );
          return;
        }
      }
      if (!mounted) return;
      setState(() => _marks[_dateKey(_selectedDay)] = status);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Teacher attendance saved.'),
          backgroundColor: AppColors.success,
        ),
      );
    } on PostgrestException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${e.message}\nCode: ${e.code ?? 'unknown'}'),
          backgroundColor: AppColors.error,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _savingTeacher = false);
    }
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return MainWrapper(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 16, 4),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Attendance',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
                  ),
                ),
                IconButton(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh_rounded),
                  tooltip: 'Refresh',
                ),
              ],
            ),
          ),
          if (_loading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            Expanded(child: _buildError())
          else ...[
            TabBar(
              controller: _tabs,
              labelColor: AppColors.primary,
              unselectedLabelColor:
                  Theme.of(context).colorScheme.onSurfaceVariant,
              indicatorColor: AppColors.primary,
              tabs: const [Tab(text: 'Students'), Tab(text: 'Teacher')],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [_buildStudentsTab(), _buildTeacherTab()],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded,
                color: AppColors.error, size: 48),
            const SizedBox(height: 16),
            Text(_error ?? 'An error occurred.', textAlign: TextAlign.center),
            const SizedBox(height: 20),
            FilledButton.tonal(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // STUDENTS TAB
  // ============================================================

  Widget _buildStudentsTab() {
    if (_classes.isEmpty && !_isParent) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _isTeacher
                ? 'No class is assigned to you yet. Please ask your school admin.'
                : 'No classes found. Add classes from the Classes screen.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: _isParent
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 13),
                        decoration: BoxDecoration(
                          border: Border.all(
                              color: Theme.of(context).colorScheme.outline),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text('My Children',
                            style: TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w700)),
                      )
                    : DropdownButtonFormField<int>(
                        key: ValueKey('class-$_classIndex'),
                        initialValue: _classIndex.clamp(0, _classes.length - 1),
                        isExpanded: true,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                        items: [
                          for (var i = 0; i < _classes.length; i++)
                            DropdownMenuItem(
                                value: i, child: Text(_classLabel(_classes[i]))),
                        ],
                        onChanged: _classes.length <= 1
                            ? null
                            : (v) {
                                if (v == null) return;
                                setState(() => _classIndex = v);
                                _loadStudents();
                              },
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(child: _dateField()),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 2, 12, 4),
          child: Row(
            children: [
              Text(
                '${_students.length} students',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              if (_canEditStudents)
                TextButton(
                  onPressed: _students.isEmpty
                      ? null
                      : () => setState(() {
                            for (final s in _students) {
                              _statuses[s['id'].toString()] = 'present';
                            }
                          }),
                  child: const Text('All Present'),
                ),
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 20),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Row(
            children: [
              Expanded(
                child: Text('Name',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              ),
              SizedBox(
                width: 72,
                child: Text('Present',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              ),
              SizedBox(
                width: 72,
                child: Text('Absent',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loadingStudents
              ? const Center(child: CircularProgressIndicator())
              : _students.isEmpty
                  ? Center(
                      child: Text(_isParent
                          ? 'No children found.'
                          : 'No students in this class.'))
                  : RefreshIndicator(
                      onRefresh: _loadStudents,
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                        itemCount: _students.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, i) =>
                            _studentRow(_students[i]),
                      ),
                    ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: _canEditStudents
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_locked)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.lock_rounded,
                                size: 14,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant),
                            const SizedBox(width: 6),
                            Text(
                              'Saved & locked — Admin can still edit.',
                              style: TextStyle(
                                fontSize: 12,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    FilledButton.icon(
                      onPressed: _savingStudents ? null : _saveStudents,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                      ),
                      icon: _savingStudents
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.cloud_done_rounded, size: 19),
                      label:
                          Text(_savingStudents ? 'Saving...' : 'Save Attendance'),
                    ),
                  ],
                )
              : Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _locked
                            ? Icons.lock_rounded
                            : Icons.visibility_rounded,
                        size: 16,
                        color:
                            Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _locked
                            ? 'Saved & locked — only Admin can edit.'
                            : 'View only',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _dateField() {
    final d = _date;
    final label =
        '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
    return InkWell(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: _date,
          firstDate: DateTime(2020),
          lastDate: DateTime.now(),
        );
        if (picked == null) return;
        setState(() => _date = picked);
        _loadStudents();
      },
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).colorScheme.outline),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
            Icon(Icons.calendar_month_rounded,
                size: 19,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }

  String _pctLabel(String label, double? pct) =>
      pct == null ? '$label —' : '$label ${pct.round()}%';

  Widget _studentRow(Map<String, dynamic> student) {
    final id = student['id'].toString();
    final rawName = student['full_name']?.toString().trim() ?? '';
    final name = rawName.isEmpty ? 'Unnamed Student' : rawName;
    final initial = name.substring(0, 1).toUpperCase();
    final status = _statuses[id];
    final roll = student['roll_number']?.toString().trim() ?? '';
    final admission = student['admission_number']?.toString().trim() ?? '';
    final parts = <String>[];
    if (_isParent) {
      final cls = student['class_name']?.toString().trim() ?? '';
      final sec = student['section_name']?.toString().trim() ?? '';
      if (cls.isNotEmpty) parts.add(sec.isEmpty ? cls : '$cls $sec');
    } else if (roll.isNotEmpty) {
      parts.add('Roll: $roll');
    } else if (admission.isNotEmpty) {
      parts.add('Admission: $admission');
    }
    if (status == 'late') parts.add('Late');
    if (status == 'leave') parts.add('Leave');
    parts.add(_pctLabel('Att', _attPct[id]));
    parts.add(_pctLabel('HW', _hwPct[id]));
    final subtitle = parts.join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => StudentDetailScreen(student: student),
                ),
              ),
              borderRadius: BorderRadius.circular(10),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor:
                        Theme.of(context).colorScheme.primaryContainer,
                    child: Text(
                      initial,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 14.5)),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 72,
            child: Center(
              child: _radio(
                selected: status == 'present',
                onTap: _canEditStudents
                    ? () => setState(() => _statuses[id] = 'present')
                    : null,
              ),
            ),
          ),
          SizedBox(
            width: 72,
            child: Center(
              child: _radio(
                selected: status == 'absent',
                onTap: _canEditStudents
                    ? () => setState(() => _statuses[id] = 'absent')
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _radio({required bool selected, VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Opacity(
        opacity: onTap == null && !selected ? 0.55 : 1,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected ? AppColors.primary : Colors.transparent,
            border: Border.all(
              color: selected
                  ? AppColors.primary
                  : Theme.of(context).colorScheme.outline,
              width: 1.6,
            ),
          ),
          child: selected
              ? const Icon(Icons.check, size: 17, color: Colors.white)
              : null,
        ),
      ),
    );
  }

  // ============================================================
  // TEACHER TAB
  // ============================================================

  Widget _buildTeacherTab() {
    if (_teachers.isEmpty) {
      return const Center(child: Text('No teachers found.'));
    }
    final presentCount = _marks.values.where((s) => s == 'present').length;
    final absentCount = _marks.values.where((s) => s == 'absent').length;
    final selectedStatus = _marks[_dateKey(_selectedDay)];
    final isFuture = _selectedDay.isAfter(DateTime.now());
    final dayLocked = selectedStatus != null;
    final canEditDay =
        _canMark && (!dayLocked || _isAdmin || _isSuperAdmin);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        DropdownButtonFormField<int>(
          key: ValueKey('teacher-$_teacherIndex'),
          initialValue: _teacherIndex.clamp(0, _teachers.length - 1),
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Teacher',
            border: OutlineInputBorder(),
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          items: [
            for (var i = 0; i < _teachers.length; i++)
              DropdownMenuItem(
                value: i,
                child: Text(_teachers[i]['full_name']?.toString() ?? 'Teacher'),
              ),
          ],
          onChanged: _teachers.length <= 1
              ? null
              : (v) {
                  if (v == null) return;
                  setState(() => _teacherIndex = v);
                  _loadTeacherMonth();
                },
        ),
        const SizedBox(height: 16),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => _changeMonth(-1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Expanded(
                      child: Text(
                        '${_monthNames[_month.month - 1]} ${_month.year}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w900),
                      ),
                    ),
                    IconButton(
                      onPressed: () => _changeMonth(1),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (final d in ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'])
                      Expanded(
                        child: Text(
                          d,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                if (_loadingTeacher)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(),
                  )
                else
                  _buildCalendar(),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            _summaryCard('Present', presentCount, AppColors.success,
                Icons.how_to_reg_rounded),
            const SizedBox(width: 10),
            _summaryCard('Absent', absentCount, AppColors.error,
                Icons.person_off_rounded),
            const SizedBox(width: 10),
            _summaryCard('Event', _eventCount, AppColors.primary,
                Icons.event_rounded),
          ],
        ),
        const SizedBox(height: 18),
        if (!_canMark)
          Text(
            'Status on ${_selectedDay.day} ${_monthNames[_selectedDay.month - 1]} ${_selectedDay.year}: '
            '${selectedStatus == null ? 'Not marked' : selectedStatus[0].toUpperCase() + selectedStatus.substring(1)}',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
          )
        else ...[
          Text(
            'Mark attendance for ${_selectedDay.day} ${_monthNames[_selectedDay.month - 1]} ${_selectedDay.year}',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: selectedStatus == 'present'
                    ? FilledButton.icon(
                        onPressed: null,
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('Present'),
                      )
                    : OutlinedButton.icon(
                        onPressed: (isFuture || _savingTeacher || !canEditDay)
                            ? null
                            : () => _markTeacher('present'),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('Present'),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: selectedStatus == 'absent'
                    ? FilledButton.icon(
                        onPressed: null,
                        style: FilledButton.styleFrom(
                            backgroundColor: AppColors.error),
                        icon: const Icon(Icons.close_rounded, size: 18),
                        label: const Text('Absent'),
                      )
                    : OutlinedButton.icon(
                        onPressed: (isFuture || _savingTeacher || !canEditDay)
                            ? null
                            : () => _markTeacher('absent'),
                        icon: const Icon(Icons.close_rounded, size: 18),
                        label: const Text('Absent'),
                      ),
              ),
            ],
          ),
          if (dayLocked)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Icon(Icons.lock_rounded,
                      size: 14,
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Text(
                    canEditDay
                        ? 'Saved & locked — Admin can still edit.'
                        : 'Saved & locked — only Admin can edit.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          if (isFuture)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Future dates cannot be marked.',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ],
    );
  }

  void _changeMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
      final now = DateTime.now();
      _selectedDay = (_month.year == now.year && _month.month == now.month)
          ? now
          : DateTime(_month.year, _month.month, 1);
    });
    _loadTeacherMonth();
  }

  Widget _buildCalendar() {
    final first = DateTime(_month.year, _month.month, 1);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final leading = first.weekday - 1;
    final cells = <DateTime>[
      for (var i = leading; i > 0; i--) first.subtract(Duration(days: i)),
      for (var d = 1; d <= daysInMonth; d++) DateTime(_month.year, _month.month, d),
    ];
    while (cells.length % 7 != 0) {
      cells.add(cells.last.add(const Duration(days: 1)));
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        childAspectRatio: 0.85,
      ),
      itemCount: cells.length,
      itemBuilder: (context, i) => _dayCell(cells[i]),
    );
  }

  Widget _dayCell(DateTime day) {
    final inMonth = day.month == _month.month;
    final key = _dateKey(day);
    final isSelected = key == _dateKey(_selectedDay);
    final isToday = key == _dateKey(DateTime.now());
    final mark = _marks[key];
    final hasEvent = _eventDays.contains(key);
    final scheme = Theme.of(context).colorScheme;

    Color? markColor;
    if (mark == 'present') markColor = AppColors.success;
    if (mark == 'absent') markColor = AppColors.error;
    if (mark == 'late') markColor = AppColors.warning;
    if (mark == 'leave') markColor = AppColors.info;

    return InkWell(
      onTap: () {
        setState(() {
          _selectedDay = day;
          if (!inMonth) _month = DateTime(day.year, day.month);
        });
        if (!inMonth) _loadTeacherMonth();
      },
      borderRadius: BorderRadius.circular(12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isSelected ? AppColors.primary : Colors.transparent,
              border: (!isSelected && isToday)
                  ? Border.all(color: AppColors.primary, width: 1.4)
                  : null,
            ),
            child: Text(
              '${day.day}',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: isSelected || isToday
                    ? FontWeight.w900
                    : FontWeight.w600,
                color: isSelected
                    ? Colors.white
                    : (inMonth
                        ? scheme.onSurface
                        : scheme.onSurfaceVariant.withValues(alpha: 0.55)),
              ),
            ),
          ),
          const SizedBox(height: 3),
          SizedBox(
            height: 5,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (markColor != null)
                  Container(
                    width: 5,
                    height: 5,
                    decoration:
                        BoxDecoration(shape: BoxShape.circle, color: markColor),
                  ),
                if (markColor != null && hasEvent) const SizedBox(width: 3),
                if (hasEvent)
                  Container(
                    width: 5,
                    height: 5,
                    decoration: const BoxDecoration(
                        shape: BoxShape.circle, color: AppColors.primary),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryCard(String label, int count, Color color, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.16)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  count.toString().padLeft(2, '0'),
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: color,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
