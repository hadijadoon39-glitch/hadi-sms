import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/demo/demo_mode.dart';
import '../../../../core/network/supabase_client.dart';
import '../../../../core/widgets/main_wrapper.dart';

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
  final studentId = int.parse(parts[1]);

  final c = SupabaseConfig.client;

  final sid = await ref.watch(schoolIdProvider.future);

  if (sid == null) {
    throw Exception('School not linked.');
  }

  final students = DemoMode.enabled
      ? DemoStore.rows('students')
      : List<Map<String, dynamic>>.from(
          await c.from('students').select('*').eq('school_id', sid),
        );

  final st = students.firstWhere(
        (x) => (x['id'] as num?)?.toInt() == studentId,
    orElse: () => <String, dynamic>{},
  );

  if (st.isEmpty) {
    throw Exception('Student not found.');
  }

  final exams = DemoMode.enabled
      ? DemoStore.rows('exams')
      : List<Map<String, dynamic>>.from(
          await c
              .from('exams')
              .select('*')
              .eq('school_id', sid)
              .eq('id', examId),
        );

  final exam = exams.isEmpty ? <String, dynamic>{} : exams.first;

  final results = DemoMode.enabled
      ? DemoStore.rows('exam_results')
      : List<Map<String, dynamic>>.from(
          await c
              .from('exam_results')
              .select('*')
              .eq('school_id', sid)
              .eq('exam_id', examId),
        );

  final examSubjects = DemoMode.enabled
      ? const <Map<String, dynamic>>[]
      : List<Map<String, dynamic>>.from(
          await c
              .from('exam_subjects')
              .select('*')
              .eq('school_id', sid)
              .eq('exam_id', examId),
        );

  final subjectRows = DemoMode.enabled
      ? DemoStore.rows('subjects')
      : List<Map<String, dynamic>>.from(
          await c.from('subjects').select('*').eq('school_id', sid),
        );

  double obtained(Map<String, dynamic> r) {
    return (r['obtained_marks'] as num?)?.toDouble() ?? 0.0;
  }

  double studentTotal(int id) {
    return results
        .where(
          (r) => (r['student_id'] as num?)?.toInt() == id,
    )
        .fold<double>(
      0.0,
          (a, r) => a + obtained(r),
    );
  }

  final mine = results
      .where(
        (r) => (r['student_id'] as num?)?.toInt() == studentId,
  )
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
      .map(
        (s) => studentTotal(
      (s['id'] as num).toInt(),
    ),
  )
      .where((x) => x > 0)
      .toList()
    ..sort(
          (a, b) => b.compareTo(a),
    );

  final double total = examSubjects.fold<double>(
    0.0,
        (a, s) =>
    a + ((s['total_marks'] as num?)?.toDouble() ?? 0.0),
  );

  final double got = mine.fold<double>(
    0.0,
        (a, r) => a + obtained(r),
  );

  final double pct =
  total > 0.0 ? (got / total * 100.0) : 0.0;

  String grade(double p) {
    if (p >= 90) return 'A+';
    if (p >= 80) return 'A';
    if (p >= 70) return 'B';
    if (p >= 60) return 'C';
    if (p >= 50) return 'D';
    return 'F';
  }

  final rows = mine.map((r) {
    final es = examSubjects.firstWhere(
          (x) =>
      (x['id'] as num?)?.toInt() ==
          (r['exam_subject_id'] as num?)?.toInt(),
      orElse: () => <String, dynamic>{},
    );

    final sj = subjectRows.firstWhere(
          (x) =>
      (x['id'] as num?)?.toInt() ==
          (es['subject_id'] as num?)?.toInt(),
      orElse: () => <String, dynamic>{},
    );

    final double tm =
        (es['total_marks'] as num?)?.toDouble() ?? 0.0;

    final double op = obtained(r);

    return <String, dynamic>{
      'subject': sj['name'] ?? 'Subject',
      'obtained': op,
      'total': tm,
      'grade': r['grade'] ??
          grade(
            tm > 0.0 ? (op / tm * 100.0) : 0.0,
          ),
      'remarks': r['remarks'] ?? '',
    };
  }).toList();

  return {
    'student': st,
    'exam': exam,
    'rows': rows,
    'obtained': got,
    'total': total,
    'percentage': pct,
    'grade': grade(pct),
    'position': got > 0.0 ? scores.indexOf(got) + 1 : 0,
    'className': className,
    'section': section,
  };
});

class ResultCardScreen extends ConsumerStatefulWidget {
  const ResultCardScreen({super.key});

  @override
  ConsumerState<ResultCardScreen> createState() =>
      _ResultCardScreenState();
}

class _ResultCardScreenState
    extends ConsumerState<ResultCardScreen> {
  int? examId;
  int? studentId;

  @override
  Widget build(BuildContext context) {
    final exams = ref.watch(resultCardExamsProvider);
    final students = ref.watch(resultCardStudentsProvider);

    return MainWrapper(
      child: exams.when(
        loading: () => const Center(
          child: CircularProgressIndicator(),
        ),
        error: (e, _) => Center(
          child: Text(e.toString()),
        ),
        data: (examList) => students.when(
          loading: () => const Center(
            child: CircularProgressIndicator(),
          ),
          error: (e, _) => Center(
            child: Text(e.toString()),
          ),
          data: (studentList) =>
              _body(context, examList, studentList),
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
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 5),
        const Text(
          'Generate, preview and print the final student result card.',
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
                    child: Text(
                      (e['title'] ?? 'Examination').toString(),
                    ),
                  ),
                )
                    .toList(),
                onChanged: (v) {
                  setState(() {
                    examId = v;
                    studentId = null;
                  });
                },
              ),
            ),
            SizedBox(
              width: 300,
              child: DropdownButtonFormField<int>(
                initialValue: studentId,
                decoration: const InputDecoration(
                  labelText: 'Student',
                  border: OutlineInputBorder(),
                ),
                items: students
                    .map(
                      (s) => DropdownMenuItem<int>(
                    value: (s['id'] as num).toInt(),
                    child: Text(
                      (s['full_name'] ?? 'Student').toString(),
                    ),
                  ),
                )
                    .toList(),
                onChanged: (v) {
                  setState(() {
                    studentId = v;
                  });
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        if (examId != null && studentId != null)
          ref
              .watch(
            resultCardDataProvider(
              '$examId:$studentId',
            ),
          )
              .when(
            loading: () => const Center(
              child: CircularProgressIndicator(),
            ),
            error: (e, _) => Text(e.toString()),
            data: (data) => _result(
              context,
              data,
            ),
          ),
      ],
    );
  }

  Widget _result(
      BuildContext context,
      Map<String, dynamic> data,
      ) {
    final st = data['student'] as Map<String, dynamic>;

    final rows = List<Map<String, dynamic>>.from(
      data['rows'],
    );

    final double percentage =
    (data['percentage'] as num).toDouble();

    final int position =
        (data['position'] as num?)?.toInt() ?? 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Column(
                children: [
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
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 30),
            Wrap(
              spacing: 28,
              runSpacing: 8,
              children: [
                Text(
                  'Student: ${st['full_name']}',
                ),
                Text(
                  'Admission: ${st['admission_number'] ?? '—'}',
                ),
                Text(
                  'Class: ${data['className']} ${data['section']}',
                ),
                Text(
                  'Position: ${position > 0 ? position : '—'}',
                ),
              ],
            ),
            const SizedBox(height: 18),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Table(
                border: TableBorder.all(
                  color: Colors.grey,
                ),
                defaultColumnWidth:
                const IntrinsicColumnWidth(),
                children: [
                  const TableRow(
                    children: [
                      Padding(
                        padding: EdgeInsets.all(8),
                        child: Text(
                          'Subject',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.all(8),
                        child: Text(
                          'Obtained',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.all(8),
                        child: Text(
                          'Total',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.all(8),
                        child: Text(
                          'Grade',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  ...rows.map(
                        (r) => TableRow(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            r['subject'].toString(),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            r['obtained'].toString(),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            r['total'].toString(),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            r['grade'].toString(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Total: ${data['obtained']} / ${data['total']}',
            ),
            Text(
              'Percentage: ${percentage.toStringAsFixed(2)}%',
            ),
            Text(
              'Overall Grade: ${data['grade']}',
            ),
            const SizedBox(height: 18),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: () => _print(data),
                icon: const Icon(
                  Icons.picture_as_pdf,
                ),
                label: const Text(
                  'Export / Print PDF',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _print(
      Map<String, dynamic> data,
      ) async {
    final doc = pw.Document();

    final st =
    data['student'] as Map<String, dynamic>;

    final rows =
    List<Map<String, dynamic>>.from(
      data['rows'],
    );

    final double percentage =
    (data['percentage'] as num).toDouble();

    final int position =
        (data['position'] as num?)?.toInt() ?? 0;

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) => pw.Column(
          crossAxisAlignment:
          pw.CrossAxisAlignment.start,
          children: [
            pw.Center(
              child: pw.Text(
                'RESULT CARD',
                style: pw.TextStyle(
                  fontSize: 24,
                  fontWeight:
                  pw.FontWeight.bold,
                ),
              ),
            ),
            pw.SizedBox(height: 10),
            pw.Center(
              child: pw.Text(
                '${data['exam']['title'] ?? 'Examination'}',
              ),
            ),
            pw.SizedBox(height: 15),
            pw.Text(
              'Student: ${st['full_name']}',
            ),
            pw.Text(
              'Admission: ${st['admission_number'] ?? '—'}',
            ),
            pw.Text(
              'Class: ${data['className']} ${data['section']}',
            ),
            pw.Text(
              'Position: ${position > 0 ? position : '—'}',
            ),
            pw.SizedBox(height: 15),
            pw.TableHelper.fromTextArray(
              headers: [
                'Subject',
                'Obtained',
                'Total',
                'Grade',
              ],
              data: rows
                  .map(
                    (r) => [
                  r['subject'].toString(),
                  r['obtained'].toString(),
                  r['total'].toString(),
                  r['grade'].toString(),
                ],
              )
                  .toList(),
            ),
            pw.SizedBox(height: 15),
            pw.Text(
              'Total: ${data['obtained']} / ${data['total']}',
            ),
            pw.Text(
              'Percentage: ${percentage.toStringAsFixed(2)}%',
            ),
            pw.Text(
              'Overall Grade: ${data['grade']}',
            ),
          ],
        ),
      ),
    );

    final bytes =
    Uint8List.fromList(await doc.save());

    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
    );
  }
}