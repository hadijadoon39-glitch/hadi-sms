import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/demo/demo_mode.dart';
import '../../../../core/network/supabase_client.dart';
import '../../../../core/widgets/main_wrapper.dart';

/// Read-only detail view for one student: attendance, homework, fees and
/// the latest exam result — all computed live from the existing tables.
class StudentDetailScreen extends StatefulWidget {
  final Map<String, dynamic> student;

  const StudentDetailScreen({super.key, required this.student});

  @override
  State<StudentDetailScreen> createState() => _StudentDetailScreenState();
}

class _StudentDetailScreenState extends State<StudentDetailScreen> {
  final SupabaseClient _client = SupabaseConfig.client;

  bool _loading = true;

  int _present = 0, _absent = 0, _late = 0, _leave = 0;
  List<Map<String, dynamic>> _recentAttendance = [];

  int _hwAssigned = 0, _hwDone = 0;

  double _feeTotal = 0, _feePaid = 0;
  List<Map<String, dynamic>> _fees = [];

  String? _examTitle;
  List<Map<String, dynamic>> _resultRows = [];
  double _resultPct = 0;

  String get _studentId => widget.student['id'].toString();

  double? get _attPct {
    final total = _present + _absent + _late + _leave;
    return total == 0 ? null : (_present + _late) / total * 100;
  }

  double? get _hwPct => _hwAssigned == 0 ? null : _hwDone / _hwAssigned * 100;

  double? get _feePct => _feeTotal == 0 ? null : _feePaid / _feeTotal * 100;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await _loadAttendance();
      await _loadHomework();
      await _loadFees();
      await _loadResults();
    } catch (e) {
      debugPrint('Student detail load error: $e');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadAttendance() async {
    final rows = DemoMode.enabled
        ? DemoStore.rows('attendance')
            .where((r) => r['student_id'].toString() == _studentId)
            .toList()
        : List<Map<String, dynamic>>.from(await _client
            .from('attendance')
            .select('attendance_date, status')
            .eq('student_id', widget.student['id'])
            .order('attendance_date', ascending: false));
    rows.sort((a, b) => (b['attendance_date']?.toString() ?? '')
        .compareTo(a['attendance_date']?.toString() ?? ''));
    _present = _absent = _late = _leave = 0;
    for (final r in rows) {
      switch (r['status']?.toString().toLowerCase()) {
        case 'present':
          _present++;
        case 'absent':
          _absent++;
        case 'late':
          _late++;
        case 'leave':
          _leave++;
      }
    }
    _recentAttendance = rows.take(10).toList();
  }

  Future<void> _loadHomework() async {
    final sClass =
        widget.student['class_name']?.toString().trim().toLowerCase() ?? '';
    final sSection =
        widget.student['section_name']?.toString().trim().toLowerCase() ?? '';
    final assignments = DemoMode.enabled
        ? DemoStore.rows('assignments')
            .where((a) => a['work_type']?.toString() == 'homework')
            .toList()
        : List<Map<String, dynamic>>.from(await _client
            .from('assignments')
            .select('id, assigned_class, assigned_section')
            .eq('work_type', 'homework'));
    final assigned = assignments.where((a) {
      final aClass = a['assigned_class']?.toString().trim().toLowerCase() ?? '';
      final aSection =
          a['assigned_section']?.toString().trim().toLowerCase() ?? '';
      return aClass == sClass && (aSection.isEmpty || aSection == sSection);
    }).toList();
    _hwAssigned = assigned.length;
    _hwDone = 0;
    if (assigned.isEmpty) return;
    try {
      final completions = DemoMode.enabled
          ? DemoStore.rows('homework_completions')
              .where((c) => c['student_id'].toString() == _studentId)
              .toList()
          : List<Map<String, dynamic>>.from(await _client
              .from('homework_completions')
              .select('assignment_id, status')
              .eq('student_id', widget.student['id']));
      final assignedIds = assigned.map((a) => a['id'].toString()).toSet();
      _hwDone = completions
          .where((c) =>
              c['status']?.toString().toLowerCase() == 'done' &&
              assignedIds.contains(c['assignment_id'].toString()))
          .length;
    } catch (e) {
      // Table may not exist until migration 017 is applied.
      debugPrint('homework_completions read: $e');
    }
  }

  Future<void> _loadFees() async {
    final rows = DemoMode.enabled
        ? DemoStore.rows('student_fees')
            .where((r) => r['student_id'].toString() == _studentId)
            .toList()
        : List<Map<String, dynamic>>.from(await _client
            .from('student_fees')
            .select('amount, status, fee_month, due_date')
            .eq('student_id', widget.student['id'])
            .order('fee_month', ascending: false));
    _fees = rows;
    _feeTotal = 0;
    _feePaid = 0;
    for (final r in rows) {
      final amount = (r['amount'] as num?)?.toDouble() ?? 0;
      _feeTotal += amount;
      if (r['status']?.toString().toLowerCase() == 'paid') _feePaid += amount;
    }
  }

  Future<void> _loadResults() async {
    final results = DemoMode.enabled
        ? DemoStore.rows('exam_results')
            .where((r) => r['student_id'].toString() == _studentId)
            .toList()
        : List<Map<String, dynamic>>.from(await _client
            .from('exam_results')
            .select('exam_id, exam_subject_id, obtained_marks, total_marks, grade')
            .eq('student_id', widget.student['id']));
    if (results.isEmpty) return;

    final exams = DemoMode.enabled
        ? DemoStore.rows('exams')
        : List<Map<String, dynamic>>.from(await _client
            .from('exams')
            .select('id, title, exam_date'));
    final examById = {for (final e in exams) e['id'].toString(): e};

    // Latest exam = newest exam_date among the student's results.
    String? latestExamId;
    var latestDate = '';
    for (final r in results) {
      final examId = r['exam_id'].toString();
      final date = examById[examId]?['exam_date']?.toString() ?? '';
      if (date.compareTo(latestDate) >= 0) {
        latestDate = date;
        latestExamId = examId;
      }
    }
    if (latestExamId == null) return;
    _examTitle = examById[latestExamId]?['title']?.toString() ?? 'Latest Exam';

    final examSubjects = DemoMode.enabled
        ? DemoStore.rows('exam_subjects')
        : List<Map<String, dynamic>>.from(await _client
            .from('exam_subjects')
            .select('id, subject_id, total_marks'));
    final subjects = DemoMode.enabled
        ? DemoStore.rows('subjects')
        : List<Map<String, dynamic>>.from(
            await _client.from('subjects').select('id, name'));
    final subjectName = {
      for (final s in subjects) s['id'].toString(): s['name']?.toString() ?? ''
    };
    final examSubject = {
      for (final es in examSubjects) es['id'].toString(): es
    };

    final rows = results
        .where((r) => r['exam_id'].toString() == latestExamId)
        .map((r) {
      final es = examSubject[r['exam_subject_id'].toString()];
      return {
        'subject': subjectName[es?['subject_id'].toString()] ?? 'Subject',
        'obtained': (r['obtained_marks'] as num?)?.toDouble() ?? 0,
        'total': (r['total_marks'] as num?)?.toDouble() ??
            (es?['total_marks'] as num?)?.toDouble() ??
            0,
        'grade': r['grade']?.toString() ?? '',
      };
    }).toList();
    rows.sort((a, b) =>
        (a['subject'] as String).compareTo(b['subject'] as String));
    _resultRows = rows;
    final obtained =
        rows.fold<double>(0, (sum, r) => sum + (r['obtained'] as double));
    final total = rows.fold<double>(0, (sum, r) => sum + (r['total'] as double));
    _resultPct = total == 0 ? 0 : obtained / total * 100;
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final s = widget.student;
    final name = s['full_name']?.toString().trim() ?? 'Student';
    final cls = s['class_name']?.toString().trim() ?? '';
    final sec = s['section_name']?.toString().trim() ?? '';
    final roll = s['roll_number']?.toString().trim() ?? '';
    final admission = s['admission_number']?.toString().trim() ?? '';

    return MainWrapper(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.arrow_back_rounded),
                  tooltip: 'Back',
                ),
                const Text(
                  'Student Detail',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    children: [
                      Card(
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 30,
                                backgroundColor: Theme.of(context)
                                    .colorScheme
                                    .primaryContainer,
                                child: Text(
                                  name.isEmpty
                                      ? '?'
                                      : name.substring(0, 1).toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w900,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onPrimaryContainer,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(name,
                                        style: const TextStyle(
                                            fontSize: 19,
                                            fontWeight: FontWeight.w900)),
                                    const SizedBox(height: 4),
                                    Text(
                                      [
                                        if (cls.isNotEmpty)
                                          sec.isEmpty ? cls : '$cls $sec',
                                        if (roll.isNotEmpty) 'Roll: $roll',
                                        if (admission.isNotEmpty)
                                          'Admission: $admission',
                                      ].join(' · '),
                                      style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          _statCard('Attendance', _attPct, AppColors.success,
                              Icons.fact_check_rounded),
                          const SizedBox(width: 10),
                          _statCard('Homework', _hwPct, AppColors.info,
                              Icons.menu_book_rounded),
                          const SizedBox(width: 10),
                          _statCard('Fees Paid', _feePct, AppColors.primary,
                              Icons.payments_rounded),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _sectionTitle('Attendance Summary'),
                      _card(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _badge('Present', _present, AppColors.success),
                                _badge('Absent', _absent, AppColors.error),
                                _badge('Late', _late, AppColors.warning),
                                _badge('Leave', _leave, AppColors.info),
                              ],
                            ),
                            if (_recentAttendance.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              const Divider(height: 1),
                              const SizedBox(height: 8),
                              for (final r in _recentAttendance)
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 3),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          r['attendance_date']?.toString() ??
                                              '',
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      ),
                                      _statusChip(
                                          r['status']?.toString() ?? ''),
                                    ],
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      _sectionTitle('Fees'),
                      _card(
                        child: _fees.isEmpty
                            ? const Text('No fee records yet.')
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      _feeFigure('Total', _feeTotal,
                                          Theme.of(context).colorScheme.onSurface),
                                      _feeFigure('Paid', _feePaid,
                                          AppColors.success),
                                      _feeFigure('Pending', _feeTotal - _feePaid,
                                          AppColors.error),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  const Divider(height: 1),
                                  const SizedBox(height: 8),
                                  for (final f in _fees)
                                    Padding(
                                      padding:
                                          const EdgeInsets.symmetric(vertical: 3),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              f['fee_month']?.toString() ?? '',
                                              style:
                                                  const TextStyle(fontSize: 13),
                                            ),
                                          ),
                                          Text(
                                            'Rs ${(f['amount'] as num?)?.toStringAsFixed(0) ?? '0'}',
                                            style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700),
                                          ),
                                          const SizedBox(width: 10),
                                          _statusChip(
                                              f['status']?.toString() ?? ''),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                      ),
                      const SizedBox(height: 20),
                      _sectionTitle('Latest Result'),
                      _card(
                        child: _resultRows.isEmpty
                            ? const Text('No results yet.')
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _examTitle ?? '',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                      Text(
                                        '${_resultPct.round()}%',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  const Divider(height: 1),
                                  const SizedBox(height: 6),
                                  for (final r in _resultRows)
                                    Padding(
                                      padding:
                                          const EdgeInsets.symmetric(vertical: 3),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              r['subject'] as String,
                                              style:
                                                  const TextStyle(fontSize: 13),
                                            ),
                                          ),
                                          Text(
                                            '${(r['obtained'] as double).toStringAsFixed(0)}/${(r['total'] as double).toStringAsFixed(0)}',
                                            style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700),
                                          ),
                                          const SizedBox(width: 10),
                                          SizedBox(
                                            width: 36,
                                            child: Text(
                                              r['grade'] as String,
                                              textAlign: TextAlign.end,
                                              style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w800,
                                                  color: AppColors.primary),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
    );
  }

  Widget _card({required Widget child}) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(padding: const EdgeInsets.all(14), child: child),
    );
  }

  Widget _statCard(String label, double? pct, Color color, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.16)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 19),
            const SizedBox(height: 6),
            Text(
              pct == null ? '—' : '${pct.round()}%',
              style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w900, color: color),
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge(String label, int value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.16)),
      ),
      child: Text(
        '$label $value',
        style:
            TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _feeFigure(String label, double value, Color color) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Rs ${value.toStringAsFixed(0)}',
            style: TextStyle(
                fontSize: 15, fontWeight: FontWeight.w900, color: color),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusChip(String status) {
    final s = status.trim().toLowerCase();
    final color = switch (s) {
      'present' || 'paid' || 'done' => AppColors.success,
      'absent' || 'pending' || 'not_done' => AppColors.error,
      'late' => AppColors.warning,
      _ => AppColors.info,
    };
    final label = s.isEmpty ? '-' : '${s[0].toUpperCase()}${s.substring(1)}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style:
            TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800),
      ),
    );
  }
}
