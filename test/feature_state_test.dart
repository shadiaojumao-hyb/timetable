import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/classroom_data.dart';
import 'package:my_app/features/classroom/classroom_filters.dart';
import 'package:my_app/features/exam/exam_presentation.dart';
import 'package:my_app/features/training_plan/plan_progress.dart';

void main() {
  test('classifies dated exams in Beijing and handles overnight ranges', () {
    final exam = ExamEvent({'kssj': '2026-12-05 23:00-01:00', 'zwh': '18'});
    expect(exam.seat, '18');
    expect(exam.scheduleLabel(DateTime.utc(2026, 12, 5)), '这周六 23:00–次日 01:00');
    expect(exam.stageAt(DateTime.utc(2026, 12, 4, 14)), ExamStage.pending);
    expect(exam.stageAt(DateTime.utc(2026, 12, 5, 15)), ExamStage.soon);
    expect(exam.stageAt(DateTime.utc(2026, 12, 5, 17)), ExamStage.ended);
    expect(
      ExamEvent({'kssj': '待定'}).stageAt(DateTime.utc(2026)),
      ExamStage.pending,
    );
  });

  test('describes exam weeks relative to Monday in Beijing', () {
    ExamEvent event(String time) => ExamEvent({'kssj': time});
    final sundayInBeijing = DateTime.utc(2026, 12, 6, 15, 59);
    final mondayInBeijing = DateTime.utc(2026, 12, 6, 16);
    final first = event('2026-12-07 08:30-10:30');
    expect(first.scheduleLabel(sundayInBeijing), '下周一 08:30–10:30');
    expect(first.scheduleLabel(mondayInBeijing), '这周一 08:30–10:30');
    expect(
      event('2026-12-18 14:00').scheduleLabel(sundayInBeijing),
      '下下周五 14:00',
    );
    expect(
      event('2026-12-21 09:00').scheduleLabel(sundayInBeijing),
      '3周后 · 周一 09:00',
    );
  });

  test(
    'finds the current period and excludes unknown rooms from availability',
    () {
      const periods = [
        (name: '一', time: '08:00–09:50'),
        (name: '二', time: '10:00–11:50'),
        (name: '三', time: '19:00–20:50'),
      ];
      final time = DateTime(2026, 12, 5, 9);
      expect(currentClassroomPeriod(periods, time), 0);
      expect(currentClassroomPeriod(periods, DateTime(2026, 12, 5, 10)), 1);
      expect(
        currentClassroomPeriod(periods, DateTime(2026, 12, 5, 18)),
        isNull,
      );
      expect(
        roomAvailability(const [
          ClassroomRoom('A', 'J1', [ClassroomStatus.available]),
          ClassroomRoom('B', 'J1', [ClassroomStatus.borrowed]),
          ClassroomRoom('C', 'J1', [ClassroomStatus.unknown]),
        ], 0),
        (free: 1, known: 2),
      );
    },
  );

  test(
    'plan status and credits distinguish reported requirements from gaps',
    () {
      const passed = {'课程性质': '必修课', '修读情况': '已修读', '课程成绩': '85', '学分': '3'};
      const failed = {'课程性质': '必修课', '修读情况': '已修读', '课程成绩': '52', '学分': '2'};
      expect(PlanCourseStatus.of(passed), PlanCourseStatus.passed);
      expect(PlanCourseStatus.of(failed), PlanCourseStatus.missing);
      expect(
        PlanCourseStatus.of({'修读情况': '正在修读', '课程成绩': '0'}),
        PlanCourseStatus.studying,
      );
      final plan = {
        '课程明细': [passed, failed],
        '学分合计': {'已修学分': '8.5', '应修学分': '10'},
      };
      expect(creditsFor(PlanCreditCategory.required, plan), (
        completed: 3.0,
        required: null,
      ));
      expect(creditsFor(PlanCreditCategory.generalElective, plan), (
        completed: 8.5,
        required: 10.0,
      ));
    },
  );
}
