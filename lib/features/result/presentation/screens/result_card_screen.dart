import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/demo/demo_mode.dart';
import '../../../../core/network/supabase_client.dart';
import '../../../../core/widgets/main_wrapper.dart';
import '../../default_subjects.dart';

String gradeFor(double p) {
  if (p >= 90) return 'A+';
  if (p >= 80) return 'A';
  if (p >= 70) return 'B';
  if (p >= 60) return 'C';
  if (p >= 50) return 'D';
  return 'F';
}

String fmtMarks(num v) {
  final d = v.toDouble();
  return d == d.roundToDouble() ? d.toInt().toString() : d.toStringAsFixed(1);
}

double _num(dynamic v) => (v as num?)?.toDouble() ?? 0.0;

pw.Widget buildResultCardPdf(Map<String, dynamic> data) {
  final rows = List<Map<String, dynamic>>.from(data['rows']);
  final double percentage = _num(data['percentage']);
  final session = data['session'].toString();
  final teacherRemarks = data['teacherRemarks'].toString();
  final principalRemarks = data['principalRemarks'].toString();

  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      if (data['schoolName'].toString().isNotEmpty)
        pw.Center(
          child: pw.Text(
            data['schoolName'].toString(),
            style: pw.TextStyle(
              fontSize: 18,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
      pw.SizedBox(height: 6),
      pw.Center(
        child: pw.Text(
          'RESULT CARD',
          style: pw.TextStyle(
            fontSize: 24,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
      ),
      pw.SizedBox(height: 10),
      pw.Center(
        child: pw.Text('${data['exam']['title'] ?? 'Examination'}'),
      ),
      if (session.isNotEmpty)
        pw.Center(child: pw.Text('Session: $session')),
      pw.SizedBox(height: 15),
      pw.Text('Student: ${data['studentName']}'),
      pw.Text('Roll No: ${data['rollNumber']}'),
      pw.Text('Admission: ${data['admissionNumber']}'),
      pw.Text('Class: ${data['className']} ${data['section']}'),
      pw.Text('Position: ${data['position']}'),
      pw.Text(
        'Attendance: ${data['attendancePresent']} / ${data['attendanceTotal']} days',
      ),
      pw.SizedBox(height: 15),
      pw.TableHelper.fromTextArray(
        headers: ['Subject', 'Obtained', 'Total', 'Grade'],
        data: rows
            .map(
              (r) => [
                r['subject'].toString(),
                fmtMarks(_num(r['obtained'])),
                fmtMarks(_num(r['total'])),
                r['grade'].toString(),
              ],
            )
            .toList(),
      ),
      pw.SizedBox(height: 15),
      pw.Text(
        'Total: ${fmtMarks(_num(data['obtained']))} / ${fmtMarks(_num(data['total']))}',
      ),
      pw.Text('Percentage: ${percentage.toStringAsFixed(2)}%'),
      pw.Text('Overall Grade: ${data['grade']}'),
      if (teacherRemarks.isNotEmpty) ...[
        pw.SizedBox(height: 10),
        pw.Text('Teacher Remarks: $teacherRemarks'),
      ],
      if (principalRemarks.isNotEmpty) ...[
        pw.SizedBox(height: 6),
        pw.Text('Principal Remarks: $principalRemarks'),
      ],
      pw.SizedBox(height: 40),
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Column(
            children: [
              pw.Container(width: 160, height: 1, color: PdfColors.black),
              pw.SizedBox(height: 4),
              pw.Text('Class Teacher'),
            ],
          ),
          pw.Column(
            children: [
              pw.Container(width: 160, height: 1, color: PdfColors.black),
              pw.SizedBox(height: 4),
              pw.Text('Principal'),
            ],
          ),
        ],
      ),
    ],
  );
}

final resultCardExamsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  if (DemoMode.enabled) return DemoStore.rows('exams');

  final c = SupabaseConfig.client;

  final sid = await ref.watch(schoolIdProvider.future);

  if (sid == null) return [];

  return List<Map<String, dynamic>>.from(
    await c
        .from('exams')
        .select('*')
        .eq('school_id', sid)
        .order('exam_date', ascending: false),
  );
});

final resultCardStudentsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  if (DemoMode.enabled) return DemoStore.rows('students');

  final c = SupabaseConfig.client;

  final sid = await ref.watch(schoolIdProvider.future);

  if (sid == null) return [];

  return List<Map<String, dynamic>>.from(
    await c
        .from('students')
        .select(
          'id,full_name,admission_number,class_name,section_name',
        )
        .eq('school_id', sid)
        .eq('is_active', true)
        .order('full_name'),
  );
});

final resultCardDataProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, key) async {
  final parts = key.split(':');

  if (parts.length != 2) {
    throw Exception('Invalid result card selection.');
  }

  final examId = int.parse(parts[0]);
  final studentId = parts[1];

  final c = SupabaseConfig.client;

  final sid = await ref.watch(schoolIdProvider.future);

  if (sid == null && !DemoMode.enabled) {
    throw Exception('School not linked.');
  }

  final students = DemoMode.enabled
      ? DemoStore.rows('students')
      : List<Map<String, dynamic>>.from(
          await c.from('students').select('*').eq('school_id', sid!),
        );

  final st = students.firstWhere(
    (x) => x['id']?.toString() == studentId,
    orElse: () => <String, dynamic>{},
  );

  if (st.isEmpty) {
    throw Exception('Student not found.');
  }

  final exams = DemoMode.enabled
      ? DemoStore.rows('exams')
          .where((x) => x['id']?.toString() == examId.toString())
          .toList()
      : List<Map<String, dynamic>>.from(
          await c
              .from('exams')
              .select('*')
              .eq('school_id', sid!)
              .eq('id', examId),
        );

  final exam = exams.isEmpty ? <String, dynamic>{} : exams.first;

  final results = DemoMode.enabled
      ? DemoStore.rows('exam_results')
          .where((x) => x['exam_id']?.toString() == examId.toString())
          .toList()
      : List<Map<String, dynamic>>.from(
          await c
              .from('exam_results')
              .select('*')
              .eq('school_id', sid!)
              .eq('exam_id', examId),
        );

  final examSubjects = DemoMode.enabled
      ? DemoStore.rows('exam_subjects')
          .where((x) => x['exam_id']?.toString() == examId.toString())
          .toList()
      : List<Map<String, dynamic>>.from(
          await c
              .from('exam_subjects')
              .select('*')
              .eq('school_id', sid!)
              .eq('exam_id', examId),
        );

  final subjectRows = DemoMode.enabled
      ? DemoStore.rows('subjects')
      : List<Map<String, dynamic>>.from(
          await c.from('subjects').select('*').eq('school_id', sid!),
        );

  double studentTotal(String id) {
    return results
        .where((r) => r['student_id']?.toString() == id)
        .fold<double>(0.0, (a, r) => a + _num(r['obtained_marks']));
  }

  final mine = results
      .where((r) => r['student_id']?.toString() == studentId)
      .toList();

  final className = (st['class_name'] ?? '').toString();
  final section = (st['section_name'] ?? '').toString();

  final classmates = students
      .where(
        (s) =>
            (s['class_name'] ?? '').toString() == className &&
            (s['section_name'] ?? '').toString() == section,
      )
      .toList();

  final scores = classmates
      .map((s) => studentTotal(s['id']?.toString() ?? ''))
      .where((x) => x > 0)
      .toList()
    ..sort((a, b) => b.compareTo(a));

  var rows = mine.map((r) {
    final es = examSubjects.firstWhere(
      (x) => x['id']?.toString() == r['exam_subject_id']?.toString(),
      orElse: () => <String, dynamic>{},
    );

    final sj = subjectRows.firstWhere(
      (x) => x['id']?.toString() == es['subject_id']?.toString(),
      orElse: () => <String, dynamic>{},
    );

    final double resultTotal = _num(r['total_marks']);
    final double tm =
        resultTotal > 0 ? resultTotal : _num(es['total_marks']);

    final double op = _num(r['obtained_marks']);

    return <String, dynamic>{
      'resultId': r['id']?.toString(),
      'examSubjectId': r['exam_subject_id']?.toString(),
      'subjectId': es['subject_id']?.toString(),
      'subject': (sj['name'] ?? sj['subject_name'] ?? 'Subject').toString(),
      'obtained': op,
      'total': tm,
      'grade': r['grade'] ?? gradeFor(tm > 0.0 ? (op / tm * 100.0) : 0.0),
      'remarks': r['remarks'] ?? '',
    };
  }).toList();

  // Fresh card with no results yet: show the exam's subjects, or the five
  // compulsory defaults when the exam has no subjects either.
  if (rows.isEmpty) {
    rows = examSubjects.isNotEmpty
        ? examSubjects.map((es) {
            final sj = subjectRows.firstWhere(
              (x) => x['id']?.toString() == es['subject_id']?.toString(),
              orElse: () => <String, dynamic>{},
            );
            final tm = _num(es['total_marks']);
            return <String, dynamic>{
              'resultId': null,
              'examSubjectId': es['id']?.toString(),
              'subjectId': es['subject_id']?.toString(),
              'subject':
                  (sj['name'] ?? sj['subject_name'] ?? 'Subject').toString(),
              'obtained': 0.0,
              'total': tm > 0 ? tm : defaultTotalMarks,
              'grade': '—',
              'remarks': '',
            };
          }).toList()
        : defaultSubjectNames
            .map((name) => <String, dynamic>{
                  'resultId': null,
                  'examSubjectId': null,
                  'subjectId': null,
                  'subject': name,
                  'obtained': 0.0,
                  'total': defaultTotalMarks,
                  'grade': '—',
                  'remarks': '',
                })
            .toList();
  }

  final orderedRows = rows.asMap().entries.toList()
    ..sort((a, b) {
      final o = defaultSubjectOrder(a.value['subject'].toString())
          .compareTo(defaultSubjectOrder(b.value['subject'].toString()));
      return o != 0 ? o : a.key.compareTo(b.key);
    });
  rows = orderedRows.map((e) => e.value).toList();

  final double total =
      rows.fold<double>(0.0, (a, r) => a + _num(r['total']));

  final double got =
      rows.fold<double>(0.0, (a, r) => a + _num(r['obtained']));

  final double pct = total > 0.0 ? (got / total * 100.0) : 0.0;

  final int computedPosition = got > 0.0 ? scores.indexOf(got) + 1 : 0;

  // Defaults for card fields, then saved card edits (result_cards) on top.
  String schoolName = DemoMode.schoolName;
  String session = '';
  int attPresent = 0;
  int attTotal = 0;

  if (DemoMode.enabled) {
    final sessions = DemoStore.rows('academic_sessions')
        .where((x) => x['is_current'] == true)
        .toList();
    if (sessions.isNotEmpty) session = (sessions.first['name'] ?? '').toString();

    final att = DemoStore.rows('attendance')
        .where((x) => x['student_id']?.toString() == studentId)
        .toList();
    attTotal = att.length;
    attPresent = att
        .where((x) => x['status'] == 'present' || x['status'] == 'late')
        .length;
  } else {
    try {
      final school = await c
          .from('schools')
          .select('school_name')
          .eq('id', sid!)
          .maybeSingle();
      schoolName = (school?['school_name'] ?? '').toString();
    } catch (_) {}

    try {
      final s = await c
          .from('academic_sessions')
          .select('name')
          .eq('school_id', sid!)
          .eq('is_current', true)
          .maybeSingle();
      session = (s?['name'] ?? '').toString();
    } catch (_) {}

    try {
      final att = List<Map<String, dynamic>>.from(
        await c
            .from('attendance')
            .select('status')
            .eq('school_id', sid!)
            .eq('student_id', studentId),
      );
      attTotal = att.length;
      attPresent = att
          .where((x) => x['status'] == 'present' || x['status'] == 'late')
          .length;
    } catch (_) {}
  }

  Map<String, dynamic> card = {};
  if (DemoMode.enabled) {
    card = DemoStore.rows('result_cards').firstWhere(
      (x) =>
          x['exam_id']?.toString() == examId.toString() &&
          x['student_id']?.toString() == studentId,
      orElse: () => <String, dynamic>{},
    );
  } else {
    try {
      final row = await c
          .from('result_cards')
          .select('*')
          .eq('school_id', sid!)
          .eq('exam_id', examId)
          .eq('student_id', studentId)
          .maybeSingle();
      if (row != null) card = Map<String, dynamic>.from(row);
    } catch (_) {}
    if (card.isEmpty) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('result_card_${examId}_$studentId');
      if (raw != null) {
        card = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      }
    }
  }

  String pick(String key, String fallback) {
    final v = card[key]?.toString().trim() ?? '';
    return v.isEmpty ? fallback : v;
  }

  final positionOverride = card['position']?.toString().trim();

  return {
    'student': st,
    'exam': exam,
    'schoolId': sid,
    'schoolName': pick('school_name', schoolName),
    'studentName': pick('student_name', (st['full_name'] ?? '').toString()),
    'className': pick('class_name', className),
    'section': pick('section_name', section),
    'rollNumber': pick(
      'roll_number',
      (st['roll_number'] ?? st['admission_number'] ?? '').toString(),
    ),
    'admissionNumber': (st['admission_number'] ?? '').toString(),
    'session': pick('session', session),
    'rows': rows,
    'obtained': got,
    'total': total,
    'percentage': pct,
    'grade': gradeFor(pct),
    'computedPosition': computedPosition,
    'positionOverride': (positionOverride == null || positionOverride.isEmpty)
        ? null
        : positionOverride,
    'position': (positionOverride != null && positionOverride.isNotEmpty)
        ? positionOverride
        : (computedPosition > 0 ? '$computedPosition' : '—'),
    'attendancePresent':
        (card['attendance_present'] as num?)?.toInt() ?? attPresent,
    'attendanceTotal': (card['attendance_total'] as num?)?.toInt() ?? attTotal,
    'teacherRemarks': (card['teacher_remarks'] ?? '').toString(),
    'principalRemarks': (card['principal_remarks'] ?? '').toString(),
  };
});

class _SubjectRow {
  String? resultId;
  String? examSubjectId;
  String? subjectId;
  final name = TextEditingController();
  final obtained = TextEditingController();
  final total = TextEditingController();

  void dispose() {
    name.dispose();
    obtained.dispose();
    total.dispose();
  }
}

class ResultCardScreen extends ConsumerStatefulWidget {
  const ResultCardScreen({super.key});

  @override
  ConsumerState<ResultCardScreen> createState() => _ResultCardScreenState();
}

class _ResultCardScreenState extends ConsumerState<ResultCardScreen> {
  int? examId;
  String? studentId;

  bool editing = false;
  bool saving = false;

  final schoolNameC = TextEditingController();
  final studentNameC = TextEditingController();
  final classC = TextEditingController();
  final sectionC = TextEditingController();
  final rollC = TextEditingController();
  final sessionC = TextEditingController();
  final attPresentC = TextEditingController();
  final attTotalC = TextEditingController();
  final positionC = TextEditingController();
  final teacherRemarksC = TextEditingController();
  final principalRemarksC = TextEditingController();

  final List<_SubjectRow> editRows = [];
  final List<String> removedResultIds = [];

  @override
  void dispose() {
    schoolNameC.dispose();
    studentNameC.dispose();
    classC.dispose();
    sectionC.dispose();
    rollC.dispose();
    sessionC.dispose();
    attPresentC.dispose();
    attTotalC.dispose();
    positionC.dispose();
    teacherRemarksC.dispose();
    principalRemarksC.dispose();
    for (final r in editRows) {
      r.dispose();
    }
    super.dispose();
  }

  void _exitEdit() {
    for (final r in editRows) {
      r.dispose();
    }
    editRows.clear();
    removedResultIds.clear();
    editing = false;
  }

  void _startEdit(Map<String, dynamic> data) {
    _exitEdit();
    schoolNameC.text = data['schoolName'].toString();
    studentNameC.text = data['studentName'].toString();
    classC.text = data['className'].toString();
    sectionC.text = data['section'].toString();
    rollC.text = data['rollNumber'].toString();
    sessionC.text = data['session'].toString();
    attPresentC.text = '${data['attendancePresent']}';
    attTotalC.text = '${data['attendanceTotal']}';
    positionC.text = (data['positionOverride'] ?? '').toString();
    teacherRemarksC.text = data['teacherRemarks'].toString();
    principalRemarksC.text = data['principalRemarks'].toString();

    for (final r in List<Map<String, dynamic>>.from(data['rows'])) {
      final row = _SubjectRow()
        ..resultId = r['resultId']?.toString()
        ..examSubjectId = r['examSubjectId']?.toString()
        ..subjectId = r['subjectId']?.toString();
      row.name.text = r['subject'].toString();
      row.obtained.text = fmtMarks(_num(r['obtained']));
      row.total.text = fmtMarks(_num(r['total']));
      editRows.add(row);
    }
    setState(() => editing = true);
  }

  double get _editObtained =>
      editRows.fold(0.0, (a, r) => a + (double.tryParse(r.obtained.text) ?? 0));

  double get _editTotal =>
      editRows.fold(0.0, (a, r) => a + (double.tryParse(r.total.text) ?? 0));

  void _snack(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _save(Map<String, dynamic> data) async {
    for (final r in editRows) {
      final name = r.name.text.trim();
      final ob = double.tryParse(r.obtained.text.trim());
      final tm = double.tryParse(r.total.text.trim());
      if (name.isEmpty) return _snack('Subject name cannot be empty.');
      if (ob == null || tm == null || ob < 0 || tm < 0) {
        return _snack('$name: enter valid marks.');
      }
      if (tm > 0 && ob > tm) {
        return _snack('$name: obtained marks cannot be more than total.');
      }
    }
    final attP = int.tryParse(attPresentC.text.trim());
    final attT = int.tryParse(attTotalC.text.trim());
    if (attP == null || attT == null || attP < 0 || attT < 0 || attP > attT) {
      return _snack('Attendance: present days cannot be more than total days.');
    }

    final card = <String, dynamic>{
      'school_name': schoolNameC.text.trim(),
      'student_name': studentNameC.text.trim(),
      'class_name': classC.text.trim(),
      'section_name': sectionC.text.trim(),
      'roll_number': rollC.text.trim(),
      'session': sessionC.text.trim(),
      'attendance_present': attP,
      'attendance_total': attT,
      'position':
          positionC.text.trim().isEmpty ? null : positionC.text.trim(),
      'teacher_remarks': teacherRemarksC.text.trim(),
      'principal_remarks': principalRemarksC.text.trim(),
    };

    setState(() => saving = true);
    try {
      if (DemoMode.enabled) {
        _saveDemo(card);
      } else {
        await _saveLive(card, data);
      }
      ref.invalidate(resultCardDataProvider('$examId:$studentId'));
      if (mounted) {
        setState(_exitEdit);
        _snack('Result card saved.');
      }
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  int _demoNextId(String table) {
    var max = 0;
    for (final r in DemoStore.rows(table)) {
      final id = (r['id'] as num?)?.toInt() ?? 0;
      if (id > max) max = id;
    }
    return max + 1;
  }

  void _saveDemo(Map<String, dynamic> card) {
    for (final id in removedResultIds) {
      DemoStore.delete('exam_results', id);
    }

    for (final r in editRows) {
      final ob = double.parse(r.obtained.text.trim());
      final tm = double.parse(r.total.text.trim());
      final pct = tm > 0 ? ob / tm * 100 : 0.0;
      final values = <String, dynamic>{
        'obtained_marks': ob,
        'total_marks': tm,
        'grade': tm > 0 ? gradeFor(pct) : null,
        'percentage': double.parse(pct.toStringAsFixed(2)),
      };

      if (r.resultId != null) {
        DemoStore.update('exam_results', r.resultId!, values);
        continue;
      }

      final name = r.name.text.trim();
      var subject = DemoStore.rows('subjects').firstWhere(
        (x) =>
            (x['name'] ?? '').toString().toLowerCase() == name.toLowerCase(),
        orElse: () => <String, dynamic>{},
      );
      if (subject.isEmpty) {
        subject = {
          'id': _demoNextId('subjects'),
          'school_id': DemoMode.schoolId,
          'name': name,
          'code': name.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), ''),
        };
        DemoStore.insert('subjects', subject);
      }

      var examSubject = DemoStore.rows('exam_subjects').firstWhere(
        (x) =>
            x['exam_id']?.toString() == examId.toString() &&
            x['subject_id']?.toString() == subject['id'].toString(),
        orElse: () => <String, dynamic>{},
      );
      if (examSubject.isEmpty) {
        examSubject = {
          'id': _demoNextId('exam_subjects'),
          'school_id': DemoMode.schoolId,
          'exam_id': examId,
          'subject_id': subject['id'],
          'total_marks': tm,
          'passing_marks': 0,
        };
        DemoStore.insert('exam_subjects', examSubject);
      }

      DemoStore.insert('exam_results', {
        'id': _demoNextId('exam_results'),
        'school_id': DemoMode.schoolId,
        'student_id': int.tryParse(studentId ?? '') ?? studentId,
        'exam_id': examId,
        'exam_subject_id': examSubject['id'],
        ...values,
      });
    }

    final existing = DemoStore.rows('result_cards').firstWhere(
      (x) =>
          x['exam_id']?.toString() == examId.toString() &&
          x['student_id']?.toString() == studentId,
      orElse: () => <String, dynamic>{},
    );
    if (existing.isEmpty) {
      DemoStore.insert('result_cards', {
        'school_id': DemoMode.schoolId,
        'exam_id': examId,
        'student_id': int.tryParse(studentId ?? '') ?? studentId,
        ...card,
      });
    } else {
      DemoStore.update('result_cards', existing['id'], card);
    }
  }

  Future<void> _saveLive(
      Map<String, dynamic> card, Map<String, dynamic> data) async {
    final c = SupabaseConfig.client;
    final sid = data['schoolId'];
    if (sid == null) throw Exception('School not linked.');

    for (final id in removedResultIds) {
      await c.from('exam_results').delete().eq('id', id).eq('school_id', sid);
    }

    final subjects = List<Map<String, dynamic>>.from(
      await c.from('subjects').select('*').eq('school_id', sid),
    );
    final examSubjects = List<Map<String, dynamic>>.from(
      await c
          .from('exam_subjects')
          .select('*')
          .eq('school_id', sid)
          .eq('exam_id', examId!),
    );

    for (final r in editRows) {
      final ob = double.parse(r.obtained.text.trim());
      final tm = double.parse(r.total.text.trim());
      final pct = tm > 0 ? ob / tm * 100 : 0.0;
      final values = <String, dynamic>{
        'obtained_marks': ob,
        'total_marks': tm,
        'grade': tm > 0 ? gradeFor(pct) : null,
        'percentage': double.parse(pct.toStringAsFixed(2)),
      };

      if (r.resultId != null) {
        await c
            .from('exam_results')
            .update(values)
            .eq('id', r.resultId!)
            .eq('school_id', sid);
        continue;
      }

      final name = r.name.text.trim();
      var subject = subjects.firstWhere(
        (x) =>
            (x['name'] ?? x['subject_name'] ?? '')
                    .toString()
                    .toLowerCase() ==
                name.toLowerCase(),
        orElse: () => <String, dynamic>{},
      );
      if (subject.isEmpty) {
        var code = name.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
        if (code.isEmpty) code = 'SUB';
        if (code.length > 10) code = code.substring(0, 10);
        var unique = code;
        var n = 1;
        while (subjects.any((x) =>
            (x['code'] ?? x['subject_code'] ?? '').toString() == unique)) {
          unique = '$code${n++}';
        }
        subject = Map<String, dynamic>.from(
          await c
              .from('subjects')
              .insert({
                'school_id': sid,
                'name': name,
                'subject_name': name,
                'code': unique,
                'subject_code': unique,
              })
              .select('*')
              .single(),
        );
        subjects.add(subject);
      }

      var examSubject = examSubjects.firstWhere(
        (x) => x['subject_id']?.toString() == subject['id']?.toString(),
        orElse: () => <String, dynamic>{},
      );
      if (examSubject.isEmpty) {
        examSubject = Map<String, dynamic>.from(
          await c
              .from('exam_subjects')
              .insert({
                'school_id': sid,
                'exam_id': examId,
                'subject_id': subject['id'],
                'total_marks': tm,
                'passing_marks': 0,
              })
              .select('*')
              .single(),
        );
        examSubjects.add(examSubject);
      }

      await c.from('exam_results').insert({
        'school_id': sid,
        'student_id': studentId,
        'exam_id': examId,
        'exam_subject_id': examSubject['id'],
        ...values,
      });
    }

    try {
      await c.from('result_cards').upsert(
        {
          'school_id': sid,
          'exam_id': examId,
          'student_id': studentId,
          ...card,
        },
        onConflict: 'school_id,exam_id,student_id',
      );
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          'result_card_${examId}_$studentId', jsonEncode(card));
    }
  }

  @override
  Widget build(BuildContext context) {
    final exams = ref.watch(resultCardExamsProvider);
    final students = ref.watch(resultCardStudentsProvider);

    return MainWrapper(
      child: exams.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(e.toString())),
        data: (examList) => students.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text(e.toString())),
          data: (studentList) => _body(context, examList, studentList),
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    List<Map<String, dynamic>> exams,
    List<Map<String, dynamic>> students,
  ) {
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        const Text(
          'Result Card',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 5),
        const Text(
          'Generate, edit, preview and print the final student result card.',
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: 300,
              child: DropdownButtonFormField<int>(
                initialValue: examId,
                decoration: const InputDecoration(
                  labelText: 'Examination',
                  border: OutlineInputBorder(),
                ),
                items: exams
                    .map(
                      (e) => DropdownMenuItem<int>(
                        value: (e['id'] as num).toInt(),
                        child: Text((e['title'] ?? 'Examination').toString()),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  setState(() {
                    _exitEdit();
                    examId = v;
                    studentId = null;
                  });
                },
              ),
            ),
            SizedBox(
              width: 300,
              child: DropdownButtonFormField<String>(
                initialValue: studentId,
                decoration: const InputDecoration(
                  labelText: 'Student',
                  border: OutlineInputBorder(),
                ),
                items: students
                    .map(
                      (s) => DropdownMenuItem<String>(
                        value: s['id']?.toString() ?? '',
                        child: Text((s['full_name'] ?? 'Student').toString()),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  setState(() {
                    _exitEdit();
                    studentId = v;
                  });
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        if (examId != null && studentId != null)
          ref.watch(resultCardDataProvider('$examId:$studentId')).when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (e, _) => Text(e.toString()),
                data: (data) =>
                    editing ? _editForm(context, data) : _result(context, data),
              ),
      ],
    );
  }

  Widget _result(BuildContext context, Map<String, dynamic> data) {
    final rows = List<Map<String, dynamic>>.from(data['rows']);
    final double percentage = _num(data['percentage']);
    final session = data['session'].toString();
    final teacherRemarks = data['teacherRemarks'].toString();
    final principalRemarks = data['principalRemarks'].toString();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Column(
                children: [
                  if (data['schoolName'].toString().isNotEmpty)
                    Text(
                      data['schoolName'].toString(),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  const Text(
                    'RESULT CARD',
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w900,
                      color: AppColors.primary,
                    ),
                  ),
                  Text(
                    '${data['exam']['title'] ?? 'Examination'}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (session.isNotEmpty) Text('Session: $session'),
                ],
              ),
            ),
            const Divider(height: 30),
            Wrap(
              spacing: 28,
              runSpacing: 8,
              children: [
                Text('Student: ${data['studentName']}'),
                Text('Roll No: ${data['rollNumber']}'),
                Text('Admission: ${data['admissionNumber']}'),
                Text('Class: ${data['className']} ${data['section']}'),
                Text('Position: ${data['position']}'),
                Text(
                  'Attendance: ${data['attendancePresent']} / ${data['attendanceTotal']} days',
                ),
              ],
            ),
            const SizedBox(height: 18),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Table(
                border: TableBorder.all(color: Colors.grey),
                defaultColumnWidth: const IntrinsicColumnWidth(),
                children: [
                  const TableRow(
                    children: [
                      Padding(
                        padding: EdgeInsets.all(8),
                        child: Text('Subject',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      Padding(
                        padding: EdgeInsets.all(8),
                        child: Text('Obtained',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      Padding(
                        padding: EdgeInsets.all(8),
                        child: Text('Total',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      Padding(
                        padding: EdgeInsets.all(8),
                        child: Text('Grade',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  ...rows.map(
                    (r) => TableRow(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(r['subject'].toString()),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(fmtMarks(_num(r['obtained']))),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(fmtMarks(_num(r['total']))),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(r['grade'].toString()),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Total: ${fmtMarks(_num(data['obtained']))} / ${fmtMarks(_num(data['total']))}',
            ),
            Text('Percentage: ${percentage.toStringAsFixed(2)}%'),
            Text('Overall Grade: ${data['grade']}'),
            if (teacherRemarks.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Teacher Remarks: $teacherRemarks'),
            ],
            if (principalRemarks.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Principal Remarks: $principalRemarks'),
            ],
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _startEdit(data),
                  icon: const Icon(Icons.edit),
                  label: const Text('Edit Card'),
                ),
                FilledButton.icon(
                  onPressed: () => _print(data),
                  icon: const Icon(Icons.picture_as_pdf),
                  label: const Text('Export / Print PDF'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController c,
    String label, {
    double width = 300,
    bool number = false,
    int maxLines = 1,
    String? hint,
    ValueChanged<String>? onChanged,
  }) {
    return SizedBox(
      width: width,
      child: TextField(
        controller: c,
        maxLines: maxLines,
        keyboardType: number
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        inputFormatters: number
            ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))]
            : null,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          border: const OutlineInputBorder(),
        ),
        onChanged: onChanged,
      ),
    );
  }

  Widget _editForm(BuildContext context, Map<String, dynamic> data) {
    final obtained = _editObtained;
    final total = _editTotal;
    final pct = total > 0 ? obtained / total * 100 : 0.0;
    final computed = data['computedPosition'] as int;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Edit Result Card',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _field(schoolNameC, 'School Name'),
                _field(studentNameC, 'Student Name'),
                _field(classC, 'Class'),
                _field(sectionC, 'Section'),
                _field(rollC, 'Roll Number'),
                _field(sessionC, 'Session / Term'),
                _field(attPresentC, 'Attendance Present (days)',
                    number: true),
                _field(attTotalC, 'Attendance Total (days)', number: true),
                _field(
                  positionC,
                  'Position',
                  hint: computed > 0 ? 'Auto: $computed' : 'Auto',
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Text(
              'Subjects',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            for (int i = 0; i < editRows.length; i++) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: editRows[i].name,
                      decoration: const InputDecoration(
                        labelText: 'Subject',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 90,
                    child: TextField(
                      controller: editRows[i].obtained,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Obtained',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 90,
                    child: TextField(
                      controller: editRows[i].total,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Total',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 44,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Text(
                        _rowGrade(editRows[i]),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Remove subject',
                    onPressed: () {
                      setState(() {
                        final r = editRows.removeAt(i);
                        if (r.resultId != null) {
                          removedResultIds.add(r.resultId!);
                        }
                        r.dispose();
                      });
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            OutlinedButton.icon(
              onPressed: () => setState(() => editRows.add(_SubjectRow())),
              icon: const Icon(Icons.add),
              label: const Text('Add Subject'),
            ),
            const SizedBox(height: 16),
            Text(
              'Total: ${fmtMarks(obtained)} / ${fmtMarks(total)}   •   '
              'Percentage: ${pct.toStringAsFixed(2)}%   •   '
              'Grade: ${gradeFor(pct)}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            _field(teacherRemarksC, 'Teacher Remarks',
                width: double.infinity, maxLines: 2),
            const SizedBox(height: 12),
            _field(principalRemarksC, 'Principal Remarks',
                width: double.infinity, maxLines: 2),
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton(
                  onPressed: saving
                      ? null
                      : () => setState(_exitEdit),
                  child: const Text('Cancel'),
                ),
                FilledButton.icon(
                  onPressed: saving ? null : () => _save(data),
                  icon: saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save),
                  label: const Text('Save Card'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _rowGrade(_SubjectRow r) {
    final ob = double.tryParse(r.obtained.text) ?? 0;
    final tm = double.tryParse(r.total.text) ?? 0;
    return tm > 0 ? gradeFor(ob / tm * 100) : '—';
  }

  Future<void> _print(Map<String, dynamic> data) async {
    final doc = pw.Document();

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) => buildResultCardPdf(data),
      ),
    );

    final bytes = Uint8List.fromList(await doc.save());

    await Printing.layoutPdf(onLayout: (_) async => bytes);
  }
}
