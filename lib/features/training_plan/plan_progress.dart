enum PlanCourseStatus {
  passed('已通过'),
  studying('修读中'),
  missing('未修读缺口');

  const PlanCourseStatus(this.label);
  final String label;

  static PlanCourseStatus of(Map row) {
    final status = '${row['修读情况'] ?? ''}'.trim();
    final grade = '${row['课程成绩'] ?? ''}'.trim();
    final score = double.tryParse(grade);
    if (status.contains('修读中') ||
        status.contains('正修') ||
        status.contains('在修')) {
      return studying;
    }
    if (status.contains('未修') ||
        status.contains('未通过') ||
        grade.contains('不及格') ||
        grade.contains('不合格') ||
        grade.contains('未通过') ||
        (score != null && score < 60)) {
      return missing;
    }
    if (status.contains('已修') ||
        status.contains('通过') ||
        (score != null && score >= 60)) {
      return passed;
    }
    return missing;
  }
}

enum PlanCreditCategory {
  required('必修'),
  majorElective('专选'),
  generalElective('公选');

  const PlanCreditCategory(this.label);
  final String label;

  static PlanCreditCategory? of(String text) {
    if (text.contains('必修')) return required;
    if (RegExp('专选|专业选修|专业限选').hasMatch(text)) return majorElective;
    if (RegExp('公选|公共选修|通选|通识').hasMatch(text)) return generalElective;
    return null;
  }
}

typedef PlanCredits = ({double completed, double? required});

double? _credits(Object? value) {
  final number = double.tryParse('$value');
  return number == null || !number.isFinite || number < 0 ? null : number;
}

PlanCredits summaryCredits(Map? row) =>
    (completed: _credits(row?['已修学分']) ?? 0, required: _credits(row?['应修学分']));

PlanCredits creditsFor(
  PlanCreditCategory category,
  Map<String, dynamic> payload,
) {
  final summary = (payload['学分汇总'] as List? ?? [])
      .whereType<Map>()
      .where(
        (row) => PlanCreditCategory.of('${row['通选课类别'] ?? ''}') == category,
      )
      .toList();
  if (summary.isNotEmpty) {
    final credits = summary.map(summaryCredits).toList();
    return (
      completed: credits.fold(0.0, (sum, row) => sum + row.completed),
      required: credits.any((row) => row.required == null)
          ? null
          : credits.fold<double>(0.0, (sum, row) => sum + row.required!),
    );
  }
  final total = payload['学分合计'];
  if (category == PlanCreditCategory.generalElective && total is Map) {
    return summaryCredits(total);
  }
  var completed = 0.0;
  for (final row in (payload['课程明细'] as List? ?? []).whereType<Map>()) {
    if (PlanCreditCategory.of('${row['课程性质'] ?? ''}') == category &&
        PlanCourseStatus.of(row) == PlanCourseStatus.passed) {
      completed += _credits(row['学分']) ?? 0;
    }
  }
  return (completed: completed, required: null);
}
