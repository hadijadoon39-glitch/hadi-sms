import '../../core/demo/demo_mode.dart';
import '../../core/network/supabase_client.dart';

/// The five compulsory subjects every exam/result card starts with.
const defaultSubjectNames = [
  'Urdu',
  'English',
  'Math',
  'Science',
  'Social Studies',
];

const defaultTotalMarks = 100.0;
const defaultPassingMarks = 40.0;

/// Display order for a subject name; unknown subjects keep their place after.
int defaultSubjectOrder(String name) {
  final i = defaultSubjectNames
      .indexWhere((n) => n.toLowerCase() == name.trim().toLowerCase());
  return i < 0 ? defaultSubjectNames.length : i;
}

int _demoNextId(String table) {
  var max = 0;
  for (final r in DemoStore.rows(table)) {
    final id = (r['id'] as num?)?.toInt() ?? 0;
    if (id > max) max = id;
  }
  return max + 1;
}

/// Returns the exam's exam_subjects rows, creating the five compulsory
/// subjects first when the exam has none. Existing subjects are untouched.
Future<List<Map<String, dynamic>>> ensureExamSubjects({
  required int examId,
  required Object? schoolId,
}) async {
  if (DemoMode.enabled) {
    final existing = DemoStore.rows('exam_subjects')
        .where((x) => x['exam_id']?.toString() == examId.toString())
        .toList();
    if (existing.isNotEmpty) return existing;

    for (final name in defaultSubjectNames) {
      var subject = DemoStore.rows('subjects').firstWhere(
        (x) => (x['name'] ?? '').toString().toLowerCase() == name.toLowerCase(),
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
      DemoStore.insert('exam_subjects', {
        'id': _demoNextId('exam_subjects'),
        'school_id': DemoMode.schoolId,
        'exam_id': examId,
        'subject_id': subject['id'],
        'total_marks': defaultTotalMarks,
        'passing_marks': defaultPassingMarks,
      });
    }
    return DemoStore.rows('exam_subjects')
        .where((x) => x['exam_id']?.toString() == examId.toString())
        .toList();
  }

  final c = SupabaseConfig.client;
  final existing = List<Map<String, dynamic>>.from(
    await c
        .from('exam_subjects')
        .select('*')
        .eq('school_id', schoolId!)
        .eq('exam_id', examId),
  );
  if (existing.isNotEmpty) return existing;

  final subjects = List<Map<String, dynamic>>.from(
    await c.from('subjects').select('*').eq('school_id', schoolId),
  );
  final created = <Map<String, dynamic>>[];
  for (final name in defaultSubjectNames) {
    var subject = subjects.firstWhere(
      (x) =>
          (x['name'] ?? x['subject_name'] ?? '').toString().toLowerCase() ==
          name.toLowerCase(),
      orElse: () => <String, dynamic>{},
    );
    if (subject.isEmpty) {
      var code = name.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
      if (code.isEmpty) code = 'SUB';
      if (code.length > 10) code = code.substring(0, 10);
      var unique = code;
      var n = 1;
      while (subjects.any(
          (x) => (x['code'] ?? x['subject_code'] ?? '').toString() == unique)) {
        unique = '$code${n++}';
      }
      subject = Map<String, dynamic>.from(
        await c
            .from('subjects')
            .insert({
              'school_id': schoolId,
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
    created.add(Map<String, dynamic>.from(
      await c
          .from('exam_subjects')
          .insert({
            'school_id': schoolId,
            'exam_id': examId,
            'subject_id': subject['id'],
            'total_marks': defaultTotalMarks,
            'passing_marks': defaultPassingMarks,
          })
          .select('*')
          .single(),
    ));
  }
  return created;
}
