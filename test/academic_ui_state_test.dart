import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/core/storage/local_cache.dart';
import 'package:my_app/core/theme/app_theme.dart';
import 'package:my_app/exam_page.dart';
import 'package:my_app/features/exam/exam_agenda.dart';
import 'package:my_app/grade_service.dart';
import 'package:my_app/training_plan_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _OfflineAcademic extends GradeService {
  var requests = 0;
  @override
  bool get hasSession => true;

  @override
  Future<Map<String, dynamic>> fetchGrades() async {
    requests++;
    throw const FormatException('离线');
  }

  @override
  Future<Map<String, dynamic>> fetchExams({String? term}) async {
    requests++;
    throw const FormatException('离线');
  }
}

void main() {
  testWidgets('ended exams are expanded by default and use a stronger gray', (
    tester,
  ) async {
    const past = [
      {'kc_mc': '较早结束的考试', 'kssj': '2020-01-01 08:00-10:00'},
      {'kc_mc': '后来结束的考试', 'kssj': '2020-01-02 08:00-10:00'},
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: campusTheme(Brightness.light),
        home: const Scaffold(body: ExamAgenda(rows: past)),
      ),
    );
    final older = find.text('较早结束的考试');
    final newer = find.text('后来结束的考试');
    expect(older, findsOneWidget);
    expect(newer, findsOneWidget);
    final card = tester.widget<Card>(
      find.ancestor(of: newer, matching: find.byType(Card)),
    );
    final colors = Theme.of(tester.element(newer)).colorScheme;
    expect(card.color, colors.surfaceContainerHighest);
    expect(
      card.color!.computeLuminance(),
      lessThan(colors.surfaceContainerLow.computeLuminance()),
    );

    final heading = find.text('已结束 · 2');
    await tester.tap(heading);
    await tester.pumpAndSettle();
    expect(older, findsNothing);
    expect(newer, findsNothing);
    await tester.tap(heading);
    await tester.pumpAndSettle();
    expect(older, findsOneWidget);
    expect(newer, findsOneWidget);
  });
  testWidgets(
    'upcoming exam cards use readable red and yellow in both themes',
    (tester) async {
      const exams = [
        {
          'kc_mc': '未来考试',
          'kssj': '2090-01-02 08:00-10:00',
          'js_mc': 'J14-334室',
        },
        {'kc_mc': '待定考试', 'kssj': '待定'},
      ];
      final fills = <Brightness, ({Color red, Color yellow})>{};
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          MaterialApp(
            theme: campusTheme(brightness),
            home: const Scaffold(body: ExamAgenda(rows: exams)),
          ),
        );
        await tester.pumpAndSettle();
        Color background(Finder label) => tester
            .widget<Card>(find.ancestor(of: label, matching: find.byType(Card)))
            .color!;
        final highlight = find.text('最近一场考试');
        final highlightCard = find.ancestor(
          of: highlight,
          matching: find.byType(Card),
        );
        for (final icon in [
          Icons.menu_book_outlined,
          Icons.schedule_outlined,
          Icons.location_on_outlined,
        ]) {
          expect(
            find.descendant(of: highlightCard, matching: find.byIcon(icon)),
            findsOneWidget,
          );
        }
        final pending = find.text('待定考试');
        expect(find.textContaining('08:00–10:00'), findsOneWidget);
        final lines =
            [
                  find.text('未来考试'),
                  find.textContaining('08:00–10:00'),
                  find.text('J14-334室'),
                ]
                .map(
                  (line) => find.descendant(of: highlightCard, matching: line),
                )
                .toList();
        final lineStyle = DefaultTextStyle.of(
          tester.element(lines.first),
        ).style;
        for (final line in lines) {
          expect(DefaultTextStyle.of(tester.element(line)).style, lineStyle);
        }
        expect(
          tester.getTopLeft(lines[1]).dy - tester.getBottomLeft(lines[0]).dy,
          closeTo(6, 0.001),
        );
        expect(
          tester.getTopLeft(lines[2]).dy - tester.getBottomLeft(lines[1]).dy,
          closeTo(6, 0.001),
        );
        expect(find.byTooltip('复制考场信息'), findsNothing);
        final headline = tester.widget<Text>(highlight).style!;
        expect(
          headline.fontSize,
          greaterThan(tester.widget<Text>(pending).style!.fontSize!),
        );
        expect(headline.fontWeight, FontWeight.w800);
        final red = background(highlight);
        final yellow = background(pending);
        expect(red.r, greaterThan(red.b));
        expect(red.b, greaterThan(red.g));
        expect(yellow.r, greaterThan(yellow.g));
        expect(yellow.g, greaterThan(yellow.b));
        for (final (label, fill) in [(highlight, red), (pending, yellow)]) {
          final ink = DefaultTextStyle.of(tester.element(label)).style.color!;
          final lighter = brightness == Brightness.dark ? ink : fill;
          final darker = brightness == Brightness.dark ? fill : ink;
          expect(
            (lighter.computeLuminance() + .05) /
                (darker.computeLuminance() + .05),
            greaterThanOrEqualTo(4.5),
          );
        }
        fills[brightness] = (red: red, yellow: yellow);
      }
      final light = fills[Brightness.light]!;
      final dark = fills[Brightness.dark]!;
      expect(
        dark.red.computeLuminance(),
        lessThan(light.red.computeLuminance()),
      );
      expect(
        dark.yellow.computeLuminance(),
        lessThan(light.yellow.computeLuminance()),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'stale grade snapshots survive silent failure and can hide scores',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        gradeCacheKey:
            '{"data":[{"kc_mc":"缓存课程","zcjstr":"89","jd":"3.7","xf":"2"}]}',
        '$gradeCacheKey.updated': 0,
      });
      final service = _OfflineAcademic();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ExamPage(service: service)),
        ),
      );
      await tester.pumpAndSettle();
      expect(service.requests, 2);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.tap(find.byTooltip('放大'));
      await tester.pumpAndSettle();
      expect(find.text('缓存课程'), findsOneWidget);
      expect(find.text('89'), findsOneWidget);
      await tester.tap(find.byTooltip('隐藏分数'));
      await tester.pumpAndSettle();
      expect(find.textContaining('GPA'), findsNothing);
      expect(find.textContaining('加权分'), findsNothing);
      expect(find.text('89'), findsNothing);
      await tester.tap(find.byTooltip('显示分数'));
      await tester.pumpAndSettle();
      expect(find.text('89'), findsOneWidget);
    },
  );

  testWidgets(
    'cached training plan shows reported credits and filters course status',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await const LocalCache().writeMap(trainingPlanCacheKey, {
        '学分汇总': [
          {'通选课类别': '美育', '已修学分': '1', '应修学分': '2'},
        ],
        '学分合计': {'已修学分': '8.5', '应修学分': '10'},
        '课程明细': [
          {'课程名称': '样例通过课', '课程性质': '通选', '修读学期': '2026-2027-1', '修读情况': '已修读'},
          {'课程名称': '样例缺口课', '课程性质': '通选', '修读学期': '2026-2027-2', '修读情况': '未修读'},
        ],
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TrainingPlanPage(service: _OfflineAcademic())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('通选总学分'), findsOneWidget);
      expect(find.text('8.5 / 10 学分'), findsOneWidget);
      final ring = tester.widget<CircularProgressIndicator>(
        find.byType(CircularProgressIndicator),
      );
      final bar = tester
          .widgetList<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator),
          )
          .first;
      expect(ring.color, isNot(bar.color));
      await tester.tap(find.text('课程明细'));
      await tester.pumpAndSettle();
      expect(find.text('样例通过课'), findsOneWidget);
      expect(find.text('样例缺口课'), findsOneWidget);
      await tester.tap(find.text('全部状态'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('已通过').last);
      await tester.pumpAndSettle();
      expect(find.text('样例通过课'), findsOneWidget);
      expect(find.text('样例缺口课'), findsNothing);
    },
  );
}
