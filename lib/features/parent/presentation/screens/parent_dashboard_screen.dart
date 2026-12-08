import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/demo/demo_mode.dart';
import '../../../../core/network/supabase_client.dart';

class ParentDashboardData {
  final List<Map<String, dynamic>> children;
  final Map<String, List<Map<String, dynamic>>> workByStudent;
  final List<Map<String, dynamic>> notifications;
  final int attendancePresent;
  final int attendanceAbsent;
  final int homeworkCount;
  final int assignmentCount;
  final double pendingFees;
  final List<Map<String, dynamic>> recentResults;
  // Per child: 'yyyy-MM-dd' -> status (present/absent/late/leave).
  final Map<String, Map<String, String>> attendanceByStudent;
  // Per child: student_fees rows (amount, paid_amount, due_date, fee_month,
  // status, challan_number, receipt_number).
  final Map<String, List<Map<String, dynamic>>> feesByStudent;
  // Per child: fee_payments rows (amount, payment_date, method, receipt).
  final Map<String, List<Map<String, dynamic>>> paymentsByStudent;

  const ParentDashboardData({
    required this.children,
    required this.workByStudent,
    required this.notifications,
    required this.attendancePresent,
    required this.attendanceAbsent,
    required this.homeworkCount,
    required this.assignmentCount,
    required this.pendingFees,
    required this.recentResults,
    required this.attendanceByStudent,
    required this.feesByStudent,
    required this.paymentsByStudent,
  });
}

final parentDashboardProvider =
    FutureProvider.autoDispose<ParentDashboardData>((ref) async {
  if (DemoMode.enabled) {
    final children = DemoStore.rows('students').take(2).toList();
    final work = DemoStore.rows('assignments');
    final attendanceByStudent = <String, Map<String, String>>{};
    for (final row in DemoStore.rows('attendance')) {
      final key = row['student_id']?.toString();
      final date = DateTime.tryParse(row['attendance_date']?.toString() ?? '');
      if (key == null || date == null) continue;
      attendanceByStudent.putIfAbsent(key, () => {})[_ymd(date)] =
          row['status']?.toString().toLowerCase() ?? '';
    }
    final feesByStudent = <String, List<Map<String, dynamic>>>{};
    for (final row in DemoStore.rows('student_fees')) {
      feesByStudent
          .putIfAbsent(row['student_id']?.toString() ?? '', () => [])
          .add(row);
    }
    final paymentsByStudent = <String, List<Map<String, dynamic>>>{};
    for (final row in DemoStore.rows('fee_payments')) {
      paymentsByStudent
          .putIfAbsent(row['student_id']?.toString() ?? '', () => [])
          .add(row);
    }
    return ParentDashboardData(
      children: children,
      workByStudent: {for (final c in children) (c['id']?.toString() ?? ''): work},
      notifications: DemoStore.rows('notices'),
      attendancePresent: 5,
      attendanceAbsent: 1,
      homeworkCount: work.where((w) => w['work_type'] == 'homework').length,
      assignmentCount: work.where((w) => w['work_type'] == 'assignment').length,
      pendingFees: 40000,
      recentResults: DemoStore.rows('exam_results'),
      attendanceByStudent: attendanceByStudent,
      feesByStudent: feesByStudent,
      paymentsByStudent: paymentsByStudent,
    );
  }

  final client = SupabaseConfig.client;
  final user = client.auth.currentUser;

  if (user == null) {
    throw const AuthException('Please login again.');
  }

  final profile = await client
      .from('profiles')
      .select('id, full_name, email, school_id, role, is_active')
      .eq('id', user.id)
      .maybeSingle();

  if (profile == null) {
    throw const AuthException('Parent profile was not found.');
  }

  if ((profile['role']?.toString().toLowerCase() ?? '') != 'parent') {
    throw const AuthException('This account is not a parent account.');
  }

  if (profile['is_active'] == false) {
    throw const AuthException('This parent account is inactive.');
  }

  final schoolId = profile['school_id'];
  if (schoolId == null) {
    throw const AuthException('Parent account is not linked to a school.');
  }

  // RLS returns only children linked to this parent (explicit parent_student_links
  // or the legacy parent_email fallback), so one parent can safely have multiple children.
  final childrenResponse = await client
      .from('students')
      .select(
        'id, admission_number, full_name, class_name, section_name, '
        'date_of_birth, is_active, father_name, parent_email, mobile_number',
      )
      .eq('school_id', schoolId)
      .eq('is_active', true)
      .order('full_name');

  final children = List<Map<String, dynamic>>.from(childrenResponse);
  final childIds = children
      .map((e) => e['id']?.toString())
      .whereType<String>()
      .where((id) => id.isNotEmpty)
      .toList();

  int present = 0;
  int absent = 0;
  double pendingFees = 0;
  List<Map<String, dynamic>> recentResults = [];
  List<Map<String, dynamic>> notifications = [];
  final workByStudent = <String, List<Map<String, dynamic>>>{
    for (final id in childIds) id: <Map<String, dynamic>>[],
  };
  final attendanceByStudent = <String, Map<String, String>>{};
  final feesByStudent = <String, List<Map<String, dynamic>>>{};
  final paymentsByStudent = <String, List<Map<String, dynamic>>>{};

  if (childIds.isNotEmpty) {
    final attendance = await client
        .from('attendance')
        .select('student_id, status, attendance_date')
        .eq('school_id', schoolId)
        .inFilter('student_id', childIds);

    for (final row in attendance) {
      final status = row['status']?.toString().toLowerCase();
      if (status == 'present') present++;
      if (status == 'absent') absent++;
      final date = DateTime.tryParse(row['attendance_date']?.toString() ?? '');
      if (date != null) {
        attendanceByStudent
            .putIfAbsent(row['student_id']?.toString() ?? '', () => {})[_ymd(date)] =
            status ?? '';
      }
    }

    final workResponse = await client
        .from('assignments')
        .select(
          'id, title, description, subject, assigned_class, assigned_section, '
          'assigned_date, start_date, due_date, status, work_type, audience',
        )
        .eq('school_id', schoolId)
        .order('start_date', ascending: false);
    final workRows = List<Map<String, dynamic>>.from(workResponse);

    final workIds = workRows
        .map((row) => row['id']?.toString())
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toList();

    final targetMap = <String, Set<String>>{};
    if (workIds.isNotEmpty) {
      final targetsResponse = await client
          .from('assignment_students')
          .select('assignment_id, student_id')
          .inFilter('assignment_id', workIds);
      for (final target in targetsResponse) {
        final assignmentId = target['assignment_id']?.toString();
        final studentId = target['student_id']?.toString();
        if (assignmentId == null || studentId == null) continue;
        targetMap.putIfAbsent(assignmentId, () => <String>{}).add(studentId);
      }
    }

    bool sameText(dynamic a, dynamic b) {
      return (a?.toString().trim().toLowerCase() ?? '') ==
          (b?.toString().trim().toLowerCase() ?? '');
    }

    bool isCurrent(Map<String, dynamic> row) {
      final status = row['status']?.toString().toLowerCase() ?? 'active';
      if (status == 'completed' || status == 'cancelled') return false;
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final start = DateTime.tryParse(
        (row['start_date'] ?? row['assigned_date'])?.toString() ?? '',
      );
      final due = DateTime.tryParse(row['due_date']?.toString() ?? '');
      if (start != null && DateTime(start.year, start.month, start.day).isAfter(today)) {
        return false;
      }
      if (due != null && DateTime(due.year, due.month, due.day).isBefore(today)) {
        return false;
      }
      return true;
    }

    for (final row in workRows) {
      if (!isCurrent(row)) continue;
      final assignmentId = row['id']?.toString();
      final audience = row['audience']?.toString() == 'students' ? 'students' : 'class';

      for (final child in children) {
        final childId = child['id']?.toString();
        if (childId == null) continue;

        bool applies = false;
        if (audience == 'students') {
          applies = assignmentId != null && (targetMap[assignmentId]?.contains(childId) ?? false);
        } else {
          final classMatches = sameText(child['class_name'], row['assigned_class']);
          final assignedSection = row['assigned_section']?.toString().trim() ?? '';
          final sectionMatches = assignedSection.isEmpty ||
              sameText(child['section_name'], assignedSection);
          applies = classMatches && sectionMatches;
        }

        if (applies) {
          workByStudent.putIfAbsent(childId, () => <Map<String, dynamic>>[]).add(row);
        }
      }
    }

    final fees = await client
        .from('student_fees')
        .select(
          'student_id, fee_category_id, amount, paid_amount, due_date, '
          'fee_month, status, challan_number, receipt_number',
        )
        .eq('school_id', schoolId)
        .inFilter('student_id', childIds)
        .order('due_date', ascending: false);

    for (final row in fees) {
      final map = Map<String, dynamic>.from(row);
      feesByStudent.putIfAbsent(map['student_id']?.toString() ?? '', () => []).add(map);
      final status = row['status']?.toString().toLowerCase();
      if (status != 'paid' && status != 'cancelled') {
        final amount = row['amount'];
        if (amount is num) {
          pendingFees += amount.toDouble();
        } else {
          pendingFees += double.tryParse(amount?.toString() ?? '') ?? 0;
        }
      }
    }

    final payments = await client
        .from('fee_payments')
        .select(
          'student_id, student_fee_id, amount, payment_date, '
          'payment_method, receipt_number, status',
        )
        .eq('school_id', schoolId)
        .inFilter('student_id', childIds)
        .order('payment_date', ascending: false)
        .limit(50);

    for (final row in payments) {
      final map = Map<String, dynamic>.from(row);
      paymentsByStudent
          .putIfAbsent(map['student_id']?.toString() ?? '', () => [])
          .add(map);
    }

    final results = await client
        .from('exam_results')
        .select(
          'student_id, exam_id, exam_subject_id, obtained_marks, grade, '
          'remarks, created_at',
        )
        .eq('school_id', schoolId)
        .inFilter('student_id', childIds)
        .order('created_at', ascending: false)
        .limit(10);
    recentResults = List<Map<String, dynamic>>.from(results);

    final notificationResponse = await client
        .from('parent_work_notifications')
        .select(
          'id, student_id, assignment_id, title, message, is_read, created_at',
        )
        .order('created_at', ascending: false)
        .limit(20);
    notifications = List<Map<String, dynamic>>.from(notificationResponse);
  }

  var homeworkCount = 0;
  var assignmentCount = 0;
  for (final rows in workByStudent.values) {
    for (final row in rows) {
      if (row['work_type']?.toString() == 'homework') {
        homeworkCount++;
      } else {
        assignmentCount++;
      }
    }
  }

  return ParentDashboardData(
    children: children,
    workByStudent: workByStudent,
    notifications: notifications,
    attendancePresent: present,
    attendanceAbsent: absent,
    homeworkCount: homeworkCount,
    assignmentCount: assignmentCount,
    pendingFees: pendingFees,
    recentResults: recentResults,
    attendanceByStudent: attendanceByStudent,
    feesByStudent: feesByStudent,
    paymentsByStudent: paymentsByStudent,
  );
});

String _ymd(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class ParentDashboardScreen extends ConsumerWidget {
  const ParentDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(parentDashboardProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: cs.surfaceContainerLowest,
      appBar: AppBar(
        title: const Text(
          'Parent Dashboard',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(parentDashboardProvider),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 54,
                  color: AppColors.error,
                ),
                const SizedBox(height: 12),
                Text(
                  error
                      .toString()
                      .replaceFirst('AuthException(message: ', '')
                      .replaceFirst('Exception: ', '')
                      .replaceFirst(')', ''),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => ref.invalidate(parentDashboardProvider),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Try Again'),
                ),
              ],
            ),
          ),
        ),
        data: (data) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(parentDashboardProvider),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            children: [
              if (data.notifications.isNotEmpty) ...[
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'School Work Updates',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '${data.notifications.where((n) => n['is_read'] != true).length} new',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ...data.notifications.take(5).map(
                      (notification) => Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Icon(
                            notification['is_read'] == true
                                ? Icons.notifications_none_rounded
                                : Icons.notifications_active_rounded,
                            color: AppColors.primary,
                          ),
                          title: Text(
                            notification['title']?.toString() ?? 'School work update',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: Text(notification['message']?.toString() ?? ''),
                        ),
                      ),
                    ),
                const SizedBox(height: 16),
              ],
              const Text(
                'My Children',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 12),
              if (data.children.isEmpty)
                const _InfoCard(
                  icon: Icons.person_off_outlined,
                  title: 'No child linked yet',
                  subtitle:
                      'Ask the school administration to link your parent account with the student record.',
                )
              else
                ...data.children.map((child) {
                  final childId = child['id']?.toString();
                  final work = childId == null
                      ? const <Map<String, dynamic>>[]
                      : data.workByStudent[childId] ?? const <Map<String, dynamic>>[];
                  return _ChildCard(
                    child: child,
                    work: work,
                    attendance: childId == null
                        ? const <String, String>{}
                        : data.attendanceByStudent[childId] ?? const <String, String>{},
                    fees: childId == null
                        ? const <Map<String, dynamic>>[]
                        : data.feesByStudent[childId] ?? const <Map<String, dynamic>>[],
                    payments: childId == null
                        ? const <Map<String, dynamic>>[]
                        : data.paymentsByStudent[childId] ?? const <Map<String, dynamic>>[],
                  );
                }),
              const SizedBox(height: 14),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _MetricCard(
                    title: 'Present',
                    value: '${data.attendancePresent}',
                    icon: Icons.check_circle_outline_rounded,
                  ),
                  _MetricCard(
                    title: 'Absent',
                    value: '${data.attendanceAbsent}',
                    icon: Icons.cancel_outlined,
                  ),
                  _MetricCard(
                    title: 'Homework',
                    value: '${data.homeworkCount}',
                    icon: Icons.menu_book_outlined,
                  ),
                  _MetricCard(
                    title: 'Assignments',
                    value: '${data.assignmentCount}',
                    icon: Icons.assignment_outlined,
                  ),
                  _MetricCard(
                    title: 'Pending Fees',
                    value: 'PKR ${data.pendingFees.toStringAsFixed(0)}',
                    icon: Icons.payments_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 22),
              const Text(
                'Recent Results',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 10),
              if (data.recentResults.isEmpty)
                const _InfoCard(
                  icon: Icons.assessment_outlined,
                  title: 'No results available',
                  subtitle:
                      'Exam results will appear here after the school publishes them.',
                )
              else
                ...data.recentResults.map(
                  (result) => Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: const Icon(Icons.assessment_outlined),
                      title: Text(
                        'Marks: ${result['obtained_marks'] ?? '-'}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        'Grade: ${result['grade'] ?? '-'}'
                        '${result['remarks'] == null ? '' : ' • ${result['remarks']}'}',
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChildCard extends StatelessWidget {
  const _ChildCard({
    required this.child,
    required this.work,
    required this.attendance,
    required this.fees,
    required this.payments,
  });

  final Map<String, dynamic> child;
  final List<Map<String, dynamic>> work;
  // 'yyyy-MM-dd' -> status for this child.
  final Map<String, String> attendance;
  final List<Map<String, dynamic>> fees;
  final List<Map<String, dynamic>> payments;

  String _date(dynamic value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '');
    if (parsed == null) return 'No due date';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${parsed.day} ${months[parsed.month - 1]} ${parsed.year}';
  }

  @override
  Widget build(BuildContext context) {
    final name = child['full_name']?.toString() ?? 'Student';
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    final className = child['class_name']?.toString() ?? '-';
    final section = child['section_name']?.toString().trim() ?? '';
    final cs = Theme.of(context).colorScheme;

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(child: Text(initial)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                      Text(
                        '$className${section.isEmpty ? '' : ' • Section $section'} • Admission: ${child['admission_number'] ?? '-'}',
                        style: TextStyle(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 12),
            const Text(
              'Current Homework & Assignments',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            if (work.isEmpty)
              Text(
                'No current school work for this child.',
                style: TextStyle(color: cs.onSurfaceVariant),
              )
            else
              ...work.map((item) {
                final isHomework = item['work_type']?.toString() == 'homework';
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        isHomework ? Icons.menu_book_outlined : Icons.assignment_outlined,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item['title']?.toString() ?? (isHomework ? 'Homework' : 'Assignment'),
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            Text(
                              '${item['subject'] ?? 'Subject'} • Due ${_date(item['due_date'])}',
                              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                            ),
                            if ((item['description']?.toString().trim() ?? '').isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(item['description'].toString()),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 12),
            _AttendanceCalendar(attendance: attendance),
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 12),
            _FeeChallans(fees: fees, payments: payments),
          ],
        ),
      ),
    );
  }
}

/// This month's attendance calendar: one coloured dot per marked day.
/// Colours: present green, absent red, late amber, leave blue.
class _AttendanceCalendar extends StatelessWidget {
  const _AttendanceCalendar({required this.attendance});

  final Map<String, String> attendance;

  Color _color(String status) {
    switch (status) {
      case 'present':
        return Colors.green;
      case 'absent':
        return Colors.red;
      case 'late':
        return Colors.amber.shade700;
      case 'leave':
        return Colors.blue;
      default:
        return Colors.transparent;
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, 1);
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final leading = first.weekday - 1; // Monday-first.
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    var present = 0;
    var marked = 0;
    for (final entry in attendance.entries) {
      final date = DateTime.tryParse(entry.key);
      if (date == null || date.year != now.year || date.month != now.month) continue;
      marked++;
      if (entry.value == 'present') present++;
    }
    final percent = marked == 0 ? null : (present * 100 / marked).round();
    final cs = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Attendance Calendar', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
            Text(
              percent == null ? 'No record yet' : '$percent% this month',
              style: TextStyle(fontWeight: FontWeight.w800, color: cs.primary),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '${months[now.month - 1]} ${now.year} • $present present / $marked days marked',
          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            Text('M', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
            Text('T', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
            Text('W', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
            Text('T', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
            Text('F', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
            Text('S', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
            Text('S', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
          ],
        ),
        const SizedBox(height: 4),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
          ),
          itemCount: leading + daysInMonth,
          itemBuilder: (context, index) {
            if (index < leading) return const SizedBox.shrink();
            final day = index - leading + 1;
            final status = attendance[_ymd(DateTime(now.year, now.month, day))] ?? '';
            final color = _color(status);
            return Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: day == now.day
                    ? Border.all(color: cs.primary, width: 1.5)
                    : null,
              ),
              child: Text(
                '$day',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: status.isEmpty ? FontWeight.w400 : FontWeight.w800,
                  color: status.isEmpty ? null : color,
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          children: [
            const _LegendDot(color: Colors.green, label: 'Present'),
            const _LegendDot(color: Colors.red, label: 'Absent'),
            _LegendDot(color: Colors.amber.shade700, label: 'Late'),
            const _LegendDot(color: Colors.blue, label: 'Leave'),
          ],
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      );
}

/// Fee challans for this child: each challan's amount, paid, balance,
/// due date and status, plus the paid history underneath.
class _FeeChallans extends StatelessWidget {
  const _FeeChallans({required this.fees, required this.payments});

  final List<Map<String, dynamic>> fees;
  final List<Map<String, dynamic>> payments;

  double _num(dynamic value) =>
      value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '') ?? 0;

  String _date(dynamic value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '');
    if (parsed == null) return '-';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${parsed.day} ${months[parsed.month - 1]} ${parsed.year}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Fee Challans', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (fees.isEmpty)
          Text('No fee challans yet.', style: TextStyle(color: cs.onSurfaceVariant))
        else
          ...fees.map((fee) {
            final amount = _num(fee['amount']);
            final paid = _num(fee['paid_amount']);
            final balance = amount - paid;
            final status = fee['status']?.toString().toLowerCase() ?? '';
            final due = DateTime.tryParse(fee['due_date']?.toString() ?? '');
            final overdue = due != null &&
                DateTime(due.year, due.month, due.day).isBefore(today) &&
                status != 'paid';
            final title = fee['challan_number']?.toString().isNotEmpty == true
                ? 'Challan ${fee['challan_number']}'
                : (fee['fee_month']?.toString().isNotEmpty == true
                    ? 'Fee — ${fee['fee_month']}'
                    : 'Fee challan');
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: overdue
                              ? Colors.red.withValues(alpha: 0.15)
                              : AppColors.primary.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          overdue ? 'Overdue' : status.isEmpty ? 'Pending' : status,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: overdue ? Colors.red : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Amount PKR ${amount.toStringAsFixed(0)} • Paid PKR ${paid.toStringAsFixed(0)} • Balance PKR ${balance.toStringAsFixed(0)}',
                    style: const TextStyle(fontSize: 13),
                  ),
                  Text(
                    'Due ${_date(fee['due_date'])}'
                    '${fee['receipt_number'] == null ? '' : ' • Receipt ${fee['receipt_number']}'}',
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            );
          }),
        if (payments.isNotEmpty) ...[
          const SizedBox(height: 4),
          const Text('Paid History', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          ...payments.map(
            (payment) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_outline_rounded, size: 16, color: Colors.green),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'PKR ${_num(payment['amount']).toStringAsFixed(0)} • ${_date(payment['payment_date'])}'
                      '${payment['payment_method'] == null ? '' : ' • ${payment['payment_method']}'}'
                      '${payment['receipt_number'] == null ? '' : ' • ${payment['receipt_number']}'}',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.title, required this.value, required this.icon});

  final String title;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 190,
      child: Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 12)),
                    const SizedBox(height: 4),
                    Text(
                      value,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.icon, required this.title, required this.subtitle});

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 30),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(subtitle),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
