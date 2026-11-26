import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../../core/demo/demo_mode.dart';
import '../../../../core/network/supabase_client.dart';
import '../../../../core/widgets/main_wrapper.dart';
import '../../default_subjects.dart';
import 'result_card_screen.dart';

double _n(dynamic v) => (v as num?)?.toDouble() ?? 0.0;

final classEntryClassesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  if (DemoMode.enabled) return DemoStore.rows('classes');

  final c = SupabaseConfig.client;
  final sid = await ref.watch(schoolIdProvider.future);
  if (sid == null) return [];

  return List<Map<String, dynamic>>.from(
    await c
        .from('classes')
        .select('id,name,section_name')
        .eq('school_id', sid)
        .order('name'),
  );
});

final classEntryDataProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, key) async {
  final parts = key.split(':');
  if (parts.length != 2) {
    throw Exception('Invalid class result selection.');
  }
  final examId = int.parse(parts[0]);
  final classId = int.parse(parts[1]);

  final c = SupabaseConfig.client;
  final sid = await ref.watch(schoolIdProvider.future);
  if (sid == null && !DemoMode.enabled) {
    throw Exception('School not linked.');
  }

  final classes = DemoMode.enabled
      ? DemoStore.rows('classes')
      : List<Map<String, dynamic>>.from(
          await c.from('classes').select('*').eq('school_id', sid!),
        );
  final classRow = classes.firstWhere(
    (x) => x['id']?.toString() == classId.toString(),
    orElse: () => <String, dynamic>{},
  );
  if (classRow.isEmpty) throw Exception('Class not found.');

  final className = (classRow['name'] ?? '').toString();
  final section = (classRow['section_name'] ?? '').toString();

  final students = (DemoMode.enabled
          ? DemoStore.rows('students')
          : List<Map<String, dynamic>>.from(
              await c
                  .from('students')
                  .select(
                      'id,full_name,admission_number,class_name,section_name')
                  .eq('school_id', sid!)
                  .eq('is_active', true)
                  .order('full_name'),
            ))
      .where(
        (s) =>
            (s['class_name'] ?? '').toString() == className &&
            (section.isEmpty ||
                (s['section_name'] ?? '').toString() == section),
      )
      .toList();

  var examSubjects =
      await ensureExamSubjects(examId: examId, schoolId: sid);

  // Prefer subjects assigned to this class when class_id is used.
  final forClass = examSubjects
      .where((x) => x['class_id']?.toString() == classId.toString())
      .toList();
  if (forClass.isNotEmpty) examSubjects = forClass;

  final subjectRows = DemoMode.enabled
      ? DemoStore.rows('subjects')
      : List<Map<String, dynamic>>.from(
          await c.from('subjects').select('*').eq('school_id', sid!),
        );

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

  final subjects = examSubjects.map((es) {
    final sj = subjectRows.firstWhere(
      (x) => x['id']?.toString() == es['subject_id']?.toString(),
      orElse: () => <String, dynamic>{},
    );
    return <String, dynamic>{
      'examSubjectId': es['id'],
      'subjectId': es['subject_id'],
      'name': (sj['name'] ?? sj['subject_name'] ?? 'Subject').toString(),
      'totalMarks': _n(es['total_marks']),
      'passingMarks': _n(es['passing_marks']),
    };
  }).toList();

  final orderedSubjects = subjects.asMap().entries.toList()
    ..sort((a, b) {
      final o = defaultSubjectOrder(a.value['name'].toString())
          .compareTo(defaultSubjectOrder(b.value['name'].toString()));
      return o != 0 ? o : a.key.compareTo(b.key);
    });

  return {
    'schoolId': sid,
    'classRow': classRow,
    'students': students,
    'subjects': orderedSubjects.map((e) => e.value).toList(),
    'results': results,
  };
});

class ClassResultEntryScreen extends ConsumerStatefulWidget {
  const ClassResultEntryScreen({super.key});

  @override
  ConsumerState<ClassResultEntryScreen> createState() =>
      _ClassResultEntryScreenState();
}

class _ClassResultEntryScreenState
    extends ConsumerState<ClassResultEntryScreen> {
  int? examId;
  int? classId;
  bool saving = false;
  bool printing = false;

  final Map<String, TextEditingController> cells = {};
  String? _gridKey;

  @override
  void dispose() {
    for (final c in cells.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _resetCells() {
    for (final c in cells.values) {
      c.dispose();
    }
    cells.clear();
    _gridKey = null;
  }

  void _snack(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  void _syncCells(Map<String, dynamic> data) {
    final key = '$examId:$classId';
    if (_gridKey == key) return;
    _resetCells();
    _gridKey = key;

    final students = List<Map<String, dynamic>>.from(data['students']);
    final subjects = List<Map<String, dynamic>>.from(data['subjects']);
    final results = List<Map<String, dynamic>>.from(data['results']);

    for (final s in students) {
      for (final sub in subjects) {
        final existing = results.firstWhere(
          (r) =>
              r['student_id']?.toString() == s['id']?.toString() &&
              r['exam_subject_id']?.toString() ==
                  sub['examSubjectId']?.toString(),
          orElse: () => <String, dynamic>{},
        );
        cells['${s['id']}:${sub['examSubjectId']}'] = TextEditingController(
          text: existing.isEmpty
              ? ''
              : fmtMarks(_n(existing['obtained_marks'])),
        );
      }
    }
  }

  double _studentTotal(Map<String, dynamic> student,
      List<Map<String, dynamic>> subjects) {
    var sum = 0.0;
    for (final sub in subjects) {
      sum += double.tryParse(
              cells['${student['id']}:${sub['examSubjectId']}']?.text ?? '') ??
          0;
    }
    return sum;
  }

  Future<void> _saveAll(Map<String, dynamic> data) async {
    final students = List<Map<String, dynamic>>.from(data['students']);
    final subjects = List<Map<String, dynamic>>.from(data['subjects']);
    final results = List<Map<String, dynamic>>.from(data['results']);

    final entries = <Map<String, dynamic>>[];
    for (final s in students) {
      for (final sub in subjects) {
        final text =
            cells['${s['id']}:${sub['examSubjectId']}']?.text.trim() ?? '';
        if (text.isEmpty) continue;
        final ob = double.tryParse(text);
        final tm = _n(sub['totalMarks']);
        if (ob == null || ob < 0 || (tm > 0 && ob > tm)) {
          return _snack(
              '${s['full_name']} — ${sub['name']}: enter marks between 0 and ${fmtMarks(tm)}.');
        }
        final existing = results.firstWhere(
          (r) =>
              r['student_id']?.toString() == s['id']?.toString() &&
              r['exam_subject_id']?.toString() ==
                  sub['examSubjectId']?.toString(),
          orElse: () => <String, dynamic>{},
        );
        entries.add({
          'student': s,
          'subject': sub,
          'obtained': ob,
          'existingId': existing['id'],
        });
      }
    }

    if (entries.isEmpty) {
      return _snack('Enter at least one mark to save.');
    }

    setState(() => saving = true);
    try {
      if (DemoMode.enabled) {
        _saveDemo(entries);
      } else {
        await _saveLive(data, entries);
      }
      for (final s in students) {
        ref.invalidate(resultCardDataProvider('$examId:${s['id']}'));
      }
      ref.invalidate(classEntryDataProvider('$examId:$classId'));
      _snack('Saved ${entries.length} mark entries.');
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Map<String, dynamic> _values(double ob, double tm) {
    final pct = tm > 0 ? ob / tm * 100 : 0.0;
    return {
      'obtained_marks': ob,
      'total_marks': tm,
      'grade': tm > 0 ? gradeFor(pct) : null,
      'percentage': double.parse(pct.toStringAsFixed(2)),
    };
  }

  void _saveDemo(List<Map<String, dynamic>> entries) {
    for (final e in entries) {
      final ob = e['obtained'] as double;
      final tm = _n(e['subject']['totalMarks']);
      final values = _values(ob, tm);
      if (e['existingId'] != null) {
        DemoStore.update('exam_results', e['existingId'] as Object, values);
      } else {
        DemoStore.insert('exam_results', {
          'school_id': DemoMode.schoolId,
          'student_id': e['student']['id'],
          'exam_id': examId,
          'exam_subject_id': e['subject']['examSubjectId'],
          ...values,
        });
      }
    }
  }

  Future<void> _saveLive(
      Map<String, dynamic> data, List<Map<String, dynamic>> entries) async {
    final c = SupabaseConfig.client;
    final sid = data['schoolId'];
    if (sid == null) throw Exception('School not linked.');

    for (final e in entries) {
      final ob = e['obtained'] as double;
      final tm = _n(e['subject']['totalMarks']);
      final values = _values(ob, tm);
      if (e['existingId'] != null) {
        await c
            .from('exam_results')
            .update(values)
            .eq('id', e['existingId'])
            .eq('school_id', sid);
      } else {
        await c.from('exam_results').insert({
          'school_id': sid,
          'student_id': e['student']['id'],
          'exam_id': examId,
          'exam_subject_id': e['subject']['examSubjectId'],
          ...values,
        });
      }
    }
  }

  Future<void> _printAll(Map<String, dynamic> data) async {
    final students = List<Map<String, dynamic>>.from(data['students']);
    final results = List<Map<String, dynamic>>.from(data['results']);
    final withResults = students
        .where((s) => results
            .any((r) => r['student_id']?.toString() == s['id']?.toString()))
        .toList();

    if (withResults.isEmpty) {
      return _snack('No results to print yet. Save marks first.');
    }

    setState(() => printing = true);
    try {
      final doc = pw.Document();
      for (final s in withResults) {
        final key = '$examId:${s['id']}';
        final sub =
            ref.listenManual(resultCardDataProvider(key), (_, __) {});
        try {
          final card = await ref.read(resultCardDataProvider(key).future);
          doc.addPage(
            pw.Page(
              pageFormat: PdfPageFormat.a4,
              build: (_) => buildResultCardPdf(card),
            ),
          );
        } finally {
          sub.close();
        }
      }
      final bytes = Uint8List.fromList(await doc.save());
      await Printing.layoutPdf(onLayout: (_) async => bytes);
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final exams = ref.watch(resultCardExamsProvider);
    final classes = ref.watch(classEntryClassesProvider);

    return MainWrapper(
      child: exams.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(e.toString())),
        data: (examList) => classes.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text(e.toString())),
          data: (classList) => _body(context, examList, classList),
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    List<Map<String, dynamic>> exams,
    List<Map<String, dynamic>> classes,
  ) {
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        const Text(
          'Class Result Entry',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 5),
        const Text(
          'Enter marks for the whole class in one place, then print every student\'s result card.',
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
                onChanged: (v) => setState(() {
                  _resetCells();
                  examId = v;
                }),
              ),
            ),
            SizedBox(
              width: 300,
              child: DropdownButtonFormField<int>(
                initialValue: classId,
                decoration: const InputDecoration(
                  labelText: 'Class / Section',
                  border: OutlineInputBorder(),
                ),
                items: classes
                    .map(
                      (c) => DropdownMenuItem<int>(
                        value: (c['id'] as num).toInt(),
                        child: Text(
                            '${c['name']} ${c['section_name'] ?? ''}'.trim()),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() {
                  _resetCells();
                  classId = v;
                }),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        if (examId != null && classId != null)
          ref.watch(classEntryDataProvider('$examId:$classId')).when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (e, _) => Text(e.toString()),
                data: (data) => _grid(context, data),
              )
        else
          const Padding(
            padding: EdgeInsets.all(40),
            child: Center(
              child: Text('Select examination and class to start entry.'),
            ),
          ),
      ],
    );
  }

  Widget _grid(BuildContext context, Map<String, dynamic> data) {
    final students = List<Map<String, dynamic>>.from(data['students']);
    final subjects = List<Map<String, dynamic>>.from(data['subjects']);

    if (subjects.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(
          child: Text(
            'No subjects found for this exam. Add exam subjects from Examinations first.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (students.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: Text('No students found in this class.')),
      );
    }

    _syncCells(data);
    final maxTotal = subjects.fold<double>(0, (a, s) => a + _n(s['totalMarks']));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 24,
              runSpacing: 10,
              children: [
                Text('Students: ${students.length}'),
                Text('Subjects: ${subjects.length}'),
                Text('Total Marks: ${fmtMarks(maxTotal)}'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: [
                const DataColumn(label: Text('#')),
                const DataColumn(label: Text('Student')),
                ...subjects.map(
                  (sub) => DataColumn(
                    label: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(sub['name'].toString()),
                        Text(
                          '/ ${fmtMarks(_n(sub['totalMarks']))}',
                          style: TextStyle(
                            fontSize: 11,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const DataColumn(label: Text('Total')),
                const DataColumn(label: Text('%')),
              ],
              rows: students.asMap().entries.map((entry) {
                final i = entry.key + 1;
                final s = entry.value;
                final total = _studentTotal(s, subjects);
                final pct = maxTotal > 0 ? total / maxTotal * 100 : 0.0;
                return DataRow(
                  cells: [
                    DataCell(Text('$i')),
                    DataCell(
                      Text(
                        (s['full_name'] ?? 'Student').toString(),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    ...subjects.map(
                      (sub) => DataCell(
                        SizedBox(
                          width: 80,
                          child: TextField(
                            controller:
                                cells['${s['id']}:${sub['examSubjectId']}'],
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            textInputAction: TextInputAction.next,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9.]'))
                            ],
                            decoration: InputDecoration(
                              hintText:
                                  '0-${fmtMarks(_n(sub['totalMarks']))}',
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ),
                    ),
                    DataCell(
                      Text(
                        fmtMarks(total),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    DataCell(Text('${pct.toStringAsFixed(1)}%')),
                  ],
                );
              }).toList(),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 10,
          runSpacing: 10,
          children: [
            OutlinedButton.icon(
              onPressed:
                  (saving || printing) ? null : () => _printAll(data),
              icon: printing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.print),
              label: const Text('Print All Cards'),
            ),
            FilledButton.icon(
              onPressed: (saving || printing) ? null : () => _saveAll(data),
              icon: saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save),
              label: const Text('Save All'),
            ),
          ],
        ),
      ],
    );
  }
}
