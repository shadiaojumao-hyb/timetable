import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/classroom_data.dart';
import 'package:my_app/classroom_page.dart';
import 'package:my_app/grade_service.dart';
import 'package:my_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _response = [
  List.generate(5, (_) => {'kssj': '08:00', 'jssj': '09:50'}),
  1,
  7,
  ['一', ...classroomDays],
  [
    [
      'J1-107室',
      '<iconpark-icon name="jieyong"></iconpark-icon>',
      '<iconpark-icon name="shangke"></iconpark-icon>',
      null,
      '<iconpark-icon name="kaoshi"></iconpark-icon>',
      '<iconpark-icon name="suoding"></iconpark-icon>',
      'room-id',
      '(88/44)',
      '多媒体教室',
    ],
    ['J14-103室', null],
    ['J14-104室', null],
    ['J11-107室', null],
    ['Js1-ICT-306室', null],
  ],
];

final _sample = ClassroomWeek.fromResponse(_response);

class _ClassroomService extends GradeService {
  final weeks = <int>[];

  @override
  bool get hasSession => true;

  @override
  Future<ClassroomWeek> fetchClassrooms({required int week}) async {
    weeks.add(week);
    return _sample;
  }
}

void main() {
  test('labels nearby weekdays by date across the teaching-week boundary', () {
    final today = DateTime(2026, 11, 22, 23, 30);
    String label(int week, int day) =>
        ClassroomWeek.weekdayLabel(week: week, weekday: day, today: today);
    expect(label(12, DateTime.friday), '星期五（前天）');
    expect(label(12, DateTime.saturday), '星期六（昨天）');
    expect(label(12, DateTime.sunday), '星期日（今天）');
    expect(label(13, DateTime.monday), '星期一（明天）');
    expect(label(13, DateTime.tuesday), '星期二（后天）');
    expect(label(12, DateTime.monday), '星期一');
    expect(label(13, DateTime.wednesday), '星期三');
  });
  test(
    'queries each teaching week separately with the supplied filters',
    () async {
      final dio = Dio();
      final weeks = <String?>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(request.uri.path, '/jsxsd/kbxx/jsjy_query2');
            final params = request.uri.queryParameters;
            expect(params['xnxqh'], '2026-2027-1');
            expect(params['kbjcmsid'], '16FD8C2BE55E15F9E0630100007FF6B5');
            expect(params['selectXq'], '1,2,3,4,5,6,7');
            expect(params['selectJc'], '0102,0304,0506,0708,0910');
            expect(params['bjfh'], 'PQ==');
            weeks.add(params['selectZc']);
            handler.resolve(
              Response<String>(
                requestOptions: request,
                statusCode: 200,
                data: jsonEncode(_response),
              ),
            );
          },
        ),
      );
      final service = GradeService(dio: dio);
      await service.fetchClassrooms(week: 11);
      final result = await service.fetchClassrooms(week: 12);
      expect(weeks, ['11', '12']);
      expect(result.matching('J1-107'), hasLength(1));
    },
  );

  testWidgets('opens the fourth tab at phone width with empty results', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final tabs = ['课程表', '考试信息', '完成计划', '教室情况'].map(find.text);
    final positions = tabs.map((tab) => tester.getCenter(tab).dx).toList();
    expect(positions, orderedEquals([...positions]..sort()));
    await tester.tap(find.text('教室情况'));
    await tester.pumpAndSettle();

    expect(find.byType(ClassroomPage), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('当前节次'), findsNothing);
    expect(find.text('下一大节'), findsNothing);
    expect(find.byTooltip('搜索教室'), findsOneWidget);
    expect(find.byType(ListView), findsNothing);
    expect(tester.takeException(), isNull);
  });
  test(
    'parses occupancy, distinguishes missing cells and matches exact buildings',
    () {
      expect(_sample.rooms.map((room) => room.name), [
        'J1-107室',
        'J14-103室',
        'J14-104室',
        'Js1-ICT-306室',
      ]);
      final room = _sample.matching(' j1 ').single;
      expect(_sample.matching('j1-107').single, same(room));
      expect(_sample.matching('JS1-ICT-306').single.building, 'JS1');
      expect(room.statuses.take(6), [
        ClassroomStatus.borrowed,
        ClassroomStatus.classInProgress,
        ClassroomStatus.available,
        ClassroomStatus.exam,
        ClassroomStatus.locked,
        ClassroomStatus.unknown,
      ]);
      expect(ClassroomWeek.currentWeek(DateTime(2026, 11, 22)), 12);
    },
  );

  testWidgets(
    'prompts for a selection, clears the table and shows the next selection',
    (tester) async {
      final service = _ClassroomService();
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final page = MaterialApp(
        home: Scaffold(body: ClassroomPage(service: service)),
      );
      await tester.pumpWidget(page);
      final emptyPrompt = find.text('请通过上方下拉选项查询教室空闲情况');
      expect(service.weeks, isEmpty);
      expect(emptyPrompt, findsOneWidget);
      expect(find.text('J1-107室'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      final today = ClassroomWeek.campusNow;
      final todayLabel = find.text(
        '今天 ${today.month}月${today.day}日 · 第 ${ClassroomWeek.currentWeek(today)} 周 · ${classroomDays[today.weekday - 1]}',
      );
      expect(todayLabel, findsOneWidget);
      expect(tester.widget<Text>(todayLabel).maxLines, 1);
      expect(
        tester.getRect(todayLabel).right,
        lessThan(tester.getRect(find.text('重置')).left),
      );

      await tester.tap(find.byType(DropdownButton<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('J1').last);
      await tester.pumpAndSettle();
      expect(emptyPrompt, findsNothing);
      expect(find.text('J1-107室'), findsOneWidget);
      expect(find.text('J14-103室'), findsNothing);
      final tables = find.byType(Table);
      expect(tables, findsNWidgets(2));
      for (final table in tester.widgetList<Table>(tables)) {
        final decoration = table.children.single.decoration! as BoxDecoration;
        expect(decoration.borderRadius, isNull);
      }
      final clearButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, '清空'),
      );
      expect(
        clearButton.style?.backgroundColor?.resolve({}),
        const Color(0xff812f38),
      );
      final header = tables.first;
      final labels = find.descendant(of: header, matching: find.byType(Text));
      expect(tester.widgetList<Text>(labels).map((label) => label.data), [
        '一',
        '二',
        '三',
        '四',
        '五',
      ]);
      expect(find.text('08:00–09:50'), findsNothing);
      expect(
        find.descendant(of: header, matching: find.textContaining('大节')),
        findsNothing,
      );
      expect(tester.getRect(header).right, lessThanOrEqualTo(320));
      expect(tester.getRect(tables.last).right, lessThanOrEqualTo(320));
      expect(
        find.ancestor(
          of: tables.last,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                axisDirectionToAxis(widget.axisDirection) == Axis.horizontal,
          ),
        ),
        findsNothing,
      );

      await tester.tap(find.byTooltip('清空查询条件'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DropdownButton<String>>(
              find.byType(DropdownButton<String>).first,
            )
            .value,
        isNull,
      );
      expect(find.text('J1-107室'), findsNothing);
      expect(tables, findsNothing);
      expect(emptyPrompt, findsOneWidget);

      await tester.tap(find.byType(DropdownButton<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('J14').last);
      await tester.pumpAndSettle();
      expect(emptyPrompt, findsNothing);
      expect(find.text('J14-103室'), findsWidgets);
      expect(find.text('J1-107室'), findsNothing);
      expect(tables, findsNWidgets(3));
      expect(service.weeks, hasLength(1));

      await tester.tap(find.byType(DropdownButton<String>).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('J14-103室').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('1 间教室'), findsOneWidget);
      expect(tables, findsNWidgets(2));

      await tester.tap(find.byType(DropdownButton<int>).first);
      await tester.pumpAndSettle();
      final initialWeek = service.weeks.single;
      final nextWeek = initialWeek == 1 ? 2 : initialWeek - 1;
      await tester.tap(find.text('第 $nextWeek 周').last);
      await tester.pumpAndSettle();
      expect(service.weeks.last, nextWeek);
      expect(todayLabel, findsOneWidget);

      final dayPicker = find.byType(DropdownButton<int>).last;
      await tester.tap(dayPicker);
      await tester.pumpAndSettle();
      final anotherDay = today.weekday == DateTime.tuesday
          ? DateTime.monday
          : DateTime.tuesday;
      final anotherDayLabel = ClassroomWeek.weekdayLabel(
        week: nextWeek,
        weekday: anotherDay,
        today: today,
      );
      await tester.tap(find.text(anotherDayLabel).last);
      await tester.pumpAndSettle();
      expect(tester.widget<DropdownButton<int>>(dayPicker).value, anotherDay);

      await tester.tap(find.text('重置'));
      await tester.pumpAndSettle();
      expect(service.weeks.last, initialWeek);
      expect(
        tester.widget<DropdownButton<int>>(dayPicker).value,
        today.weekday,
      );
      expect(tables, findsNWidgets(2));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(page);
      expect(find.text('J14-103室'), findsNothing);
    },
  );
}
